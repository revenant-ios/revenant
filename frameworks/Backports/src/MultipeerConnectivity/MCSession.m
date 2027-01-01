#import "RevenantMCPrivate.h"
#import <MultipeerConnectivity/MCSession.h>
#import <CoreFoundation/CFStream.h>
#import <unistd.h>

NSString *const MCErrorDomain = @"MCSession";
NSString *const RevenantMCSessionStateChanged = @"org.revenant.multipeer.sessionStateChanged";
NSUInteger const kMCSessionMinimumNumberOfPeers = 2;
NSUInteger const kMCSessionMaximumNumberOfPeers = 8;

RevenantMCSecurity RevenantMCDecideSecurity(MCEncryptionPreference local, MCEncryptionPreference remote, BOOL serverHasIdentity)
{
    if (local == MCEncryptionNone || remote == MCEncryptionNone) {
        return (local == MCEncryptionRequired || remote == MCEncryptionRequired) ? RevenantMCSecurityRefuse : RevenantMCSecurityPlain;
    }
    if (local == MCEncryptionRequired || remote == MCEncryptionRequired) {
        return serverHasIdentity ? RevenantMCSecuritySecure : RevenantMCSecurityRefuse;
    }
    return serverHasIdentity ? RevenantMCSecuritySecure : RevenantMCSecurityPlain;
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

@interface RevenantMCLink : NSObject
@property (nonatomic, strong) MCPeerID *peer;
@property (nonatomic, strong) RevenantMCConnection *connection;
@property (nonatomic, assign) MCSessionState state;
@property (nonatomic, assign) BOOL secure;
@property (nonatomic, strong) NSMutableDictionary *inboundStreams;
@property (nonatomic, strong) NSMutableDictionary *inboundResources;
@end

@implementation RevenantMCLink
@synthesize peer = _peer;
@synthesize connection = _connection;
@synthesize state = _state;
@synthesize secure = _secure;
@synthesize inboundStreams = _inboundStreams;
@synthesize inboundResources = _inboundResources;
- (instancetype)init
{
    if ((self = [super init])) {
        _inboundStreams = [NSMutableDictionary dictionary];
        _inboundResources = [NSMutableDictionary dictionary];
    }
    return self;
}
@end

@interface RevenantMCInboundResource : NSObject
@property (nonatomic, strong) NSString *name;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSFileHandle *file;
@property (nonatomic, strong) NSProgress *progress;
@end

@implementation RevenantMCInboundResource
@synthesize name = _name;
@synthesize url = _url;
@synthesize file = _file;
@synthesize progress = _progress;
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
    uint32_t _identifiers;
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
    }
    return self;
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
            [link.connection queueFrameType:RevenantMCFrameGoodbye payload:[NSData data]];
            [link.connection close];
            if (link.state == MCSessionStateConnected) {
                [self revenantDidChangePeer:link.peer state:MCSessionStateNotConnected];
            }
        }
    });
}

- (void)revenantAttachConnection:(RevenantMCConnection *)connection peer:(MCPeerID *)peer secure:(BOOL)secure
{
    dispatch_async(_queue, ^{
        RevenantMCLink *link = [[RevenantMCLink alloc] init];
        link.peer = peer;
        link.connection = connection;
        link.secure = secure;
        link.state = MCSessionStateConnecting;
        RevenantMCLink *previous;
        @synchronized (_links) {
            previous = [self linkForPeer:peer];
            if (previous) {
                [_links removeObject:previous];
            }
            [_links addObject:link];
        }
        [previous.connection close];
        [self revenantDidChangePeer:peer state:MCSessionStateConnecting];
        [self certifyLink:link];
    });
}

- (void)certifyLink:(RevenantMCLink *)link
{
    id<MCSessionDelegate> delegate = self.delegate;
    if (![delegate respondsToSelector:@selector(session:didReceiveCertificate:fromPeer:certificateHandler:)]) {
        [self finishLink:link accepted:YES];
        return;
    }
    NSArray *certificates = link.secure ? [link.connection peerCertificates] : nil;
    [delegate session:self didReceiveCertificate:certificates fromPeer:link.peer certificateHandler:^(BOOL accept) {
        dispatch_async(self->_queue, ^{
            [self finishLink:link accepted:accept];
        });
    }];
}

- (void)finishLink:(RevenantMCLink *)link accepted:(BOOL)accepted
{
    if (!accepted || ![link.connection completeHandshake]) {
        @synchronized (_links) {
            [_links removeObject:link];
        }
        [link.connection close];
        [self revenantDidChangePeer:link.peer state:MCSessionStateNotConnected];
        return;
    }
    __weak MCSession *weakSelf = self;
    [link.connection startReadingWithFrames:^(uint8_t type, NSData *payload) {
        MCSession *session = weakSelf;
        dispatch_async(session->_queue, ^{
            [session handleFrameType:type payload:payload fromLink:link];
        });
    } closed:^{
        MCSession *session = weakSelf;
        dispatch_async(session->_queue, ^{
            [session linkClosed:link];
        });
    }];
    link.state = MCSessionStateConnected;
    [self revenantDidChangePeer:link.peer state:MCSessionStateConnected];
}

