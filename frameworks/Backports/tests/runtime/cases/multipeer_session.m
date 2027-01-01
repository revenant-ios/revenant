#import "../app/revenant_check.h"
#import <Foundation/Foundation.h>
#import <MultipeerConnectivity/MultipeerConnectivity.h>
#import <arpa/inet.h>
#import <netinet/in.h>

@interface MCNearbyServiceAdvertiser (RevenantRuntime)
- (uint16_t)revenantListeningPort;
@end

extern void RevenantMCSendInvitation(NSArray *addresses, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID, NSString *introduction);

@interface RevenantRuntimeSide : NSObject <MCSessionDelegate, MCNearbyServiceAdvertiserDelegate>
@property (nonatomic, strong) MCSession *session;
@property (nonatomic, strong) NSMutableArray *states;
@property (nonatomic, strong) NSMutableArray *messages;
@property (nonatomic, strong) NSMutableData *streamed;
@property (nonatomic, strong) NSInputStream *stream;
@property (nonatomic, strong) NSString *resource;
@property (nonatomic, strong) NSString *advertiserFailure;
@end

@implementation RevenantRuntimeSide
- (instancetype)init
{
    if ((self = [super init])) {
        _states = [NSMutableArray array];
        _messages = [NSMutableArray array];
        _streamed = [NSMutableData data];
    }
    return self;
}

- (void)session:(MCSession *)session peer:(MCPeerID *)peerID didChangeState:(MCSessionState)state
{
    @synchronized (self) {
        [self.states addObject:[NSString stringWithFormat:@"%ld", (long)state]];
    }
}

- (void)session:(MCSession *)session didReceiveData:(NSData *)data fromPeer:(MCPeerID *)peerID
{
    @synchronized (self) {
        [self.messages addObject:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]];
    }
}

- (void)session:(MCSession *)session didReceiveStream:(NSInputStream *)stream withName:(NSString *)streamName fromPeer:(MCPeerID *)peerID
{
    [stream open];
    self.stream = stream;
}

- (void)session:(MCSession *)session didStartReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID withProgress:(NSProgress *)progress
{
}

- (void)session:(MCSession *)session didFinishReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID atURL:(NSURL *)localURL withError:(NSError *)error
{
    @synchronized (self) {
        self.resource = error ? nil : [[NSString alloc] initWithData:[NSData dataWithContentsOfURL:localURL] encoding:NSUTF8StringEncoding];
    }
}

- (void)advertiser:(MCNearbyServiceAdvertiser *)advertiser didReceiveInvitationFromPeer:(MCPeerID *)peerID withContext:(NSData *)context invitationHandler:(void (^)(BOOL, MCSession *))invitationHandler
{
    invitationHandler(YES, self.session);
}

- (void)advertiser:(MCNearbyServiceAdvertiser *)advertiser didNotStartAdvertisingPeer:(NSError *)error
{
    @synchronized (self) {
        self.advertiserFailure = error.localizedDescription;
    }
}

- (BOOL)hasState:(MCSessionState)state
{
    @synchronized (self) {
        return [self.states containsObject:[NSString stringWithFormat:@"%ld", (long)state]];
    }
}

- (BOOL)hasMessage:(NSString *)text
{
    @synchronized (self) {
        return [self.messages containsObject:text];
    }
}

- (void)readStream
{
    uint8_t buffer[64];
    NSInteger count = [self.stream read:buffer maxLength:sizeof buffer];
    if (count > 0) {
        [self.streamed appendBytes:buffer length:(NSUInteger)count];
    }
}
@end

static void run_until(NSTimeInterval seconds, BOOL (^done)(void))
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [limit timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    }
}

