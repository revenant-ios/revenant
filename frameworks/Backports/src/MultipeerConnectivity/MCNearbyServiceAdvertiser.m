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
@end

@implementation RevenantMCInvitation
@synthesize connection = _connection;
@synthesize peer = _peer;
@synthesize context = _context;
@synthesize remotePreference = _remotePreference;
@end

@interface MCNearbyServiceAdvertiser () <NSNetServiceDelegate>
@end

@implementation MCNearbyServiceAdvertiser {
    MCPeerID *_myPeerID;
    NSDictionary *_discoveryInfo;
    NSString *_serviceType;
    __weak id<MCNearbyServiceAdvertiserDelegate> _delegate;
    int _listener;
    uint16_t _listenPort;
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
        _listener = -1;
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
    if (_listener >= 0) {
        return;
    }
    int descriptor = socket(AF_INET, SOCK_STREAM, 0);
    int one = 1;
    setsockopt(descriptor, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_ANY);
    if (bind(descriptor, (struct sockaddr *)&address, sizeof address) != 0 || listen(descriptor, 16) != 0) {
        close(descriptor);
        [self reportStartFailure];
        return;
    }
    socklen_t length = sizeof address;
    getsockname(descriptor, (struct sockaddr *)&address, &length);
    _listener = descriptor;
    _listenPort = ntohs(address.sin_port);
    NSNetService *service = [[NSNetService alloc] initWithDomain:@"local." type:[NSString stringWithFormat:@"_%@._tcp.", _serviceType] name:RevenantMCRandomInstanceName() port:ntohs(address.sin_port)];
    service.delegate = self;
    [service setTXTRecordData:[self textRecord]];
    _service = service;
    [service publish];
    [NSThread detachNewThreadWithBlock:^{
        [self acceptLoop:descriptor];
    }];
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

- (void)acceptLoop:(int)listener
{
    while (YES) {
        int accepted = accept(listener, NULL, NULL);
        if (accepted < 0) {
            break;
        }
        [NSThread detachNewThreadWithBlock:^{
            [self receiveInvitationOn:accepted];
        }];
    }
}

- (void)receiveInvitationOn:(int)descriptor
{
    RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:descriptor];
    uint8_t type = 0;
    NSData *payload = nil;
    if (![connection readFrameType:&type payload:&payload] || type != RevenantMCFrameHello) {
        [connection close];
        return;
    }
    NSDictionary *hello = RevenantMCDecodePropertyList(payload);
    NSString *name = hello[@"peer"];
    NSString *identifier = hello[@"id"];
    if (![hello[@"v"] isEqual:@(REVENANT_MC_PROTOCOL_VERSION)] || name.length == 0 || identifier.length == 0 || name.length > 63 || [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 63) {
        [connection close];
        return;
    }
    if (![connection readFrameType:&type payload:&payload] || type != RevenantMCFrameInvite) {
        [connection close];
        return;
    }
    NSDictionary *invite = RevenantMCDecodePropertyList(payload);
    RevenantMCInvitation *invitation = [[RevenantMCInvitation alloc] init];
    invitation.connection = connection;
    invitation.peer = [[MCPeerID alloc] initWithRevenantDisplayName:name identifier:identifier];
    invitation.context = invite[@"context"];
    invitation.remotePreference = (MCEncryptionPreference)[hello[@"enc"] integerValue];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate advertiser:self didReceiveInvitationFromPeer:invitation.peer withContext:invitation.context invitationHandler:^(BOOL accept, MCSession *session) {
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
        return;
    }
    SecIdentityRef identity = RevenantMCIdentityOf(session.securityIdentity);
    RevenantMCSecurity decision = RevenantMCDecideSecurity(session.encryptionPreference, invitation.remotePreference, identity != NULL);
    if (decision == RevenantMCSecurityRefuse) {
        [connection writeFrameType:RevenantMCFrameDecline payload:[NSData data]];
        [connection close];
        return;
    }
    BOOL secure = decision == RevenantMCSecuritySecure;
    NSData *reply = RevenantMCEncodePropertyList(@{@"secure": @(secure), @"enc": @(session.encryptionPreference)});
    if (![connection writeFrameType:RevenantMCFrameAccept payload:reply]) {
        [connection close];
        return;
    }
    if (secure && ![connection secureAsServer:YES identity:identity]) {
        [connection close];
        return;
    }
    [session revenantAttachConnection:connection peer:invitation.peer secure:secure];
}

- (uint16_t)revenantListeningPort
{
    return _listenPort;
}

- (void)stopAdvertisingPeer
{
    [_service stop];
    _service = nil;
    if (_listener >= 0) {
        shutdown(_listener, SHUT_RDWR);
        close(_listener);
        _listener = -1;
    }
}

@end
