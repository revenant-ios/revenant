#import "RevenantMCPrivate.h"
#import <MultipeerConnectivity/MCSession.h>
#import <CoreFoundation/CFStream.h>
#import <unistd.h>

NSString *const MCErrorDomain = @"MCSession";
NSUInteger const kMCSessionMinimumNumberOfPeers = 2;
NSUInteger const kMCSessionMaximumNumberOfPeers = 8;
NSString *const RevenantMCSessionStateChanged = @"org.revenant.multipeer.sessionStateChanged";
static const NSTimeInterval kRevenantDisconnectDrainSeconds = 5;

RevenantMCSecurity RevenantMCDecideSecurity(MCEncryptionPreference local, MCEncryptionPreference remote)
{
    if (local == MCEncryptionNone || remote == MCEncryptionNone) {
        return (local == MCEncryptionRequired || remote == MCEncryptionRequired) ? RevenantMCSecurityRefuse : RevenantMCSecurityPlain;
    }
    return RevenantMCSecuritySecure;
}

SecIdentityRef RevenantMCIdentityOf(NSArray *identity)
{
    if (identity.count == 0) {
        return NULL;
    }
    return (__bridge SecIdentityRef)identity[0];
}

static NSError *revenant_error(MCErrorCode code, NSString *description)
{
    NSDictionary *info = description ? @{NSLocalizedDescriptionKey: description} : nil;
    return [NSError errorWithDomain:MCErrorDomain code:code userInfo:info];
}

static NSString *revenant_not_connected(MCPeerID *peer)
{
    return [NSString stringWithFormat:@"Peers %@ not connected", @[peer.displayName].description];
}

static NSData *revenant_identified(uint32_t identifier, NSData *bytes)
{
    NSMutableData *payload = [NSMutableData dataWithCapacity:4 + bytes.length];
    uint8_t header[4] = {identifier >> 24, identifier >> 16, identifier >> 8, identifier};
    [payload appendBytes:header length:sizeof header];
    [payload appendData:bytes];
    return payload;
}

static uint32_t revenant_identifier_of(NSData *payload, NSData **rest)
{
    const uint8_t *bytes = payload.bytes;
    uint32_t identifier = ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
    if (rest) {
        *rest = [payload subdataWithRange:NSMakeRange(4, payload.length - 4)];
    }
    return identifier;
}

static MCPeerID *revenant_peer_from(NSDictionary *fields)
{
    NSString *name = fields[@"peer"] ?: fields[@"name"];
    NSString *identifier = fields[@"id"];
    if (name.length == 0 || identifier.length == 0 || [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 63) {
        return nil;
    }
    return [[MCPeerID alloc] initWithRevenantDisplayName:name identifier:identifier];
}

@interface RevenantMCOutboundResource : NSObject
@property (nonatomic, copy) void (^completion)(NSError *error);
@property (nonatomic, strong) NSProgress *progress;
- (BOOL)isClosed;
- (BOOL)queueWhileOpen:(void (^)(void))queue;
- (BOOL)closeWith:(void (^)(void))final;
@end

@implementation RevenantMCOutboundResource {
    BOOL _closed;
}
@synthesize completion = _completion;
@synthesize progress = _progress;

- (BOOL)isClosed
{
    @synchronized (self) {
        return _closed;
    }
}

- (BOOL)queueWhileOpen:(void (^)(void))queue
{
    @synchronized (self) {
        if (_closed) {
            return NO;
        }
        queue();
        return YES;
    }
}

- (BOOL)closeWith:(void (^)(void))final
{
    @synchronized (self) {
        if (_closed) {
            return NO;
        }
        _closed = YES;
        if (final) {
            final();
        }
        return YES;
    }
}
@end

@interface RevenantMCLink : NSObject
@property (nonatomic, strong) MCPeerID *peer;
@property (nonatomic, strong) RevenantMCConnection *connection;
@property (nonatomic, assign) MCSessionState state;
@property (nonatomic, assign) BOOL secure;
@property (nonatomic, assign) BOOL initiated;
@property (nonatomic, assign) BOOL closed;
@property (nonatomic, strong) NSString *host;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, strong) NSMutableDictionary *inboundStreams;
@property (nonatomic, strong) NSMutableDictionary *inboundResources;
@property (nonatomic, strong) NSMutableDictionary *outboundResources;
@end

@implementation RevenantMCLink
@synthesize peer = _peer;
@synthesize connection = _connection;
@synthesize state = _state;
@synthesize secure = _secure;
@synthesize initiated = _initiated;
@synthesize closed = _closed;
@synthesize host = _host;
@synthesize port = _port;
@synthesize inboundStreams = _inboundStreams;
@synthesize inboundResources = _inboundResources;
@synthesize outboundResources = _outboundResources;
- (instancetype)init
{
    if ((self = [super init])) {
        _inboundStreams = [NSMutableDictionary dictionary];
        _inboundResources = [NSMutableDictionary dictionary];
        _outboundResources = [NSMutableDictionary dictionary];
    }
    return self;
}
@end