REVENANT_CASE(multipeer_session)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"runtime-host"];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"runtime-guest"];

    RevenantRuntimeSide *host = [[RevenantRuntimeSide alloc] init];
    host.session = negative ? [[MCSession alloc] initWithPeer:hostPeer securityIdentity:nil encryptionPreference:MCEncryptionNone] : [[MCSession alloc] initWithPeer:hostPeer];
    host.session.delegate = host;
    MCNearbyServiceAdvertiser *advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:hostPeer discoveryInfo:nil serviceType:@"rvnt-run"];
    advertiser.delegate = host;
    [advertiser startAdvertisingPeer];
    run_until(1, ^BOOL {
        return NO;
    });
    uint16_t port = [advertiser revenantListeningPort];
    @synchronized (host) {
        revenant_expect_true(@"the advertiser listens on a port", port != 0, host.advertiserFailure ?: @"no listening port and no error");
    }

    RevenantRuntimeSide *guest = [[RevenantRuntimeSide alloc] init];
    guest.session = [[MCSession alloc] initWithPeer:guestPeer];
    guest.session.delegate = guest;
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    struct sockaddr_in6 loopback6 = {0};
    loopback6.sin6_len = sizeof loopback6;
    loopback6.sin6_family = AF_INET6;
    loopback6.sin6_port = htons(port);
    loopback6.sin6_addr = in6addr_loopback;
    NSArray *addresses = @[[NSData dataWithBytes:&address length:sizeof address], [NSData dataWithBytes:&loopback6 length:sizeof loopback6]];
    NSData *accept = [@"accept" dataUsingEncoding:NSUTF8StringEncoding];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCSendInvitation(addresses, hostPeer, guest.session, accept, 20, guestPeer, nil);
    });

    run_until(15, ^BOOL {
        return [guest hasState:MCSessionStateConnected] && [host hasState:MCSessionStateConnected];
    });
    BOOL connected = [guest hasState:MCSessionStateConnected] && [host hasState:MCSessionStateConnected];
    revenant_expect_true(@"the default session connects encrypted to the other session", connected,
                         negative ? @"the required side refused the host's none preference, as it must" : @"the invitation did not connect");
    if (!connected) {
        [advertiser stopAdvertisingPeer];
        return;
    }

    NSError *error = nil;
    [guest.session sendData:[@"ping" dataUsingEncoding:NSUTF8StringEncoding] toPeers:@[hostPeer] withMode:MCSessionSendDataReliable error:&error];
    [host.session sendData:[@"pong" dataUsingEncoding:NSUTF8StringEncoding] toPeers:@[guestPeer] withMode:MCSessionSendDataReliable error:NULL];
    run_until(5, ^BOOL {
        return [host hasMessage:@"ping"] && [guest hasMessage:@"pong"];
    });
    revenant_expect_true(@"data sent by the guest arrives at the host", [host hasMessage:@"ping"], error.localizedDescription ?: @"no message");
    revenant_expect_true(@"data sent by the host arrives at the guest", [guest hasMessage:@"pong"], @"no message");

    NSOutputStream *output = [guest.session startStreamWithName:@"log" toPeer:hostPeer error:&error];
    [output open];
    NSData *body = [@"streamed" dataUsingEncoding:NSUTF8StringEncoding];
    [output write:body.bytes maxLength:body.length];
    run_until(5, ^BOOL {
        [host readStream];
        return host.streamed.length >= body.length;
    });
    revenant_expect_true(@"a stream carries its bytes to the host", [[[NSString alloc] initWithData:host.streamed encoding:NSUTF8StringEncoding] isEqualToString:@"streamed"],
                         @"the host read a different stream");

    NSURL *file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"runtime-resource.txt"]];
    [[@"resource-body" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file atomically:NO];
    __block BOOL acknowledged = NO;
    __block NSError *resourceError = nil;
    [guest.session sendResourceAtURL:file withName:@"runtime-resource.txt" toPeer:hostPeer withCompletionHandler:^(NSError *sendError) {
        resourceError = sendError;
        acknowledged = YES;
    }];
    run_until(10, ^BOOL {
        return acknowledged;
    });
    revenant_expect_true(@"a resource is acknowledged by the host", acknowledged && resourceError == nil, resourceError.localizedDescription ?: @"no acknowledgement");
    @synchronized (host) {
        revenant_expect_true(@"the host receives the resource contents", [host.resource isEqualToString:@"resource-body"], host.resource ?: @"no resource");
    }

    [guest.session disconnect];
    [advertiser stopAdvertisingPeer];
}
