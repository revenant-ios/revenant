#import "RevenantMCPrivate.h"
#import <MultipeerConnectivity/MCNearbyServiceBrowser.h>
#import <netinet/in.h>
#import <sys/socket.h>
#import <unistd.h>

@interface RevenantMCFoundPeer : NSObject
@property (nonatomic, strong) NSNetService *service;
@property (nonatomic, strong) MCPeerID *peer;
@property (nonatomic, strong) NSDictionary *info;
@end

@implementation RevenantMCFoundPeer
@synthesize service = _service;
@synthesize peer = _peer;
@synthesize info = _info;
@end

@interface MCNearbyServiceBrowser () <NSNetServiceBrowserDelegate, NSNetServiceDelegate>
@end

@implementation MCNearbyServiceBrowser {
    MCPeerID *_myPeerID;
    NSString *_serviceType;
    __weak id<MCNearbyServiceBrowserDelegate> _delegate;
    NSNetServiceBrowser *_browser;
    NSMutableArray *_resolving;
    NSMutableDictionary *_found;
}

- (instancetype)initWithPeer:(MCPeerID *)myPeerID serviceType:(NSString *)serviceType
{
    if (myPeerID == nil) {
        [NSException raise:NSInvalidArgumentException format:@"MCNearbyServiceBrowser needs the local MCPeerID"];
    }
    if (!RevenantMCValidServiceType(serviceType)) {
        [NSException raise:NSInvalidArgumentException format:@"The service type %@ is not valid: 1 to 15 letters, digits and hyphens, with a letter and no leading, trailing or doubled hyphen", serviceType];
    }
    if ((self = [super init])) {
        _myPeerID = myPeerID;
        _serviceType = [serviceType copy];
        _resolving = [NSMutableArray array];
        _found = [NSMutableDictionary dictionary];
    }
    return self;
}

- (MCPeerID *)myPeerID
{
    return _myPeerID;
}

- (NSString *)serviceType
{
    return _serviceType;
}

- (id<MCNearbyServiceBrowserDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<MCNearbyServiceBrowserDelegate>)delegate
{
    _delegate = delegate;
}

- (void)startBrowsingForPeers
{
    if (_browser) {
        return;
    }
    _browser = [[NSNetServiceBrowser alloc] init];
    _browser.delegate = self;
    [_browser searchForServicesOfType:[NSString stringWithFormat:@"_%@._tcp.", _serviceType] inDomain:@"local."];
}

- (void)stopBrowsingForPeers
{
    _browser.delegate = nil;
    [_browser stop];
    _browser = nil;
    for (NSNetService *service in _resolving) {
        service.delegate = nil;
        [service stop];
    }
    for (RevenantMCFoundPeer *found in _found.allValues) {
        found.service.delegate = nil;
    }
    [_resolving removeAllObjects];
    [_found removeAllObjects];
}

- (void)dealloc
{
    [self stopBrowsingForPeers];
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didFindService:(NSNetService *)service moreComing:(BOOL)moreComing
{
    [_resolving addObject:service];
    service.delegate = self;
    [service resolveWithTimeout:10];
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didRemoveService:(NSNetService *)service moreComing:(BOOL)moreComing
{
    for (NSNetService *resolving in [_resolving copy]) {
        if ([resolving isEqual:service]) {
            resolving.delegate = nil;
            [resolving stop];
            [_resolving removeObject:resolving];
        }
    }
    NSString *identifier = nil;
    for (NSString *key in _found) {
        if ([[(RevenantMCFoundPeer *)_found[key] service] isEqual:service]) {
            identifier = key;
        }
    }
    if (identifier == nil) {
        return;
    }
    RevenantMCFoundPeer *found = _found[identifier];
    [_found removeObjectForKey:identifier];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate browser:self lostPeer:found.peer];
    });
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didNotSearch:(NSDictionary *)errorDict
{
    NSError *error = [NSError errorWithDomain:MCErrorDomain code:MCErrorUnavailable userInfo:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate browser:self didNotStartBrowsingForPeers:error];
    });
}