@interface RevenantMCInboundResource : NSObject
@property (nonatomic, strong) NSString *name;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSString *directory;
@property (nonatomic, strong) NSFileHandle *file;
@property (nonatomic, strong) NSProgress *progress;
@property (nonatomic, assign) long long declaredSize;
@property (nonatomic, assign) long long received;
@property (nonatomic, assign) BOOL failed;
@end

@implementation RevenantMCInboundResource
@synthesize name = _name;
@synthesize url = _url;
@synthesize directory = _directory;
@synthesize file = _file;
@synthesize progress = _progress;
@synthesize declaredSize = _declaredSize;
@synthesize received = _received;
@synthesize failed = _failed;
@end

@interface RevenantMCStreamPump : NSObject <NSStreamDelegate>
- (instancetype)initWithConnection:(RevenantMCConnection *)connection identifier:(uint32_t)identifier input:(NSInputStream *)input;
@end

@implementation RevenantMCStreamPump {
    RevenantMCConnection *_connection;
    uint32_t _identifier;
    NSInputStream *_input;
}

- (instancetype)initWithConnection:(RevenantMCConnection *)connection identifier:(uint32_t)identifier input:(NSInputStream *)input
{
    if ((self = [super init])) {
        _connection = connection;
        _identifier = identifier;
        _input = input;
    }
    return self;
}

- (void)stream:(NSStream *)stream handleEvent:(NSStreamEvent)event
{
    if (event == NSStreamEventHasBytesAvailable) {
        uint8_t buffer[16384];
        NSInteger count = [_input read:buffer maxLength:sizeof buffer];
        if (count > 0) {
            [_connection queueFrameType:RevenantMCFrameStreamData payload:revenant_identified(_identifier, [NSData dataWithBytes:buffer length:(NSUInteger)count])];
        }
    } else if (event == NSStreamEventEndEncountered || event == NSStreamEventErrorOccurred) {
        [_connection queueFrameType:RevenantMCFrameStreamClose payload:revenant_identified(_identifier, [NSData data])];
        [_input close];
        CFRunLoopStop(CFRunLoopGetCurrent());
    }
}

@end

@implementation MCSession {
    MCPeerID *_myPeerID;
    NSArray *_securityIdentity;
    MCEncryptionPreference _encryptionPreference;
    dispatch_queue_t _queue;
    NSMutableArray *_links;
    NSMutableDictionary *_introductions;
    uint32_t _identifiers;
    RevenantMCListener *_mesh;
    __weak id<MCSessionDelegate> _delegate;
}

- (instancetype)initWithPeer:(MCPeerID *)myPeerID
{
    return [self initWithPeer:myPeerID securityIdentity:nil encryptionPreference:MCEncryptionRequired];
}

