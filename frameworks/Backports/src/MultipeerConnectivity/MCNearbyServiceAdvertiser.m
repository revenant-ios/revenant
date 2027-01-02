#import "RevenantMCPrivate.h"
#import <MultipeerConnectivity/MCNearbyServiceAdvertiser.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

@interface RevenantMCInvitation : NSObject
@property (nonatomic, strong) RevenantMCConnection *connection;
@property (nonatomic, strong) MCPeerID *peer;
@property (nonatomic, strong) NSData *context;
@property (nonatomic, assign) MCEncryptionPreference remotePreference;
@property (nonatomic, assign) uint16_t remotePort;
@property (nonatomic, copy) void (^finished)(void);
@property (nonatomic, assign) BOOL claimed;
@end

@implementation RevenantMCInvitation
@synthesize connection = _connection;
@synthesize peer = _peer;
@synthesize context = _context;
@synthesize remotePreference = _remotePreference;
@synthesize remotePort = _remotePort;
@synthesize finished = _finished;
@synthesize claimed = _claimed;

- (BOOL)claim
{
    @synchronized (self) {
        if (_claimed) {
            return NO;
        }
        _claimed = YES;
        return YES;
    }
}
@end

@interface MCNearbyServiceAdvertiser () <NSNetServiceDelegate>
@end

@implementation MCNearbyServiceAdvertiser {
    MCPeerID *_myPeerID;
    NSDictionary *_discoveryInfo;
    NSString *_serviceType;
    __weak id<MCNearbyServiceAdvertiserDelegate> _delegate;
    RevenantMCListener *_listener;
    NSNetService *_service;
}

- (instancetype)initWithPeer:(MCPeerID *)myPeerID discoveryInfo:(NSDictionary *)info serviceType:(NSString *)serviceType
{
    if (myPeerID == nil) {
        [NSException raise:NSInvalidArgumentException format:@"MCNearbyServiceAdvertiser needs the local MCPeerID"];
    }
    if (!RevenantMCValidServiceType(serviceType)) {
        [NSException raise:NSInvalidArgumentException format:@"The service type %@ is not valid: 1 to 15 letters, digits and hyphens, with a letter and no leading, trailing or doubled hyphen", serviceType];
    }
    if (!RevenantMCValidDiscoveryInfo(info)) {
        [NSException raise:NSInvalidArgumentException format:@"A discovery info entry is longer than the 254 bytes of a TXT entry"];
    }
    if ((self = [super init])) {
        _myPeerID = myPeerID;
        _discoveryInfo = [info copy];
        _serviceType = [serviceType copy];
    }
    return self;
}

- (MCPeerID *)myPeerID
{
    return _myPeerID;
}

- (NSDictionary *)discoveryInfo
{
    return _discoveryInfo;
}

- (NSString *)serviceType
{
    return _serviceType;
}

- (id<MCNearbyServiceAdvertiserDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<MCNearbyServiceAdvertiserDelegate>)delegate
{
    _delegate = delegate;
}

- (uint16_t)revenantListeningPort
{
    return _listener.port;
}

- (NSData *)textRecord
{
    NSMutableDictionary *entries = [NSMutableDictionary dictionary];
    for (NSString *key in _discoveryInfo) {
        entries[key] = [_discoveryInfo[key] dataUsingEncoding:NSUTF8StringEncoding];
    }
    entries[REVENANT_MC_TXT_KEY_DISPLAY_NAME] = [_myPeerID.displayName dataUsingEncoding:NSUTF8StringEncoding];
    entries[REVENANT_MC_TXT_KEY_IDENTIFIER] = [_myPeerID.revenantIdentifier dataUsingEncoding:NSUTF8StringEncoding];
    entries[REVENANT_MC_TXT_KEY_VERSION] = [@(REVENANT_MC_PROTOCOL_VERSION).stringValue dataUsingEncoding:NSUTF8StringEncoding];
    return [NSNetService dataFromTXTRecordDictionary:entries];
}