- (void)netServiceDidResolveAddress:(NSNetService *)service
{
    [_resolving removeObject:service];
    NSDictionary *entries = [NSNetService dictionaryFromTXTRecordData:service.TXTRecordData];
    NSString *version = [[NSString alloc] initWithData:entries[REVENANT_MC_TXT_KEY_VERSION] encoding:NSUTF8StringEncoding];
    NSString *identifier = [[NSString alloc] initWithData:entries[REVENANT_MC_TXT_KEY_IDENTIFIER] encoding:NSUTF8StringEncoding];
    NSString *name = [[NSString alloc] initWithData:entries[REVENANT_MC_TXT_KEY_DISPLAY_NAME] encoding:NSUTF8StringEncoding];
    if (![version isEqualToString:[@(REVENANT_MC_PROTOCOL_VERSION) stringValue]] || identifier.length == 0 || identifier.length > REVENANT_MC_IDENTIFIER_LIMIT || name.length == 0 || [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 63) {
        return;
    }
    if ([identifier isEqualToString:_myPeerID.revenantIdentifier]) {
        return;
    }
    RevenantMCFoundPeer *known = _found[identifier];
    if (known != nil) {
        known.service = service;
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    for (NSString *key in entries) {
        if (![key hasPrefix:@"_"]) {
            NSString *value = [[NSString alloc] initWithData:entries[key] encoding:NSUTF8StringEncoding];
            if (value) {
                info[key] = value;
            }
        }
    }
    RevenantMCFoundPeer *found = [[RevenantMCFoundPeer alloc] init];
    found.service = service;
    found.peer = [[MCPeerID alloc] initWithRevenantDisplayName:name identifier:identifier];
    found.info = info;
    _found[identifier] = found;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate browser:self foundPeer:found.peer withDiscoveryInfo:info.count > 0 ? info : nil];
    });
}

- (void)netService:(NSNetService *)service didNotResolve:(NSDictionary *)errorDict
{
    [_resolving removeObject:service];
}

- (void)invitePeer:(MCPeerID *)peerID toSession:(MCSession *)session withContext:(NSData *)context timeout:(NSTimeInterval)timeout
{
    RevenantMCFoundPeer *found = _found[peerID.revenantIdentifier];
    if (found == nil || session == nil) {
        return;
    }
    NSArray *addresses = found.service.addresses ?: @[];
    NSData *body = [context copy];
    MCPeerID *me = _myPeerID;
    [NSThread detachNewThreadWithBlock:^{
        RevenantMCSendInvitation(addresses, peerID, session, body, timeout, me, nil);
    }];
}

@end

void RevenantMCSendInvitation(NSArray *addresses, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID, NSString *introduction)
{
    BOOL mesh = introduction != nil;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    int descriptor = RevenantMCConnectAny(addresses, deadline);
    if (descriptor < 0) {
        if (!mesh) {
            [session revenantInvitationFailedForPeer:peerID];
        }
        return;
    }
    RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:descriptor];
    [connection setPayloadLimit:REVENANT_MC_PREAUTH_PAYLOAD];
    [connection setDeadline:deadline];
    NSData *hello = RevenantMCEncodePropertyList(@{
        @"v": @(REVENANT_MC_PROTOCOL_VERSION),
        @"peer": myPeerID.displayName,
        @"id": myPeerID.revenantIdentifier,
        @"enc": @(session.encryptionPreference),
        @"identity": @(session.securityIdentity.count > 0),
        @"port": @([session revenantMeshPort]),
    });
    NSMutableDictionary *inviteFields = [NSMutableDictionary dictionaryWithDictionary:@{@"context": context ?: [NSData data], @"mesh": @(mesh)}];
    if (mesh) {
        inviteFields[@"secret"] = introduction;
    }
    NSData *invite = RevenantMCEncodePropertyList(inviteFields);
    uint8_t type = 0;
    NSData *reply = nil;
    BOOL accepted = [connection writeFrameType:RevenantMCFrameHello payload:hello]
        && [connection writeFrameType:RevenantMCFrameInvite payload:invite]
        && [connection readFrameType:&type payload:&reply]
        && type == RevenantMCFrameAccept;
    if (!accepted) {
        [connection close];
        if (!mesh) {
            [session revenantInvitationFailedForPeer:peerID];
        }
        return;
    }
    NSDictionary *fields = RevenantMCParseAccept(reply);
    if (fields == nil) {
        [connection close];
        if (!mesh) {
            [session revenantInvitationFailedForPeer:peerID];
        }
        return;
    }
    BOOL secure = [fields[@"secure"] integerValue] != 0;
    MCEncryptionPreference serverPreference = (MCEncryptionPreference)[fields[@"enc"] integerValue];
    uint16_t remotePort = (uint16_t)[fields[@"port"] unsignedIntegerValue];
    MCEncryptionPreference local = session.encryptionPreference;
    BOOL allowed = secure ? (local != MCEncryptionNone && serverPreference != MCEncryptionNone)
                          : (local != MCEncryptionRequired && serverPreference != MCEncryptionRequired);
    if (!allowed || (secure && ![connection secureAsServer:NO identity:RevenantMCIdentityOf(session.securityIdentity)])) {
        [connection close];
        if (!mesh) {
            [session revenantInvitationFailedForPeer:peerID];
        }
        return;
    }
    [connection clearDeadline];
    [session revenantAttachConnection:connection peer:peerID secure:secure host:[connection remoteHost] port:remotePort initiated:YES];
}