- (instancetype)initWithPeer:(MCPeerID *)myPeerID securityIdentity:(NSArray *)identity encryptionPreference:(MCEncryptionPreference)encryptionPreference
{
    if (myPeerID == nil) {
        [NSException raise:NSInvalidArgumentException format:@"MCSession needs the local MCPeerID"];
    }
    if ((self = [super init])) {
        _myPeerID = myPeerID;
        _securityIdentity = [identity copy];
        _encryptionPreference = encryptionPreference;
        _queue = dispatch_queue_create("org.revenant.multipeer.session", DISPATCH_QUEUE_SERIAL);
        _links = [NSMutableArray array];
        _introductions = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)dealloc
{
    [_mesh stop];
    NSArray *links;
    @synchronized (_links) {
        links = [_links copy];
        [_links removeAllObjects];
    }
    for (RevenantMCLink *link in links) {
        [link.connection close];
    }
}

- (dispatch_queue_t)revenantQueue
{
    return _queue;
}

- (id<MCSessionDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<MCSessionDelegate>)delegate
{
    _delegate = delegate;
}

- (MCPeerID *)myPeerID
{
    return _myPeerID;
}

- (NSArray *)securityIdentity
{
    return _securityIdentity;
}

- (MCEncryptionPreference)encryptionPreference
{
    return _encryptionPreference;
}

- (NSArray<MCPeerID *> *)connectedPeers
{
    NSMutableArray *peers = [NSMutableArray array];
    @synchronized (_links) {
        for (RevenantMCLink *link in _links) {
            if (link.state == MCSessionStateConnected) {
                [peers addObject:link.peer];
            }
        }
    }
    return peers;
}

- (RevenantMCLink *)linkForPeer:(MCPeerID *)peer
{
    for (RevenantMCLink *link in _links) {
        if ([link.peer isEqual:peer]) {
            return link;
        }
    }
    return nil;
}

- (RevenantMCLink *)connectedLinkForPeer:(MCPeerID *)peer
{
    RevenantMCLink *link;
    @synchronized (_links) {
        link = [self linkForPeer:peer];
    }
    return link.state == MCSessionStateConnected ? link : nil;
}

- (NSArray *)connectedLinksFor:(NSArray<MCPeerID *> *)peers error:(NSError **)error
{
    if (peers.count == 0) {
        if (error) {
            *error = revenant_error(MCErrorInvalidParameter, @"Invalid peerIDs parameter.");
        }
        return nil;
    }
    NSMutableArray *links = [NSMutableArray array];
    NSMutableArray *missing = [NSMutableArray array];
    for (MCPeerID *peer in peers) {
        RevenantMCLink *link = [self connectedLinkForPeer:peer];
        if (link) {
            [links addObject:link];
        } else {
            [missing addObject:peer.displayName];
        }
    }
    if (missing.count > 0) {
        if (error) {
            *error = revenant_error(MCErrorNotConnected, [NSString stringWithFormat:@"Peers %@ not connected", missing.description]);
        }
        return nil;
    }
    return links;
}

- (BOOL)sendData:(NSData *)data toPeers:(NSArray<MCPeerID *> *)peerIDs withMode:(MCSessionSendDataMode)mode error:(NSError **)error
{
    if (data.length > REVENANT_MC_MAX_FRAME_PAYLOAD) {
        if (error) {
            *error = revenant_error(MCErrorInvalidParameter, @"The data is larger than the frame limit.");
        }
        return NO;
    }
    NSArray *links = [self connectedLinksFor:peerIDs error:error];
    if (links == nil) {
        return NO;
    }
    uint8_t type = mode == MCSessionSendDataReliable ? RevenantMCFrameReliableData : RevenantMCFrameUnreliableData;
    for (RevenantMCLink *link in links) {
        [link.connection queueFrameType:type payload:data];
    }
    return YES;
}

- (void)disconnect
{
    NSArray *links;
    @synchronized (_links) {
        links = [_links copy];
        [_links removeAllObjects];
    }
    dispatch_async(_queue, ^{
        for (RevenantMCLink *link in links) {
            [self retireLink:link];
            if (link.state == MCSessionStateConnected) {
                [self revenantDidChangePeer:link.peer state:MCSessionStateNotConnected];
            }
        }
    });
}

- (void)retireLink:(RevenantMCLink *)link
{
    NSDictionary *pending;
    @synchronized (link) {
        link.closed = YES;
        pending = [link.outboundResources copy];
        [link.outboundResources removeAllObjects];
    }
    for (RevenantMCOutboundResource *resource in pending.allValues) {
        [resource closeWith:nil];
        resource.completion(revenant_error(MCErrorNotConnected, revenant_not_connected(link.peer)));
    }
    [link.connection queueFrameType:RevenantMCFrameGoodbye payload:[NSData data]];
    [link.connection closeAfterDraining:kRevenantDisconnectDrainSeconds];
}

- (uint16_t)revenantMeshPort
{
    @synchronized (self) {
        if (_mesh == nil) {
            __weak MCSession *weakSelf = self;
            RevenantMCListener *listener = [[RevenantMCListener alloc] initWithHandler:^(int descriptor, void (^finished)(void)) {
                MCSession *session = weakSelf;
                if (session) {
                    [session acceptMeshOn:descriptor finished:finished];
                } else {
                    close(descriptor);
                    finished();
                }
            }];
            if (![listener start]) {
                return 0;
            }
            _mesh = listener;
        }
        return _mesh.port;
    }
}

- (void)acceptMeshOn:(int)descriptor finished:(void (^)(void))finished
{
    RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:descriptor];
    [connection setPayloadLimit:REVENANT_MC_PREAUTH_PAYLOAD];
    [connection setDeadline:[NSDate dateWithTimeIntervalSinceNow:REVENANT_MC_PREAUTH_SECONDS]];
    uint8_t type = 0;
    NSData *payload = nil;
    if (![connection readFrameType:&type payload:&payload] || type != RevenantMCFrameHello) {
        [connection close];
        finished();
        return;
    }
    NSDictionary *hello = RevenantMCParseHello(payload);
    if (hello == nil || ![connection readFrameType:&type payload:&payload] || type != RevenantMCFrameInvite) {
        [connection close];
        finished();
        return;
    }
    NSDictionary *invite = RevenantMCParseInvite(payload);
    if (invite == nil || [invite[@"mesh"] integerValue] != 1 || ![self consumeIntroductionOf:hello[@"id"] secret:invite[@"secret"]]) {
        [connection close];
        finished();
        return;
    }
    MCPeerID *peer = [[MCPeerID alloc] initWithRevenantDisplayName:hello[@"peer"] identifier:hello[@"id"]];
    RevenantMCSecurity decision = RevenantMCDecideSecurity(_encryptionPreference, (MCEncryptionPreference)[hello[@"enc"] integerValue]);
    if (decision == RevenantMCSecurityRefuse) {
        [connection writeFrameType:RevenantMCFrameDecline payload:[NSData data]];
        [connection close];
        finished();
        return;
    }
    BOOL secure = decision == RevenantMCSecuritySecure;
    NSData *reply = RevenantMCEncodePropertyList(@{@"secure": @(secure), @"enc": @(_encryptionPreference), @"port": @([self revenantMeshPort])});
    if (![connection writeFrameType:RevenantMCFrameAccept payload:reply] || (secure && ![connection secureAsServer:YES identity:RevenantMCIdentityOf(_securityIdentity)])) {
        [connection close];
        finished();
        return;
    }
    [connection clearDeadline];
    [self revenantAttachConnection:connection peer:peer secure:secure host:[connection remoteHost] port:(uint16_t)[hello[@"port"] unsignedIntegerValue] initiated:NO];
    finished();
}