- (void)startAdvertisingPeer
{
    if (_listener != nil) {
        return;
    }
    __weak MCNearbyServiceAdvertiser *weakSelf = self;
    RevenantMCListener *listener = [[RevenantMCListener alloc] initWithHandler:^(int descriptor, void (^finished)(void)) {
        MCNearbyServiceAdvertiser *advertiser = weakSelf;
        if (advertiser) {
            [advertiser receiveInvitationOn:descriptor finished:finished];
        } else {
            close(descriptor);
            finished();
        }
    }];
    if (![listener start]) {
        [self reportStartFailure];
        return;
    }
    _listener = listener;
    NSNetService *service = [[NSNetService alloc] initWithDomain:@"local." type:[NSString stringWithFormat:@"_%@._tcp.", _serviceType] name:RevenantMCRandomInstanceName() port:listener.port];
    service.delegate = self;
    [service setTXTRecordData:[self textRecord]];
    _service = service;
    [service publish];
}

- (void)reportStartFailure
{
    NSError *error = [NSError errorWithDomain:MCErrorDomain code:MCErrorUnavailable userInfo:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate advertiser:self didNotStartAdvertisingPeer:error];
    });
}

- (void)netService:(NSNetService *)sender didNotPublish:(NSDictionary *)errorDict
{
    [self reportStartFailure];
}

- (void)receiveInvitationOn:(int)descriptor finished:(void (^)(void))finished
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
    if (hello == nil) {
        [connection close];
        finished();
        return;
    }
    if (![connection readFrameType:&type payload:&payload] || type != RevenantMCFrameInvite) {
        [connection close];
        finished();
        return;
    }
    NSDictionary *invite = RevenantMCParseInvite(payload);
    if (invite == nil || [invite[@"mesh"] integerValue] != 0) {
        [connection close];
        finished();
        return;
    }
    [connection clearDeadline];
    RevenantMCInvitation *invitation = [[RevenantMCInvitation alloc] init];
    invitation.connection = connection;
    invitation.finished = finished;
    invitation.peer = [[MCPeerID alloc] initWithRevenantDisplayName:hello[@"peer"] identifier:hello[@"id"]];
    invitation.context = invite[@"context"];
    invitation.remotePreference = (MCEncryptionPreference)[hello[@"enc"] integerValue];
    invitation.remotePort = (uint16_t)[hello[@"port"] unsignedIntegerValue];
    __weak RevenantMCInvitation *weakInvitation = invitation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(REVENANT_MC_INVITATION_SECONDS * NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCInvitation *pending = weakInvitation;
        if (pending && [pending claim]) {
            [pending.connection close];
        }
        finished();
    });
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate advertiser:self didReceiveInvitationFromPeer:invitation.peer withContext:invitation.context invitationHandler:^(BOOL accept, MCSession *session) {
            if (![invitation claim]) {
                return;
            }
            [NSThread detachNewThreadWithBlock:^{
                [self answer:invitation accept:accept session:session];
            }];
        }];
    });
}

- (void)answer:(RevenantMCInvitation *)invitation accept:(BOOL)accept session:(MCSession *)session
{
    RevenantMCConnection *connection = invitation.connection;
    if (!accept || session == nil) {
        [connection writeFrameType:RevenantMCFrameDecline payload:[NSData data]];
        [connection close];
        invitation.finished();
        return;
    }
    RevenantMCSecurity decision = RevenantMCDecideSecurity(session.encryptionPreference, invitation.remotePreference);
    if (decision == RevenantMCSecurityRefuse) {
        [connection writeFrameType:RevenantMCFrameDecline payload:[NSData data]];
        [connection close];
        invitation.finished();
        return;
    }
    BOOL secure = decision == RevenantMCSecuritySecure;
    uint16_t port = [session revenantMeshPort];
    NSData *reply = RevenantMCEncodePropertyList(@{@"secure": @(secure), @"enc": @(session.encryptionPreference), @"port": @(port)});
    [connection setDeadline:[NSDate dateWithTimeIntervalSinceNow:REVENANT_MC_PREAUTH_SECONDS]];
    if (![connection writeFrameType:RevenantMCFrameAccept payload:reply]) {
        [connection close];
        invitation.finished();
        return;
    }
    if (secure && ![connection secureAsServer:YES identity:RevenantMCIdentityOf(session.securityIdentity)]) {
        [connection close];
        invitation.finished();
        return;
    }
    [connection clearDeadline];
    [session revenantAttachConnection:connection peer:invitation.peer secure:secure host:[connection remoteHost] port:invitation.remotePort initiated:NO];
    invitation.finished();
}

- (void)stopAdvertisingPeer
{
    _service.delegate = nil;
    [_service stop];
    _service = nil;
    [_listener stop];
    _listener = nil;
}

- (void)dealloc
{
    [self stopAdvertisingPeer];
}

@end
