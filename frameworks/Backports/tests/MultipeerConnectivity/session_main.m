#if defined(REVENANT_HOST_BUILD)
#import "../../src/MultipeerConnectivity/RevenantMCPrivate.h"
#endif

#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <MultipeerConnectivity/MCPeerID.h>
#import <MultipeerConnectivity/MCSession.h>
#import <MultipeerConnectivity/MCNearbyServiceAdvertiser.h>
#import <MultipeerConnectivity/MCNearbyServiceBrowser.h>
#import <arpa/inet.h>
#import <fcntl.h>
#import <netinet/in.h>
#import <pthread.h>
#import <stdio.h>
#import <sys/socket.h>
#import <unistd.h>

static NSString *serviceType(void)
{
    const char *type = getenv("REVENANT_SERVICE_TYPE");
    if (type == NULL) {
        fprintf(stderr, "REVENANT_SERVICE_TYPE is unset\n");
        exit(2);
    }
    return [NSString stringWithUTF8String:type];
}
static NSString *scratchDirectory;
static NSString *mode;
static uint16_t relayPort;
static FILE *wireLog;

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

static void pump(int from, int to)
{
    uint8_t buffer[4096];
    ssize_t count;
    while ((count = recv(from, buffer, sizeof buffer, 0)) > 0) {
        if (wireLog) {
            fwrite(buffer, 1, (size_t)count, wireLog);
            fflush(wireLog);
        }
        ssize_t offset = 0;
        while (offset < count) {
            ssize_t sent = send(to, buffer + offset, (size_t)(count - offset), 0);
            if (sent <= 0) {
                return;
            }
            offset += sent;
        }
    }
    shutdown(to, SHUT_WR);
}

static void *relay_both(void *argument)
{
    int *sockets = argument;
    pump(sockets[0], sockets[1]);
    return NULL;
}

static void *relay_main(void *argument)
{
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    bind(listener, (struct sockaddr *)&address, sizeof address);
    listen(listener, 4);
    socklen_t length = sizeof address;
    getsockname(listener, (struct sockaddr *)&address, &length);
    relayPort = ntohs(address.sin_port);
    int browser = accept(listener, NULL, NULL);
    NSString *port = [NSString stringWithContentsOfFile:[scratchDirectory stringByAppendingPathComponent:@"port.txt"] encoding:NSUTF8StringEncoding error:NULL];
    struct sockaddr_in target = {0};
    target.sin_len = sizeof target;
    target.sin_family = AF_INET;
    target.sin_port = htons((uint16_t)port.intValue);
    target.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    int advertiser = socket(AF_INET, SOCK_STREAM, 0);
    if (connect(advertiser, (struct sockaddr *)&target, sizeof target) != 0) {
        return NULL;
    }
    int backward[2] = {advertiser, browser};
    pthread_t thread;
    pthread_create(&thread, NULL, relay_both, backward);
    pump(browser, advertiser);
    pthread_join(thread, NULL);
    return NULL;
}

static void start_relay(void)
{
    wireLog = fopen([scratchDirectory stringByAppendingPathComponent:@"wire.bin"].UTF8String, "wb");
    pthread_t thread;
    pthread_create(&thread, NULL, relay_main, NULL);
    for (int attempt = 0; attempt < 400 && relayPort == 0; attempt++) {
        usleep(10000);
    }
}

@interface Side : NSObject <MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate>
@property (nonatomic, strong) MCPeerID *me;
@property (nonatomic, strong) MCSession *session;
@property (nonatomic, strong) MCNearbyServiceAdvertiser *advertiser;
@property (nonatomic, strong) MCNearbyServiceBrowser *browser;
@property (nonatomic, strong) MCPeerID *remote;
@property (nonatomic, assign) BOOL advertising;
@property (nonatomic, strong) NSMutableArray *held;
@end

@implementation Side

- (void)session:(MCSession *)session peer:(MCPeerID *)peerID didChangeState:(MCSessionState)state
{
    say([NSString stringWithFormat:@"state %@ %@", peerID.displayName, state_name(state)]);
    if (!self.advertising && state == MCSessionStateConnected && [peerID isEqual:self.remote]) {
        [self scriptAfterConnect];
    }
    if (state == MCSessionStateConnected && [mode isEqualToString:@"mesh"] && !self.advertising && ![peerID isEqual:self.remote]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            [self.session sendData:bytes_of([NSString stringWithFormat:@"hello from %@", self.me.displayName]) toPeers:@[peerID] withMode:MCSessionSendDataReliable error:NULL];
        });
    }
}