- (void)revenantAttachConnection:(RevenantMCConnection *)connection peer:(MCPeerID *)peer secure:(BOOL)secure host:(NSString *)host port:(uint16_t)port initiated:(BOOL)initiated
{
    dispatch_async(_queue, ^{
        RevenantMCLink *existing;
        @synchronized (_links) {
            existing = [self linkForPeer:peer];
        }
        if (existing) {
            BOOL iAmSmaller = [_myPeerID.revenantIdentifier compare:peer.revenantIdentifier] == NSOrderedAscending;
            if (initiated != iAmSmaller) {
                [connection close];
                return;
            }
            @synchronized (_links) {
                [_links removeObject:existing];
            }
            [self closeLink:existing];
        }
        RevenantMCLink *link = [[RevenantMCLink alloc] init];
        link.peer = peer;
        link.connection = connection;
        link.secure = secure;
        link.initiated = initiated;
        link.host = host;
        link.port = port;
        link.state = MCSessionStateConnecting;
        @synchronized (_links) {
            [_links addObject:link];
        }
        [connection setDeadline:[NSDate dateWithTimeIntervalSinceNow:REVENANT_MC_CERTIFICATION_SECONDS]];
        [self revenantDidChangePeer:peer state:MCSessionStateConnecting];
        [self certifyLink:link];
        __weak MCSession *weakSelf = self;
        __weak RevenantMCLink *weakLink = link;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(REVENANT_MC_CERTIFICATION_SECONDS * NSEC_PER_SEC)), _queue, ^{
            MCSession *session = weakSelf;
            RevenantMCLink *pending = weakLink;
            if (session && pending && pending.state == MCSessionStateConnecting) {
                [session abandonLink:pending];
            }
        });
    });
}

- (void)abandonLink:(RevenantMCLink *)link
{
    BOOL wasListed;
    @synchronized (_links) {
        wasListed = [_links containsObject:link];
        [_links removeObject:link];
    }
    [self closeLink:link];
    if (wasListed) {
        [self revenantDidChangePeer:link.peer state:MCSessionStateNotConnected];
    }
}

- (void)certifyLink:(RevenantMCLink *)link
{
    id<MCSessionDelegate> delegate = self.delegate;
    if (![delegate respondsToSelector:@selector(session:didReceiveCertificate:fromPeer:certificateHandler:)]) {
        [self finishLink:link accepted:YES];
        return;
    }
    NSArray *certificates = link.secure ? [link.connection peerCertificates] : nil;
    __weak MCSession *weakSelf = self;
    dispatch_queue_t queue = _queue;
    [delegate session:self didReceiveCertificate:certificates fromPeer:link.peer certificateHandler:^(BOOL accept) {
        dispatch_async(queue, ^{
            MCSession *session = weakSelf;
            if (session) {
                [session finishLink:link accepted:accept];
            } else {
                [link.connection close];
            }
        });
    }];
}

- (void)finishLink:(RevenantMCLink *)link accepted:(BOOL)accepted
{
    if (!accepted) {
        [self abandonLink:link];
        return;
    }
    __weak MCSession *weakSelf = self;
    dispatch_queue_t queue = _queue;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL handshaken = [link.connection completeHandshake];
        dispatch_async(queue, ^{
            MCSession *session = weakSelf;
            if (session) {
                [session establishLink:link handshaken:handshaken];
            } else {
                [link.connection close];
            }
        });
    });
}

- (void)establishLink:(RevenantMCLink *)link handshaken:(BOOL)handshaken
{
    if (!handshaken || link.closed) {
        [self abandonLink:link];
        return;
    }
    [link.connection clearDeadline];
    __weak MCSession *weakSelf = self;
    dispatch_queue_t queue = _queue;
    [link.connection startReadingWithFrames:^(uint8_t type, NSData *payload) {
        dispatch_sync(queue, ^{
            MCSession *session = weakSelf;
            [session handleFrameType:type payload:payload fromLink:link];
        });
    } closed:^{
        dispatch_async(queue, ^{
            MCSession *session = weakSelf;
            [session linkClosed:link];
        });
    }];
    link.state = MCSessionStateConnected;
    [self revenantDidChangePeer:link.peer state:MCSessionStateConnected];
    [self introduce:link];
}

- (NSDictionary *)memberOf:(RevenantMCLink *)link secret:(NSString *)secret
{
    return @{@"id": link.peer.revenantIdentifier, @"name": link.peer.displayName, @"host": link.host ?: @"", @"port": @(link.port), @"secret": secret};
}

- (BOOL)rememberIntroductionOf:(NSString *)identifier secret:(NSString *)secret
{
    @synchronized (self) {
        NSDate *now = [NSDate date];
        for (NSString *key in [_introductions allKeys]) {
            if ([_introductions[key][@"expires"] timeIntervalSinceDate:now] <= 0) {
                [_introductions removeObjectForKey:key];
            }
        }
        if (_introductions[identifier] == nil && _introductions.count >= REVENANT_MC_INTRODUCTION_LIMIT) {
            return NO;
        }
        _introductions[identifier] = @{@"secret": secret, @"expires": [now dateByAddingTimeInterval:REVENANT_MC_INTRODUCTION_SECONDS]};
        return YES;
    }
}

