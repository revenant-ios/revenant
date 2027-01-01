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
    [_browser stop];
    _browser = nil;
    [_resolving removeAllObjects];
    [_found removeAllObjects];
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didFindService:(NSNetService *)service moreComing:(BOOL)moreComing
{
    [_resolving addObject:service];
    service.delegate = self;
    [service resolveWithTimeout:10];
}

- (void)netServiceBrowser:(NSNetServiceBrowser *)browser didRemoveService:(NSNetService *)service moreComing:(BOOL)moreComing
{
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
    if (![version isEqualToString:[@(REVENANT_MC_PROTOCOL_VERSION) stringValue]] || identifier.length == 0 || name.length == 0 || [name lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 63) {
        return;
    }
    if ([identifier isEqualToString:_myPeerID.revenantIdentifier]) {
        return;
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    for (NSString *key in entries) {
        if (![key hasPrefix:@"_"]) {
            info[key] = [[NSString alloc] initWithData:entries[key] encoding:NSUTF8StringEncoding];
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
    NSData *address = nil;
    for (NSData *candidate in found.service.addresses) {
        if (((const struct sockaddr *)candidate.bytes)->sa_family == AF_INET) {
            address = candidate;
            break;
        }
    }
    if (address == nil) {
        [session revenantInvitationFailedForPeer:peerID];
        return;
    }
    NSData *invitation = [context copy];
    [NSThread detachNewThreadWithBlock:^{
        RevenantMCSendInvitation(address, peerID, session, invitation, timeout, _myPeerID);
    }];
}

@end

void RevenantMCSendInvitation(NSData *address, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID)
{
    int descriptor = socket(AF_INET, SOCK_STREAM, 0);
    if (connect(descriptor, address.bytes, (socklen_t)address.length) != 0) {
        close(descriptor);
        [session revenantInvitationFailedForPeer:peerID];
        return;
    }
    RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:descriptor];
    NSData *hello = RevenantMCEncodePropertyList(@{
        @"v": @(REVENANT_MC_PROTOCOL_VERSION),
        @"peer": myPeerID.displayName,
        @"id": myPeerID.revenantIdentifier,
        @"enc": @(session.encryptionPreference),
        @"identity": @(session.securityIdentity.count > 0),
    });
    NSData *invite = RevenantMCEncodePropertyList(@{@"context": context ?: [NSData data]});
    __block BOOL answered = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        if (!answered) {
            [connection close];
        }
    });
    if (![connection writeFrameType:RevenantMCFrameHello payload:hello] || ![connection writeFrameType:RevenantMCFrameInvite payload:invite]) {
        [connection close];
        [session revenantInvitationFailedForPeer:peerID];
        return;
    }
    uint8_t type = 0;
    NSData *reply = nil;
    BOOL received = [connection readFrameType:&type payload:&reply];
    answered = YES;
    if (!received || type != RevenantMCFrameAccept) {
        [connection close];
        [session revenantInvitationFailedForPeer:peerID];
        return;
    }
    NSDictionary *fields = RevenantMCDecodePropertyList(reply);
    BOOL secure = [fields[@"secure"] boolValue];
    MCEncryptionPreference serverPreference = (MCEncryptionPreference)[fields[@"enc"] integerValue];
    MCEncryptionPreference local = session.encryptionPreference;
    BOOL allowed = secure ? (local != MCEncryptionNone && serverPreference != MCEncryptionNone)
                          : (local != MCEncryptionRequired && serverPreference != MCEncryptionRequired);
    if (!allowed || (secure && ![connection secureAsServer:NO identity:NULL])) {
        [connection close];
        [session revenantInvitationFailedForPeer:peerID];
        return;
    }
    [session revenantAttachConnection:connection peer:peerID secure:secure];
}