- (void)session:(MCSession *)session didReceiveCertificate:(NSArray *)certificate fromPeer:(MCPeerID *)peerID certificateHandler:(void (^)(BOOL))certificateHandler
{
    say(certificate ? [NSString stringWithFormat:@"certificate %lu", (unsigned long)certificate.count] : @"certificate nil");
    certificateHandler(!(!self.advertising && [mode isEqualToString:@"rejected"]));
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
    if ([mode isEqualToString:@"leave"]) {
        exit(0);
    }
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
    if (self.remote == nil && [peerID.displayName isEqualToString:@"sess-host"]) {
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
    if ([mode isEqualToString:@"mesh"]) {
        return;
    }
    if ([mode isEqualToString:@"leave"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 0), dispatch_get_main_queue(), ^{
            NSURL *file = [NSURL fileURLWithPath:[scratchDirectory stringByAppendingPathComponent:@"resource.txt"]];
            [bytes_of(@"resource-body") writeToURL:file atomically:NO];
            [session sendResourceAtURL:file withName:@"resource.txt" toPeer:remote withCompletionHandler:^(NSError *error) {
                say([NSString stringWithFormat:@"resource sent %@", error ? [NSString stringWithFormat:@"failed %ld", (long)error.code] : @"ok"]);
            }];
        });
        return;
    }
    if (![mode isEqualToString:@"plain"]) {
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

- (NSArray *)loopbackAddressesOnPort:(uint16_t)port
{
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    return @[[NSData dataWithBytes:&address length:sizeof address]];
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
    NSArray *addresses = [self loopbackAddressesOnPort:(uint16_t)port.intValue];
    if ([mode isEqualToString:@"default"] && [context isEqualToString:@"accept"]) {
        addresses = [self loopbackAddressesOnPort:relayPort];
    }
    if ([mode isEqualToString:@"ipv6"]) {
        struct sockaddr_in6 address = {0};
        address.sin6_len = sizeof address;
        address.sin6_family = AF_INET6;
        address.sin6_port = htons((uint16_t)port.intValue);
        address.sin6_addr = in6addr_loopback;
        struct sockaddr_in closed = {0};
        closed.sin_len = sizeof closed;
        closed.sin_family = AF_INET;
        closed.sin_port = htons(1);
        closed.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        addresses = @[[NSData dataWithBytes:&closed length:sizeof closed], [NSData dataWithBytes:&address length:sizeof address]];
    }
    MCPeerID *remote = self.remote;
    MCSession *session = self.session;
    MCPeerID *me = self.me;
    NSData *body = bytes_of(context);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCSendInvitation(addresses, remote, session, body, timeout, me, nil);
    });
}

@end

static void run_advertiser(Side *side)
{
    side.advertising = YES;
    side.advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:side.me discoveryInfo:@{@"role": @"host"} serviceType:serviceType()];
    side.advertiser.delegate = side;
    [side.advertiser startAdvertisingPeer];
    NSString *port = [NSString stringWithFormat:@"%u", (unsigned)[side.advertiser revenantListeningPort]];
    [port writeToFile:[scratchDirectory stringByAppendingPathComponent:@"port.txt"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    say(@"ready advertiser");
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:40]];
    say(@"end advertiser");
}

static void run_browser(Side *side)
{
    side.browser = [[MCNearbyServiceBrowser alloc] initWithPeer:side.me serviceType:serviceType()];
    side.browser.delegate = side;
    if ([mode isEqualToString:@"default"]) {
        start_relay();
    }
    [side.browser startBrowsingForPeers];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:30]];
    say(@"end browser");
}

static void run_connect_timeout(void)
{
    int listener = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    bind(listener, (struct sockaddr *)&address, sizeof address);
    listen(listener, 4);
    socklen_t length = sizeof address;
    getsockname(listener, (struct sockaddr *)&address, &length);
    NSData *open = [NSData dataWithBytes:&address length:sizeof address];
    int expired = RevenantMCConnectAny(@[open], [NSDate dateWithTimeIntervalSinceNow:-1]);
    say(expired < 0 ? @"expired deadline makes no connection" : @"expired deadline connected");
    close(listener);
    NSDate *started = [NSDate date];
    int refused = RevenantMCConnectAny(@[open], [NSDate dateWithTimeIntervalSinceNow:5]);
    NSTimeInterval elapsed = -[started timeIntervalSinceNow];
    say(refused < 0 && elapsed < 2 ? @"refused address fails at once" : [NSString stringWithFormat:@"refused address waited %.2f s", elapsed]);
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        setlinebuf(stdout);
        if (argc > 1 && strcmp(argv[1], "connect-timeout") == 0) {
            run_connect_timeout();
            return 0;
        }
        BOOL advertise = argc > 1 && strcmp(argv[1], "advertise") == 0;
        scratchDirectory = argc > 2 ? [NSString stringWithUTF8String:argv[2]] : NSTemporaryDirectory();
        mode = argc > 3 ? [NSString stringWithUTF8String:argv[3]] : @"plain";
        NSString *guest = argc > 4 ? [NSString stringWithUTF8String:argv[4]] : @"sess-guest";
        NSArray *identity = argc > 5 ? identity_from([NSString stringWithUTF8String:argv[5]]) : nil;
        Side *side = [[Side alloc] init];
        side.held = [NSMutableArray array];
        side.me = [[MCPeerID alloc] initWithDisplayName:advertise ? @"sess-host" : guest];
        MCEncryptionPreference preference = MCEncryptionRequired;
        NSArray *own = nil;
        if ([mode isEqualToString:@"plain"] || [mode isEqualToString:@"leave"]) {
            preference = MCEncryptionNone;
        } else if ([mode isEqualToString:@"refused"]) {
            preference = advertise ? MCEncryptionNone : MCEncryptionRequired;
        } else if ([mode isEqualToString:@"secure"] || [mode isEqualToString:@"rejected"]) {
            own = identity;
        }
        if ([mode isEqualToString:@"default"] || [mode isEqualToString:@"mesh"] || [mode isEqualToString:@"ipv6"]) {
            side.session = [[MCSession alloc] initWithPeer:side.me];
        } else {
            side.session = [[MCSession alloc] initWithPeer:side.me securityIdentity:own encryptionPreference:preference];
        }
        side.session.delegate = side;
        if (advertise) {
            run_advertiser(side);
        } else {
            run_browser(side);
        }
    }
    return 0;
}