- (BOOL)consumeIntroductionOf:(NSString *)identifier secret:(NSString *)presented
{
    @synchronized (self) {
        NSDictionary *entry = _introductions[identifier];
        if (entry == nil || [entry[@"expires"] timeIntervalSinceNow] <= 0) {
            [_introductions removeObjectForKey:identifier];
            return NO;
        }
        if (!RevenantMCSecretsMatch(entry[@"secret"], presented)) {
            return NO;
        }
        [_introductions removeObjectForKey:identifier];
        return YES;
    }
}

- (void)introduce:(RevenantMCLink *)link
{
    NSMutableArray *others = [NSMutableArray array];
    @synchronized (_links) {
        for (RevenantMCLink *other in _links) {
            if (other != link && other.state == MCSessionStateConnected && other.host.length > 0 && other.port > 0) {
                [others addObject:other];
            }
        }
    }
    if (others.count == 0) {
        return;
    }
    NSMutableArray *members = [NSMutableArray array];
    for (RevenantMCLink *other in others) {
        NSString *secret = RevenantMCRandomSecret();
        if (secret == nil) {
            continue;
        }
        [members addObject:[self memberOf:other secret:secret]];
        NSData *about = RevenantMCEncodePropertyList(@{@"members": @[[self memberOf:link secret:secret]]});
        [other.connection queueFrameType:RevenantMCFrameIntroduce payload:about];
    }
    [link.connection queueFrameType:RevenantMCFrameIntroduce payload:RevenantMCEncodePropertyList(@{@"members": members})];
}

- (void)introducedMembers:(NSArray *)members
{
    for (NSDictionary *member in members) {
        MCPeerID *peer = revenant_peer_from(member);
        if (peer == nil || [peer.revenantIdentifier isEqualToString:_myPeerID.revenantIdentifier]) {
            continue;
        }
        BOOL known;
        @synchronized (_links) {
            known = [self linkForPeer:peer] != nil;
        }
        if (known) {
            continue;
        }
        NSString *secret = member[@"secret"];
        if (![self rememberIntroductionOf:peer.revenantIdentifier secret:secret]) {
            continue;
        }
        NSArray *addresses = RevenantMCAddresses(member[@"host"], (uint16_t)[member[@"port"] unsignedIntegerValue]);
        [NSThread detachNewThreadWithBlock:^{
            RevenantMCSendInvitation(addresses, peer, self, nil, 20, self->_myPeerID, secret);
        }];
    }
}

- (void)closeLink:(RevenantMCLink *)link
{
    NSDictionary *pending;
    @synchronized (link) {
        link.closed = YES;
        pending = [link.outboundResources copy];
        [link.outboundResources removeAllObjects];
    }
    [link.connection close];
    for (NSOutputStream *stream in link.inboundStreams.allValues) {
        [stream close];
    }
    for (RevenantMCOutboundResource *resource in pending.allValues) {
        [resource closeWith:nil];
        resource.completion(revenant_error(MCErrorNotConnected, revenant_not_connected(link.peer)));
    }
    NSArray *inbound;
    @synchronized (link) {
        inbound = [link.inboundResources allValues];
        [link.inboundResources removeAllObjects];
    }
    for (RevenantMCInboundResource *resource in inbound) {
        [self abandonInboundResource:resource];
        [self.delegate session:self didFinishReceivingResourceWithName:resource.name fromPeer:link.peer atURL:nil withError:revenant_error(MCErrorNotConnected, revenant_not_connected(link.peer))];
    }
}

- (void)linkClosed:(RevenantMCLink *)link
{
    BOOL wasListed;
    @synchronized (_links) {
        wasListed = [_links containsObject:link];
        [_links removeObject:link];
    }
    [self closeLink:link];
    if (wasListed) {
        [self revenantDidChangePeer:link.peer state:MCSessionStateNotConnected];
    }
}

- (void)revenantDidChangePeer:(MCPeerID *)peer state:(MCSessionState)state
{
    [self.delegate session:self peer:peer didChangeState:state];
    [[NSNotificationCenter defaultCenter] postNotificationName:RevenantMCSessionStateChanged object:self];
}

- (void)revenantInvitationFailedForPeer:(MCPeerID *)peer
{
    dispatch_async(_queue, ^{
        [self revenantDidChangePeer:peer state:MCSessionStateNotConnected];
    });
}

