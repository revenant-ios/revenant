#if defined(REVENANT_HOST_BUILD)
#import "../../src/MultipeerConnectivity/RevenantMCPrivate.h"
#endif

#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <MultipeerConnectivity/MCPeerID.h>
#import <MultipeerConnectivity/MCSession.h>
#import <MultipeerConnectivity/MCNearbyServiceAdvertiser.h>
#import <MultipeerConnectivity/MCNearbyServiceBrowser.h>
#import <netinet/in.h>
#import <unistd.h>

static NSString *const kServiceType = @"rvnt-sess";
static NSString *scratchDirectory;

static NSData *bytes_of(NSString *text)
{
    return [text dataUsingEncoding:NSUTF8StringEncoding];
}

static NSString *text_of(NSData *data)
{
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static NSString *state_name(MCSessionState state)
{
    switch (state) {
        case MCSessionStateConnected: return @"connected";
        case MCSessionStateConnecting: return @"connecting";
        default: return @"notConnected";
    }
}

static void say(NSString *line)
{
    printf("%s\n", line.UTF8String);
    fflush(stdout);
}

static NSArray *identity_from(NSString *path)
{
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data == nil) {
        return nil;
    }
    NSDictionary *options = @{(__bridge NSString *)kSecImportExportPassphrase: @"revenant"};
    CFArrayRef items = NULL;
    if (SecPKCS12Import((__bridge CFDataRef)data, (__bridge CFDictionaryRef)options, &items) != errSecSuccess) {
        return nil;
    }
    NSArray *imported = (__bridge_transfer NSArray *)items;
    NSDictionary *first = imported.firstObject;
    SecIdentityRef identity = (__bridge SecIdentityRef)first[(__bridge NSString *)kSecImportItemIdentity];
    return identity ? @[(__bridge id)identity] : nil;
}

@interface Side : NSObject <MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate>
@property (nonatomic, strong) MCPeerID *me;
@property (nonatomic, strong) MCSession *session;
@property (nonatomic, strong) MCNearbyServiceAdvertiser *advertiser;
@property (nonatomic, strong) MCNearbyServiceBrowser *browser;
@property (nonatomic, strong) MCPeerID *remote;
@property (nonatomic, assign) BOOL advertising;
@property (nonatomic, copy) NSString *mode;
@property (nonatomic, strong) NSMutableArray *held;
@end

@implementation Side

- (void)session:(MCSession *)session peer:(MCPeerID *)peerID didChangeState:(MCSessionState)state
{
    say([NSString stringWithFormat:@"state %@ %@", peerID.displayName, state_name(state)]);
    if (!self.advertising && state == MCSessionStateConnected) {
        [self scriptAfterConnect];
    }
}

- (void)session:(MCSession *)session didReceiveCertificate:(NSArray *)certificate fromPeer:(MCPeerID *)peerID certificateHandler:(void (^)(BOOL))certificateHandler
{
    say(certificate ? [NSString stringWithFormat:@"certificate %lu", (unsigned long)certificate.count] : @"certificate nil");
    certificateHandler(!(!self.advertising && [self.mode isEqualToString:@"rejected"]));
}

- (void)session:(MCSession *)session didReceiveData:(NSData *)data fromPeer:(MCPeerID *)peerID
{
    NSString *text = text_of(data);
    say([NSString stringWithFormat:@"data %@", text]);
    if (self.advertising && [text isEqualToString:@"ping"]) {
        [session sendData:bytes_of(@"pong") toPeers:@[peerID] withMode:MCSessionSendDataReliable error:NULL];
    }
}

- (void)session:(MCSession *)session didReceiveStream:(NSInputStream *)stream withName:(NSString *)streamName fromPeer:(MCPeerID *)peerID
{
    [stream open];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableData *collected = [NSMutableData data];
        uint8_t buffer[64];
        for (int attempt = 0; attempt < 500 && collected.length < 8; attempt++) {
            NSInteger count = [stream read:buffer maxLength:sizeof buffer];
            if (count > 0) {
                [collected appendBytes:buffer length:(NSUInteger)count];
            } else {
                usleep(2000);
            }
        }
        say([NSString stringWithFormat:@"stream %@ %@", streamName, text_of(collected)]);
    });
}

- (void)session:(MCSession *)session didStartReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID withProgress:(NSProgress *)progress
{
    say([NSString stringWithFormat:@"resource start %@", resourceName]);
}

- (void)session:(MCSession *)session didFinishReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID atURL:(NSURL *)localURL withError:(NSError *)error
{
    NSString *content = text_of([NSData dataWithContentsOfURL:localURL]);
    say([NSString stringWithFormat:@"resource %@ %@", resourceName, content]);
}

- (void)            advertiser:(MCNearbyServiceAdvertiser *)advertiser
  didReceiveInvitationFromPeer:(MCPeerID *)peerID
                   withContext:(NSData *)context
             invitationHandler:(void (^)(BOOL, MCSession *))invitationHandler
{
    NSString *answer = text_of(context);
    say([NSString stringWithFormat:@"invitation %@ %@", peerID.displayName, answer]);
    if ([answer isEqualToString:@"silent"]) {
        [self.held addObject:invitationHandler];
        return;
    }
    invitationHandler([answer isEqualToString:@"accept"], self.session);
}