- (void)linkClosed:(RevenantMCLink *)link
{
    BOOL wasListed;
    @synchronized (_links) {
        wasListed = [_links containsObject:link];
        [_links removeObject:link];
    }
    for (NSOutputStream *stream in link.inboundStreams.allValues) {
        [stream close];
    }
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
    id<MCSessionDelegate> delegate = self.delegate;
    switch (type) {
        case RevenantMCFrameReliableData:
        case RevenantMCFrameUnreliableData:
            [delegate session:self didReceiveData:payload fromPeer:link.peer];
            break;
        case RevenantMCFrameStreamOpen:
            [self openInboundStream:payload fromLink:link];
            break;
        case RevenantMCFrameStreamData:
            [self writeInboundStream:payload fromLink:link];
            break;
        case RevenantMCFrameStreamClose:
            [self closeInboundStream:payload fromLink:link];
            break;
        case RevenantMCFrameResourceBegin:
            [self beginInboundResource:payload fromLink:link];
            break;
        case RevenantMCFrameResourceData:
            [self writeInboundResource:payload fromLink:link];
            break;
        case RevenantMCFrameResourceEnd:
            [self endInboundResource:payload fromLink:link];
            break;
        case RevenantMCFrameGoodbye:
            [link.connection close];
            break;
        default:
            [link.connection close];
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

- (void)openInboundStream:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    NSDictionary *fields = RevenantMCDecodePropertyList(payload);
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

- (void)writeInboundStream:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    NSData *bytes = nil;
    uint32_t identifier = revenant_identifier_of(payload, &bytes);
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

- (void)closeInboundStream:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    uint32_t identifier = revenant_identifier_of(payload, NULL);
    NSOutputStream *writer = link.inboundStreams[@(identifier)];
    [writer close];
    [link.inboundStreams removeObjectForKey:@(identifier)];
}

- (NSProgress *)sendResourceAtURL:(NSURL *)resourceURL withName:(NSString *)resourceName toPeer:(MCPeerID *)peerID withCompletionHandler:(void (^)(NSError *))completionHandler
{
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
    NSProgress *progress = [NSProgress progressWithTotalUnitCount:(int64_t)[attributes fileSize]];
    uint32_t identifier = [self nextIdentifier];
    RevenantMCConnection *connection = link.connection;
    [connection queueFrameType:RevenantMCFrameResourceBegin payload:RevenantMCEncodePropertyList(@{@"id": @(identifier), @"name": resourceName ?: @"", @"size": @([attributes fileSize])})];
    dispatch_queue_t reader = dispatch_queue_create("org.revenant.multipeer.resource", DISPATCH_QUEUE_SERIAL);
    dispatch_async(reader, ^{
        NSError *readError = nil;
        NSFileHandle *file = [NSFileHandle fileHandleForReadingFromURL:resourceURL error:&readError];
        if (file) {
            NSData *chunk;
            while ((chunk = [file readDataOfLength:REVENANT_MC_DATA_CHUNK]).length > 0) {
                [connection queueFrameType:RevenantMCFrameResourceData payload:revenant_identified(identifier, chunk)];
                progress.completedUnitCount += chunk.length;
            }
            [file closeFile];
        }
        [connection queueFrameType:RevenantMCFrameResourceEnd payload:RevenantMCEncodePropertyList(@{@"id": @(identifier)})];
        dispatch_async(self->_queue, ^{
            completionHandler(readError);
        });
    });
    return progress;
}

- (void)beginInboundResource:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    NSDictionary *fields = RevenantMCDecodePropertyList(payload);
    uint32_t identifier = (uint32_t)[fields[@"id"] unsignedIntValue];
    NSString *name = fields[@"name"];
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
    RevenantMCInboundResource *resource = [[RevenantMCInboundResource alloc] init];
    resource.name = name;
    resource.url = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:name]];
    [manager createFileAtPath:resource.url.path contents:nil attributes:nil];
    resource.file = [NSFileHandle fileHandleForWritingToURL:resource.url error:NULL];
    resource.progress = [NSProgress progressWithTotalUnitCount:[fields[@"size"] longLongValue]];
    link.inboundResources[@(identifier)] = resource;
    [self.delegate session:self didStartReceivingResourceWithName:name fromPeer:link.peer withProgress:resource.progress];
}

- (void)writeInboundResource:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    NSData *bytes = nil;
    uint32_t identifier = revenant_identifier_of(payload, &bytes);
    RevenantMCInboundResource *resource = link.inboundResources[@(identifier)];
    [resource.file writeData:bytes];
    resource.progress.completedUnitCount += bytes.length;
}

- (void)endInboundResource:(NSData *)payload fromLink:(RevenantMCLink *)link
{
    NSDictionary *fields = RevenantMCDecodePropertyList(payload);
    RevenantMCInboundResource *resource = link.inboundResources[fields[@"id"]];
    [resource.file closeFile];
    [link.inboundResources removeObjectForKey:fields[@"id"]];
    [self.delegate session:self didFinishReceivingResourceWithName:resource.name fromPeer:link.peer atURL:resource.url withError:nil];
}

@end