- (void)handleFrameType:(uint8_t)type payload:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    if (link.closed) {
        return;
    }
    id<MCSessionDelegate> delegate = self.delegate;
    NSDictionary *fields = nil;
    uint32_t identifier = 0;
    NSData *body = nil;
    BOOL valid = YES;
    switch (type) {
        case RevenantMCFrameReliableData:
        case RevenantMCFrameUnreliableData:
            [delegate session:self didReceiveData:payload fromPeer:link.peer];
            return;
        case RevenantMCFrameStreamOpen:
            fields = RevenantMCParseStreamOpen(payload);
            valid = fields != nil;
            break;
        case RevenantMCFrameStreamData:
            valid = RevenantMCSplitIdentified(payload, &identifier, &body);
            break;
        case RevenantMCFrameStreamClose:
            valid = RevenantMCSplitIdentified(payload, &identifier, NULL);
            break;
        case RevenantMCFrameResourceBegin:
            fields = RevenantMCParseResourceBegin(payload);
            valid = fields != nil;
            break;
        case RevenantMCFrameResourceData:
            valid = RevenantMCSplitIdentified(payload, &identifier, &body);
            break;
        case RevenantMCFrameResourceEnd:
            fields = RevenantMCParseResourceEnd(payload);
            valid = fields != nil;
            break;
        case RevenantMCFrameResourceAck:
            fields = RevenantMCParseIdentifier(payload);
            valid = fields != nil;
            break;
        case RevenantMCFrameIntroduce: {
            NSArray *members = RevenantMCParseIntroduction(payload);
            if (members == nil) {
                [link.connection close];
                return;
            }
            [self introducedMembers:members];
            return;
        }
        case RevenantMCFrameGoodbye:
            [link.connection close];
            return;
        default:
            valid = NO;
            break;
    }
    if (!valid) {
        [link.connection close];
        return;
    }
    switch (type) {
        case RevenantMCFrameStreamOpen:
            [self openInboundStream:fields fromLink:link];
            break;
        case RevenantMCFrameStreamData:
            [self writeInboundStream:body identifier:identifier fromLink:link];
            break;
        case RevenantMCFrameStreamClose:
            [self closeInboundStream:identifier fromLink:link];
            break;
        case RevenantMCFrameResourceBegin:
            [self beginInboundResource:fields fromLink:link];
            break;
        case RevenantMCFrameResourceData:
            [self writeInboundResource:body identifier:identifier fromLink:link];
            break;
        case RevenantMCFrameResourceEnd:
            [self endInboundResource:fields fromLink:link];
            break;
        case RevenantMCFrameResourceAck:
            [self acknowledgeOutboundResource:fields fromLink:link];
            break;
        default:
            break;
    }
}

- (uint32_t)nextIdentifier
{
    @synchronized (self) {
        return ++_identifiers;
    }
}

- (NSOutputStream *)startStreamWithName:(NSString *)streamName toPeer:(MCPeerID *)peerID error:(NSError **)error
{
    RevenantMCLink *link = [self connectedLinkForPeer:peerID];
    if (link == nil) {
        if (error) {
            *error = revenant_error(MCErrorUnknown, revenant_not_connected(peerID));
        }
        return nil;
    }
    CFReadStreamRef readEnd = NULL;
    CFWriteStreamRef writeEnd = NULL;
    CFStreamCreateBoundPair(NULL, &readEnd, &writeEnd, 65536);
    NSInputStream *source = (__bridge_transfer NSInputStream *)readEnd;
    NSOutputStream *sink = (__bridge_transfer NSOutputStream *)writeEnd;
    uint32_t identifier = [self nextIdentifier];
    [link.connection queueFrameType:RevenantMCFrameStreamOpen payload:RevenantMCEncodePropertyList(@{@"id": @(identifier), @"name": streamName ?: @""})];
    RevenantMCConnection *connection = link.connection;
    NSThread *pump = [[NSThread alloc] initWithBlock:^{
        RevenantMCStreamPump *handler = [[RevenantMCStreamPump alloc] initWithConnection:connection identifier:identifier input:source];
        source.delegate = handler;
        [source scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:NSDefaultRunLoopMode];
        [source open];
        CFRunLoopRun();
    }];
    [pump start];
    [sink open];
    return sink;
}

- (void)openInboundStream:(NSDictionary *)fields fromLink:(RevenantMCLink *)link
{
    uint32_t identifier = (uint32_t)[fields[@"id"] unsignedIntValue];
    CFReadStreamRef readEnd = NULL;
    CFWriteStreamRef writeEnd = NULL;
    CFStreamCreateBoundPair(NULL, &readEnd, &writeEnd, 65536);
    NSInputStream *reader = (__bridge_transfer NSInputStream *)readEnd;
    NSOutputStream *writer = (__bridge_transfer NSOutputStream *)writeEnd;
    [writer open];
    link.inboundStreams[@(identifier)] = writer;
    [self.delegate session:self didReceiveStream:reader withName:fields[@"name"] fromPeer:link.peer];
}

- (void)writeInboundStream:(NSData *)bytes identifier:(uint32_t)identifier fromLink:(RevenantMCLink *)link
{
    NSOutputStream *writer = link.inboundStreams[@(identifier)];
    if (writer == nil) {
        return;
    }
    const uint8_t *cursor = bytes.bytes;
    NSUInteger remaining = bytes.length;
    while (remaining > 0) {
        NSInteger written = [writer write:cursor maxLength:remaining];
        if (written > 0) {
            cursor += written;
            remaining -= (NSUInteger)written;
        } else if (writer.streamStatus == NSStreamStatusError || writer.streamStatus == NSStreamStatusClosed) {
            return;
        } else {
            usleep(1000);
        }
    }
}