- (void)browser:(MCNearbyServiceBrowser *)browser foundPeer:(MCPeerID *)peerID withDiscoveryInfo:(NSDictionary *)info
{
    say([NSString stringWithFormat:@"found %@ %@", peerID.displayName, info[@"role"]]);
    if (self.remote == nil) {
        self.remote = peerID;
        [self inviteWithContext:@"accept" timeout:20];
    }
}

- (void)browser:(MCNearbyServiceBrowser *)browser lostPeer:(MCPeerID *)peerID
{
    say([NSString stringWithFormat:@"lost %@", peerID.displayName]);
}

- (void)scriptAfterConnect
{
    MCSession *session = self.session;
    MCPeerID *remote = self.remote;
    if (![self.mode isEqualToString:@"plain"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_main_queue(), ^{
            [session sendData:bytes_of(@"ping") toPeers:@[remote] withMode:MCSessionSendDataReliable error:NULL];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            [session disconnect];
        });
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_main_queue(), ^{
        [session sendData:bytes_of(@"ping") toPeers:@[remote] withMode:MCSessionSendDataReliable error:NULL];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [session sendData:bytes_of(@"tick") toPeers:@[remote] withMode:MCSessionSendDataUnreliable error:NULL];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSOutputStream *stream = [session startStreamWithName:@"log" toPeer:remote error:NULL];
        [stream open];
        NSData *body = bytes_of(@"streamed");
        [stream write:body.bytes maxLength:body.length];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        NSURL *file = [NSURL fileURLWithPath:[scratchDirectory stringByAppendingPathComponent:@"resource.txt"]];
        [bytes_of(@"resource-body") writeToURL:file atomically:NO];
        [session sendResourceAtURL:file withName:@"resource.txt" toPeer:remote withCompletionHandler:^(NSError *error) {
            say([NSString stringWithFormat:@"resource sent %@", error ? @"failed" : @"ok"]);
        }];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [session disconnect];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 7 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [self inviteWithContext:@"decline" timeout:20];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        [self inviteWithContext:@"silent" timeout:3];
    });
}

- (void)inviteWithContext:(NSString *)context timeout:(NSTimeInterval)timeout
{
    NSString *portFile = [scratchDirectory stringByAppendingPathComponent:@"port.txt"];
    NSString *port = nil;
    for (int attempt = 0; attempt < 400 && port.length == 0; attempt++) {
        port = [NSString stringWithContentsOfFile:portFile encoding:NSUTF8StringEncoding error:NULL];
        if (port.length == 0) {
            usleep(25000);
        }
    }
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = htons((uint16_t)port.intValue);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    NSData *loopback = [NSData dataWithBytes:&address length:sizeof address];
    MCPeerID *remote = self.remote;
    MCSession *session = self.session;
    MCPeerID *me = self.me;
    NSData *body = bytes_of(context);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCSendInvitation(loopback, remote, session, body, timeout, me);
    });
}

@end

static void run_advertiser(Side *side)
{
    side.advertising = YES;
    side.advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:side.me discoveryInfo:@{@"role": @"host"} serviceType:kServiceType];
    side.advertiser.delegate = side;
    [side.advertiser startAdvertisingPeer];
    NSString *port = [NSString stringWithFormat:@"%u", (unsigned)[side.advertiser revenantListeningPort]];
    [port writeToFile:[scratchDirectory stringByAppendingPathComponent:@"port.txt"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    say(@"ready advertiser");
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:30]];
    say(@"end advertiser");
}

static void run_browser(Side *side)
{
    side.browser = [[MCNearbyServiceBrowser alloc] initWithPeer:side.me serviceType:kServiceType];
    side.browser.delegate = side;
    [side.browser startBrowsingForPeers];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:20]];
    say(@"end browser");
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        setlinebuf(stdout);
        BOOL advertise = argc > 1 && strcmp(argv[1], "advertise") == 0;
        scratchDirectory = argc > 2 ? [NSString stringWithUTF8String:argv[2]] : NSTemporaryDirectory();
        NSString *mode = argc > 3 ? [NSString stringWithUTF8String:argv[3]] : @"plain";
        NSArray *identity = argc > 4 ? identity_from([NSString stringWithUTF8String:argv[4]]) : nil;
        Side *side = [[Side alloc] init];
        side.mode = mode;
        side.held = [NSMutableArray array];
        side.me = [[MCPeerID alloc] initWithDisplayName:advertise ? @"sess-host" : @"sess-guest"];
        MCEncryptionPreference preference = [mode isEqualToString:@"plain"] ? MCEncryptionNone : MCEncryptionRequired;
        NSArray *own = advertise && ![mode isEqualToString:@"refused"] && ![mode isEqualToString:@"plain"] ? identity : nil;
        side.session = [[MCSession alloc] initWithPeer:side.me securityIdentity:own encryptionPreference:preference];
        side.session.delegate = side;
        if (advertise) {
            run_advertiser(side);
        } else {
            run_browser(side);
        }
    }
    return 0;
}