- (void)closeInboundStream:(uint32_t)identifier fromLink:(RevenantMCLink *)link
{
    NSOutputStream *writer = link.inboundStreams[@(identifier)];
    [writer close];
    [link.inboundStreams removeObjectForKey:@(identifier)];
}

- (RevenantMCOutboundResource *)takeOutboundResource:(NSNumber *)identifier onLink:(RevenantMCLink *)link
{
    @synchronized (link) {
        RevenantMCOutboundResource *outbound = link.outboundResources[identifier];
        if (outbound) {
            [link.outboundResources removeObjectForKey:identifier];
        }
        return outbound;
    }
}

- (RevenantMCOutboundResource *)outboundResource:(NSNumber *)identifier onLink:(RevenantMCLink *)link
{
    @synchronized (link) {
        return link.outboundResources[identifier];
    }
}

- (void)cancelOutboundResource:(NSNumber *)identifier onLink:(RevenantMCLink *)link
{
    RevenantMCOutboundResource *outbound = [self outboundResource:identifier onLink:link];
    if (outbound == nil) {
        return;
    }
    RevenantMCConnection *connection = link.connection;
    if (![outbound closeWith:^{
        [connection queueFrameType:RevenantMCFrameResourceEnd payload:RevenantMCEncodePropertyList(@{@"id": identifier, @"cancelled": @YES})];
    }]) {
        return;
    }
    if ([self takeOutboundResource:identifier onLink:link] != nil) {
        outbound.completion(revenant_error(MCErrorCancelled, @"The transfer was cancelled."));
    }
}

- (void)failOutboundResource:(NSNumber *)identifier onLink:(RevenantMCLink *)link
{
    RevenantMCOutboundResource *outbound = [self outboundResource:identifier onLink:link];
    if (outbound == nil) {
        return;
    }
    RevenantMCConnection *connection = link.connection;
    if (![outbound closeWith:^{
        [connection queueFrameType:RevenantMCFrameResourceEnd payload:RevenantMCEncodePropertyList(@{@"id": identifier, @"failed": @YES})];
    }]) {
        return;
    }
    if ([self takeOutboundResource:identifier onLink:link] != nil) {
        outbound.completion(revenant_error(MCErrorUnknown, @"The resource could not be read."));
    }
}

- (NSProgress *)sendResourceAtURL:(NSURL *)resourceURL withName:(NSString *)resourceName toPeer:(MCPeerID *)peerID withCompletionHandler:(void (^)(NSError *))completionHandler
{
    NSUInteger nameLength = [resourceName lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (nameLength < 1 || nameLength > REVENANT_MC_NAME_LIMIT) {
        dispatch_async(_queue, ^{
            completionHandler(revenant_error(MCErrorInvalidParameter, @"The resource name must be from 1 to 255 bytes."));
        });
        return nil;
    }
    RevenantMCLink *link = [self connectedLinkForPeer:peerID];
    if (link == nil) {
        dispatch_async(_queue, ^{
            completionHandler(revenant_error(MCErrorNotConnected, revenant_not_connected(peerID)));
        });
        return nil;
    }
    NSError *error = nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:resourceURL.path error:&error];
    if (attributes == nil) {
        dispatch_async(_queue, ^{
            completionHandler(error);
        });
        return nil;
    }
    long long size = [attributes fileSize];
    NSProgress *progress = [NSProgress progressWithTotalUnitCount:size];
    progress.cancellable = YES;
    uint32_t identifier = [self nextIdentifier];
    NSNumber *key = @(identifier);
    RevenantMCOutboundResource *outbound = [[RevenantMCOutboundResource alloc] init];
    outbound.completion = completionHandler;
    outbound.progress = progress;
    BOOL closed;
    @synchronized (link) {
        closed = link.closed;
        if (!closed) {
            link.outboundResources[key] = outbound;
        }
    }
    if (closed) {
        dispatch_async(_queue, ^{
            completionHandler(revenant_error(MCErrorNotConnected, revenant_not_connected(peerID)));
        });
        return progress;
    }
    __weak MCSession *weakSelf = self;
    __weak RevenantMCLink *weakLink = link;
    progress.cancellationHandler = ^{
        MCSession *session = weakSelf;
        RevenantMCLink *current = weakLink;
        if (session && current) {
            [session cancelOutboundResource:key onLink:current];
        }
    };
    RevenantMCConnection *connection = link.connection;
    [connection queueFrameType:RevenantMCFrameResourceBegin payload:RevenantMCEncodePropertyList(@{@"id": key, @"name": resourceName, @"size": @(size)})];
    dispatch_queue_t reader = dispatch_queue_create("org.revenant.multipeer.resource", DISPATCH_QUEUE_SERIAL);
    dispatch_async(reader, ^{
        NSFileHandle *file = nil;
        @try {
            file = [NSFileHandle fileHandleForReadingFromURL:resourceURL error:NULL];
        } @catch (NSException *exception) {
            file = nil;
        }
        MCSession *session = weakSelf;
        RevenantMCLink *current = weakLink;
        if (file == nil) {
            [session failOutboundResource:key onLink:current];
            return;
        }
        BOOL whole = YES;
        while (YES) {
            NSData *chunk = nil;
            @try {
                chunk = [file readDataOfLength:REVENANT_MC_DATA_CHUNK];
            } @catch (NSException *exception) {
                chunk = nil;
            }
            if (chunk.length == 0) {
                break;
            }
            if (![connection waitUntilQueuedBelow:REVENANT_MC_RESOURCE_WINDOW]) {
                whole = NO;
                break;
            }
            NSUInteger count = chunk.length;
            NSData *frame = revenant_identified(identifier, chunk);
            if (![outbound queueWhileOpen:^{
                [connection queueFrameType:RevenantMCFrameResourceData payload:frame written:^{
                    progress.completedUnitCount += count;
                }];
            }]) {
                whole = NO;
                break;
            }
        }
        [file closeFile];
        if (whole) {
            [outbound closeWith:^{
                [connection queueFrameType:RevenantMCFrameResourceEnd payload:RevenantMCEncodePropertyList(@{@"id": key})];
            }];
        }
    });
    return progress;
}

- (void)acknowledgeOutboundResource:(NSDictionary *)fields fromLink:(RevenantMCLink *)link
{
    RevenantMCOutboundResource *outbound = [self takeOutboundResource:fields[@"id"] onLink:link];
    if (outbound) {
        [outbound closeWith:nil];
        outbound.completion(nil);
    }
}

- (void)abandonInboundResource:(RevenantMCInboundResource *)resource
{
    [resource.file closeFile];
    resource.file = nil;
    [[NSFileManager defaultManager] removeItemAtPath:resource.directory error:NULL];
}

- (void)beginInboundResource:(NSDictionary *)fields fromLink:(RevenantMCLink *)link
{
    NSNumber *key = fields[@"id"];
    NSUInteger open;
    @synchronized (link) {
        open = link.inboundResources.count;
    }
    if (open >= REVENANT_MC_INBOUND_RESOURCE_LIMIT) {
        [link.connection close];
        return;
    }
    NSString *name = fields[@"name"];
    long long size = [fields[@"size"] longLongValue];
    NSFileManager *manager = [NSFileManager defaultManager];
    RevenantMCInboundResource *resource = [[RevenantMCInboundResource alloc] init];
    resource.name = name;
    resource.declaredSize = size;
    resource.progress = [NSProgress progressWithTotalUnitCount:size];
    resource.directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"revenant-%@", [[NSUUID UUID] UUIDString]]];
    NSString *path = [resource.directory stringByAppendingPathComponent:@"resource"];
    resource.url = [NSURL fileURLWithPath:path];
    BOOL created = [manager createDirectoryAtPath:resource.directory withIntermediateDirectories:YES attributes:nil error:NULL]
        && [manager createFileAtPath:path contents:nil attributes:nil];
    resource.file = created ? [NSFileHandle fileHandleForWritingToURL:resource.url error:NULL] : nil;
    resource.failed = resource.file == nil;
    @synchronized (link) {
        link.inboundResources[key] = resource;
    }
    [self.delegate session:self didStartReceivingResourceWithName:name fromPeer:link.peer withProgress:resource.progress];
}

- (void)writeInboundResource:(NSData *)bytes identifier:(uint32_t)identifier fromLink:(RevenantMCLink *)link
{
    RevenantMCInboundResource *resource;
    @synchronized (link) {
        resource = link.inboundResources[@(identifier)];
    }
    if (resource == nil || resource.received + (long long)bytes.length > resource.declaredSize) {
        [link.connection close];
        return;
    }
    resource.received += bytes.length;
    if (!resource.failed) {
        @try {
            [resource.file writeData:bytes];
        } @catch (NSException *exception) {
            resource.failed = YES;
            [resource.file closeFile];
            resource.file = nil;
        }
    }
    resource.progress.completedUnitCount += bytes.length;
}

- (void)endInboundResource:(NSDictionary *)fields fromLink:(RevenantMCLink *)link
{
    RevenantMCInboundResource *resource;
    @synchronized (link) {
        resource = link.inboundResources[fields[@"id"]];
        [link.inboundResources removeObjectForKey:fields[@"id"]];
    }
    if (resource == nil) {
        [link.connection close];
        return;
    }
    BOOL cancelled = [fields[@"cancelled"] integerValue] != 0;
    BOOL peerFailed = [fields[@"failed"] integerValue] != 0;
    BOOL whole = !cancelled && !peerFailed && !resource.failed && resource.received == resource.declaredSize;
    if (whole) {
        [resource.file closeFile];
        resource.file = nil;
        [self.delegate session:self didFinishReceivingResourceWithName:resource.name fromPeer:link.peer atURL:resource.url withError:nil];
        [link.connection queueFrameType:RevenantMCFrameResourceAck payload:RevenantMCEncodePropertyList(@{@"id": fields[@"id"]})];
        return;
    }
    [self abandonInboundResource:resource];
    NSError *error = cancelled ? revenant_error(MCErrorCancelled, @"The transfer was cancelled.") : revenant_error(MCErrorUnknown, @"The resource did not arrive whole.");
    [self.delegate session:self didFinishReceivingResourceWithName:resource.name fromPeer:link.peer atURL:nil withError:error];
}

@end
