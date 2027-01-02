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
#import <dirent.h>
#import <fcntl.h>
#import <mach/mach.h>
#import <netinet/in.h>
#import <poll.h>
#import <stdio.h>
#import <sys/socket.h>
#import <unistd.h>

static NSString *serviceType(void)
{
    static NSString *type;
    if (type == nil) {
        type = [NSString stringWithFormat:@"rvp-%08x", arc4random()];
    }
    return type;
}

static NSString *const kSecret = @"0123456789abcdef0123456789abcdef";

static void fail(NSString *what)
{
    fprintf(stderr, "FAIL %s\n", what.UTF8String);
    fflush(stderr);
    exit(1);
}

static void check(BOOL condition, NSString *what)
{
    if (!condition) {
        fail(what);
    }
    printf("ok %s\n", what.UTF8String);
    fflush(stdout);
}

static void spin(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static BOOL until(NSTimeInterval seconds, BOOL (^done)(void))
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [limit timeIntervalSinceNow] > 0) {
        spin(0.02);
    }
    return done();
}

static NSArray *loopback(uint16_t port)
{
    struct sockaddr_in address = {0};
    address.sin_len = sizeof address;
    address.sin_family = AF_INET;
    address.sin_port = htons(port);
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    return @[[NSData dataWithBytes:&address length:sizeof address]];
}

static NSData *text(NSString *string)
{
    return [string dataUsingEncoding:NSUTF8StringEncoding];
}

static NSData *plist(id object)
{
    return RevenantMCEncodePropertyList(object);
}

static int countDescriptors(void)
{
    int count = 0;
    DIR *directory = opendir("/dev/fd");
    struct dirent *entry;
    while (directory && (entry = readdir(directory)) != NULL) {
        count++;
    }
    if (directory) {
        closedir(directory);
    }
    return count;
}

static int countThreads(void)
{
    thread_act_array_t threads = NULL;
    mach_msg_type_number_t count = 0;
    task_threads(mach_task_self(), &threads, &count);
    vm_deallocate(mach_task_self(), (vm_address_t)threads, count * sizeof(thread_t));
    return (int)count;
}

@interface Recorder : NSObject <MCSessionDelegate>
@property (nonatomic, strong) NSMutableArray *events;
@property (nonatomic, strong) NSMutableArray *messages;
@property (nonatomic, strong) NSMutableArray *streams;
@property (nonatomic, strong) NSMutableArray *resources;
@property (nonatomic, strong) NSMutableArray *started;
@end

@implementation Recorder
- (instancetype)init
{
    if ((self = [super init])) {
        _events = [NSMutableArray array];
        _messages = [NSMutableArray array];
        _streams = [NSMutableArray array];
        _resources = [NSMutableArray array];
        _started = [NSMutableArray array];
    }
    return self;
}

- (void)session:(MCSession *)session peer:(MCPeerID *)peerID didChangeState:(MCSessionState)state
{
    @synchronized (self) {
        [self.events addObject:[NSString stringWithFormat:@"%ld %@", (long)state, peerID.displayName]];
    }
}

- (void)session:(MCSession *)session didReceiveData:(NSData *)data fromPeer:(MCPeerID *)peerID
{
    @synchronized (self) {
        [self.messages addObject:data];
    }
}

- (void)session:(MCSession *)session didReceiveStream:(NSInputStream *)stream withName:(NSString *)streamName fromPeer:(MCPeerID *)peerID
{
    @synchronized (self) {
        [self.streams addObject:stream];
    }
}

- (void)session:(MCSession *)session didStartReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID withProgress:(NSProgress *)progress
{
    @synchronized (self) {
        [self.started addObject:resourceName];
    }
}

- (void)session:(MCSession *)session didFinishReceivingResourceWithName:(NSString *)resourceName fromPeer:(MCPeerID *)peerID atURL:(NSURL *)localURL withError:(NSError *)error
{
    @synchronized (self) {
        [self.resources addObject:@{@"name": resourceName ?: @"", @"url": localURL ?: [NSNull null], @"error": error ?: [NSNull null]}];
    }
}

- (BOOL)isConnectedTo:(NSString *)name
{
    @synchronized (self) {
        return [self.events containsObject:[NSString stringWithFormat:@"%ld %@", (long)MCSessionStateConnected, name]];
    }
}

- (BOOL)isDisconnectedFrom:(NSString *)name
{
    @synchronized (self) {
        return [self.events containsObject:[NSString stringWithFormat:@"%ld %@", (long)MCSessionStateNotConnected, name]];
    }
}

- (NSUInteger)messageCount
{
    @synchronized (self) {
        return self.messages.count;
    }
}

- (BOOL)hasMessage:(NSString *)string
{
    @synchronized (self) {
        for (NSData *data in self.messages) {
            if ([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] isEqualToString:string]) {
                return YES;
            }
        }
        return NO;
    }
}
@end

@interface Acceptor : NSObject <MCNearbyServiceAdvertiserDelegate>
@property (nonatomic, weak) MCSession *session;
@end

@implementation Acceptor
- (void)advertiser:(MCNearbyServiceAdvertiser *)advertiser didReceiveInvitationFromPeer:(MCPeerID *)peerID withContext:(NSData *)context invitationHandler:(void (^)(BOOL, MCSession *))invitationHandler
{
    invitationHandler(YES, self.session);
}
@end

static MCNearbyServiceAdvertiser *advertise(MCPeerID *peer, Acceptor *acceptor, uint16_t *port)
{
    MCNearbyServiceAdvertiser *advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:peer discoveryInfo:nil serviceType:serviceType()];
    advertiser.delegate = acceptor;
    [advertiser startAdvertisingPeer];
    *port = [advertiser revenantListeningPort];
    return advertiser;
}

static MCSession *plainSession(MCPeerID *peer, Recorder *recorder)
{
    MCSession *session = [[MCSession alloc] initWithPeer:peer securityIdentity:nil encryptionPreference:MCEncryptionNone];
    session.delegate = recorder;
    return session;
}

static void invite(MCSession *guest, MCPeerID *guestPeer, MCPeerID *hostPeer, uint16_t port)
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCSendInvitation(loopback(port), hostPeer, guest, text(@"accept"), 20, guestPeer, nil);
    });
}

static RevenantMCConnection *dial(uint16_t port)
{
    int descriptor = RevenantMCConnectAny(loopback(port), [NSDate dateWithTimeIntervalSinceNow:5]);
    return descriptor < 0 ? nil : [[RevenantMCConnection alloc] initWithSocket:descriptor];
}

static NSDictionary *hello(NSString *name, NSString *identifier, uint16_t port)
{
    return @{@"v": @1, @"peer": name, @"id": identifier, @"enc": @2, @"identity": @NO, @"port": @(port)};
}

static BOOL offMain(BOOL (^work)(void))
{
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block BOOL result = NO;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        result = work();
        dispatch_semaphore_signal(done);
    });
    while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0) {
        spin(0.01);
    }
    return result;
}

static BOOL introduceRaw(RevenantMCConnection *connection, NSDictionary *helloFields, NSData *inviteBody, BOOL mesh)
{
    return offMain(^BOOL {
        [connection setDeadline:[NSDate dateWithTimeIntervalSinceNow:5]];
        if (![connection writeFrameType:RevenantMCFrameHello payload:plist(helloFields)]) {
            return NO;
        }
        NSData *invitePayload = inviteBody ?: plist(@{@"context": [NSData data], @"mesh": @(mesh)});
        if (![connection writeFrameType:RevenantMCFrameInvite payload:invitePayload]) {
            return NO;
        }
        uint8_t type = 0;
        NSData *reply = nil;
        return [connection readFrameType:&type payload:&reply] && type == RevenantMCFrameAccept;
    });
}

static BOOL rawAttach(uint16_t port, NSString *name, NSString *identifier)
{
    RevenantMCConnection *connection = dial(port);
    return connection != nil && introduceRaw(connection, hello(name, identifier, 0), nil, NO);
}

static BOOL closedWithin(RevenantMCConnection *connection, NSTimeInterval seconds)
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:seconds];
    [connection setDeadline:limit];
    while (YES) {
        uint8_t type = 0;
        NSData *payload = nil;
        if (![connection readFrameType:&type payload:&payload]) {
            return [limit timeIntervalSinceNow] > 0;
        }
    }
}

static NSData *frameWithIdentifier(uint32_t identifier, NSData *body)
{
    NSMutableData *data = [NSMutableData dataWithLength:4];
    uint8_t *bytes = data.mutableBytes;
    bytes[0] = identifier >> 24;
    bytes[1] = identifier >> 16;
    bytes[2] = identifier >> 8;
    bytes[3] = identifier;
    [data appendData:body ?: [NSData data]];
    return data;
}

static NSData *rawBytes(const uint8_t *bytes, NSUInteger count)
{
    return [NSData dataWithBytes:bytes length:count];
}

static void mode_lifetime(void)
{
    for (int round = 0; round < 25; round++) {
        @autoreleasepool {
            MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"life-host"];
            MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"life-guest"];
            Recorder *hostRecorder = [[Recorder alloc] init];
            Recorder *guestRecorder = [[Recorder alloc] init];
            Acceptor *acceptor = [[Acceptor alloc] init];
            uint16_t port = 0;
            MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
            MCSession *host = plainSession(hostPeer, hostRecorder);
            acceptor.session = host;
            MCSession *guest = plainSession(guestPeer, guestRecorder);
            invite(guest, guestPeer, hostPeer, port);
            check(until(15, ^BOOL {
                return [hostRecorder isConnectedTo:@"life-guest"] && [guestRecorder isConnectedTo:@"life-host"];
            }), @"lifetime: the pair connects");
            __weak MCSession *released = host;
            acceptor.session = nil;
            host = nil;
            [advertiser stopAdvertisingPeer];
            advertiser = nil;
            for (int message = 0; message < 5; message++) {
                [guest sendData:text(@"after release") toPeers:@[hostPeer] withMode:MCSessionSendDataReliable error:NULL];
                spin(0.05);
            }
            spin(0.5);
            check(released == nil, @"lifetime: the released session is deallocated");
            [guest disconnect];
            spin(0.2);
        }
    }
    check(YES, @"lifetime: released sessions with a live connection never crash the process");
}

static void mode_descriptors(void)
{
    @autoreleasepool {
        MCPeerID *warmPeer = [[MCPeerID alloc] initWithDisplayName:@"warm-host"];
        Acceptor *warmAcceptor = [[Acceptor alloc] init];
        uint16_t warmPort = 0;
        MCNearbyServiceAdvertiser *warm = advertise(warmPeer, warmAcceptor, &warmPort);
        spin(1);
        [warm stopAdvertisingPeer];
        spin(1);
    }
    int descriptorsBefore = countDescriptors();
    int threadsBefore = countThreads();
    __weak MCNearbyServiceAdvertiser *advertisers[8];
    __weak MCSession *hosts[8];
    __weak MCSession *guests[8];
    for (int round = 0; round < 8; round++) {
        @autoreleasepool {
            MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"leak-host"];
            MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"leak-guest"];
            Recorder *hostRecorder = [[Recorder alloc] init];
            Recorder *guestRecorder = [[Recorder alloc] init];
            Acceptor *acceptor = [[Acceptor alloc] init];
            uint16_t port = 0;
            MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
            MCSession *host = plainSession(hostPeer, hostRecorder);
            acceptor.session = host;
            MCSession *guest = plainSession(guestPeer, guestRecorder);
            advertisers[round] = advertiser;
            hosts[round] = host;
            guests[round] = guest;
            invite(guest, guestPeer, hostPeer, port);
            until(15, ^BOOL {
                return [hostRecorder isConnectedTo:@"leak-guest"] && [guestRecorder isConnectedTo:@"leak-host"];
            });
            [guest disconnect];
            until(5, ^BOOL {
                return [hostRecorder isDisconnectedFrom:@"leak-guest"];
            });
            if (round % 2 == 0) {
                [advertiser stopAdvertisingPeer];
            }
        }
    }
    BOOL settled = until(10, ^BOOL {
        return countDescriptors() <= descriptorsBefore && countThreads() <= threadsBefore + 4;
    });
    for (int round = 0; round < 8; round++) {
        if (advertisers[round] || hosts[round] || guests[round]) {
            printf("alive round %d: advertiser %d host %d guest %d\n", round, advertisers[round] != nil, hosts[round] != nil, guests[round] != nil);
        }
    }
    check(settled, [NSString stringWithFormat:@"descriptors and threads return to the start (descriptors %d -> %d, threads %d -> %d)",
                    descriptorsBefore, countDescriptors(), threadsBefore, countThreads()]);
}

static void mode_connection(void)
{
    for (int tls = 0; tls < 2; tls++) {
        int pair[2];
        socketpair(AF_UNIX, SOCK_STREAM, 0, pair);
        RevenantMCConnection *server = [[RevenantMCConnection alloc] initWithSocket:pair[0]];
        RevenantMCConnection *client = [[RevenantMCConnection alloc] initWithSocket:pair[1]];
        if (tls) {
            __block BOOL serverOK = NO;
            dispatch_semaphore_t finished = dispatch_semaphore_create(0);
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                serverOK = [server secureAsServer:YES identity:NULL];
                dispatch_semaphore_signal(finished);
            });
            BOOL clientOK = [client secureAsServer:NO identity:NULL] && [client completeHandshake];
            dispatch_semaphore_wait(finished, DISPATCH_TIME_FOREVER);
            check(serverOK && clientOK, @"connection: the TLS handshake completes");
        }
        __block NSUInteger serverReceived = 0;
        __block NSUInteger clientReceived = 0;
        __block BOOL ordered = YES;
        [server startReadingWithFrames:^(uint8_t type, NSData *payload) {
            @synchronized (server) {
                NSString *expected = [NSString stringWithFormat:@"c%lu ", (unsigned long)serverReceived];
                if (![[[NSString alloc] initWithData:payload encoding:NSUTF8StringEncoding] hasPrefix:expected]) {
                    ordered = NO;
                }
                serverReceived++;
            }
        } closed:^{
        }];
        [client startReadingWithFrames:^(uint8_t type, NSData *payload) {
            @synchronized (client) {
                clientReceived++;
            }
        } closed:^{
        }];
        NSData *blob = [NSMutableData dataWithLength:1024];
        dispatch_group_t senders = dispatch_group_create();
        dispatch_group_async(senders, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            for (int index = 0; index < 400; index++) {
                NSMutableData *body = [NSMutableData dataWithData:text([NSString stringWithFormat:@"c%d ", index])];
                [body appendData:blob];
                [client queueFrameType:RevenantMCFrameReliableData payload:body];
            }
        });
        dispatch_group_async(senders, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            for (int index = 0; index < 400; index++) {
                NSMutableData *body = [NSMutableData dataWithData:text([NSString stringWithFormat:@"s%d ", index])];
                [body appendData:blob];
                [server queueFrameType:RevenantMCFrameReliableData payload:body];
            }
        });
        dispatch_group_wait(senders, DISPATCH_TIME_FOREVER);
        BOOL delivered = until(30, ^BOOL {
            @synchronized (server) {
                @synchronized (client) {
                    return serverReceived == 400 && clientReceived == 400;
                }
            }
        });
        check(delivered && ordered, [NSString stringWithFormat:@"%@ (server received %lu, client received %lu, in order %d)",
                                     tls ? @"connection: 400 frames each way over TLS with both directions in flight" : @"connection: 400 frames each way in plain text",
                                     (unsigned long)serverReceived, (unsigned long)clientReceived, ordered]);
        [client close];
        [server close];
        server = nil;
        client = nil;
    }

    int pair[2];
    socketpair(AF_UNIX, SOCK_STREAM, 0, pair);
    RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:pair[0]];
    [connection startReadingWithFrames:^(uint8_t type, NSData *payload) {
    } closed:^{
    }];
    [connection close];
    int descriptor = pair[0];
    check(fcntl(descriptor, F_GETFD) != -1, @"connection: close keeps the descriptor open while the connection object lives");
    int probe = open("/dev/null", O_RDONLY);
    check(probe != descriptor, @"connection: a closed connection's descriptor number is not reused");
    close(probe);
    connection = nil;
    BOOL released = until(3, ^BOOL {
        return fcntl(descriptor, F_GETFD) == -1;
    });
    check(released, @"connection: the descriptor is closed once the connection has no user left");
    close(pair[1]);
}

static void mode_frames(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"frame-host"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;

    NSArray *preAuth = @[
        @[@"hello is not a property list", rawBytes((const uint8_t *)"xyz", 3), @"hello"],
        @[@"hello is an array", plist(@[@1]), @"hello"],
        @[@"hello with a number for the name", plist(@{@"v": @1, @"peer": @5, @"id": @"i", @"enc": @2, @"port": @1}), @"hello"],
        @[@"hello without an identifier", plist(@{@"v": @1, @"peer": @"p", @"enc": @2, @"port": @1}), @"hello"],
        @[@"hello with a text encryption preference", plist(@{@"v": @1, @"peer": @"p", @"id": @"i", @"enc": @"x", @"port": @1}), @"hello"],
        @[@"hello with a text port", plist(@{@"v": @1, @"peer": @"p", @"id": @"i", @"enc": @2, @"port": @"x"}), @"hello"],
        @[@"invitation is not a property list", rawBytes((const uint8_t *)"abc", 3), @"invite"],
        @[@"invitation is an array", plist(@[]), @"invite"],
        @[@"invitation with a number for the context", plist(@{@"context": @5, @"mesh": @NO}), @"invite"],
    ];
    int index = 0;
    for (NSArray *item in preAuth) {
        RevenantMCConnection *connection = dial(port);
        NSDictionary *good = hello([NSString stringWithFormat:@"pre%d", index], [NSString stringWithFormat:@"pre-id-%d", index], 0);
        BOOL sent = NO;
        if ([item[2] isEqualToString:@"hello"]) {
            sent = [connection writeFrameType:RevenantMCFrameHello payload:item[1]];
        } else {
            sent = [connection writeFrameType:RevenantMCFrameHello payload:plist(good)]
                && [connection writeFrameType:RevenantMCFrameInvite payload:item[1]];
        }
        check(connection != nil && sent && closedWithin(connection, 3), [NSString stringWithFormat:@"frames: a malformed %@ closes that connection (%@)", item[2], item[0]]);
        index++;
    }

    NSArray *postAuth = @[
        @[@(RevenantMCFrameStreamOpen), rawBytes((const uint8_t *)"x", 1), @"stream open is not a property list"],
        @[@(RevenantMCFrameStreamOpen), plist(@[@1]), @"stream open is an array"],
        @[@(RevenantMCFrameStreamOpen), plist(@{@"id": @"one", @"name": @"s"}), @"stream open with a text identifier"],
        @[@(RevenantMCFrameStreamOpen), plist(@{@"name": @"s"}), @"stream open without an identifier"],
        @[@(RevenantMCFrameStreamOpen), plist(@{@"id": @1, @"name": @5}), @"stream open with a number for the name"],
        @[@(RevenantMCFrameStreamData), rawBytes((const uint8_t *)"abc", 3), @"stream data shorter than its identifier"],
        @[@(RevenantMCFrameStreamData), [NSData data], @"empty stream data"],
        @[@(RevenantMCFrameStreamClose), rawBytes((const uint8_t *)"ab", 2), @"stream close shorter than its identifier"],
        @[@(RevenantMCFrameResourceBegin), plist(@[]), @"resource begin is an array"],
        @[@(RevenantMCFrameResourceBegin), plist(@{@"id": @1, @"name": @7, @"size": @1}), @"resource begin with a number for the name"],
        @[@(RevenantMCFrameResourceBegin), plist(@{@"id": @1, @"name": @"a", @"size": @"big"}), @"resource begin with a text size"],
        @[@(RevenantMCFrameResourceBegin), plist(@{@"id": @1, @"name": @"a", @"size": @-5}), @"resource begin with a negative size"],
        @[@(RevenantMCFrameResourceData), rawBytes((const uint8_t *)"q", 1), @"resource data shorter than its identifier"],
        @[@(RevenantMCFrameResourceEnd), rawBytes((const uint8_t *)"zz", 2), @"resource end is not a property list"],
        @[@(RevenantMCFrameResourceEnd), plist(@{}), @"resource end without an identifier"],
        @[@(RevenantMCFrameResourceAck), plist(@{@"id": @"x"}), @"resource ack with a text identifier"],
        @[@(RevenantMCFrameIntroduce), plist(@{@"members": @"nobody"}), @"introduction whose members are text"],
        @[@(RevenantMCFrameIntroduce), plist(@{@"members": @[@"x"]}), @"introduction whose member is text"],
        @[@(RevenantMCFrameIntroduce), plist(@{@"members": @[@{@"id": @"i", @"name": @"n", @"host": @"127.0.0.1", @"port": @"x", @"secret": @"s"}]}), @"introduction with a text port"],
        @[@(RevenantMCFrameIntroduce), rawBytes((const uint8_t *)"garbage", 7), @"introduction that is not a property list"],
        @[@(RevenantMCFrameAccept), plist(@{@"secure": @NO, @"enc": @2, @"port": @1}), @"an accept that answers nothing"],
        @[@(RevenantMCFrameDecline), [NSData data], @"a decline that answers nothing"],
        @[@(RevenantMCFrameHello), plist(hello(@"again", @"again-id", 1)), @"a second hello"],
        @[@(99), [NSData data], @"an unknown frame type"],
    ];
    for (NSArray *item in postAuth) {
        RevenantMCConnection *connection = dial(port);
        check(connection != nil && introduceRaw(connection, hello([NSString stringWithFormat:@"post%d", index], [NSString stringWithFormat:@"post-id-%d", index], 0), nil, NO), @"frames: the peer attaches before it sends its frame");
        check([connection writeFrameType:(uint8_t)[item[0] unsignedIntValue] payload:item[1]] && closedWithin(connection, 3),
              [NSString stringWithFormat:@"frames: a malformed frame closes that connection (%@)", item[2]]);
        index++;
    }

    RevenantMCConnection *valid = dial(port);
    check(valid != nil && introduceRaw(valid, hello(@"valid", @"valid-id", 0), nil, NO), @"frames: a valid peer attaches");
    check([valid writeFrameType:RevenantMCFrameStreamClose payload:frameWithIdentifier(1, nil)] && !closedWithin(valid, 1),
          @"frames: a stream close for an unknown stream is not an error");
    check([valid writeFrameType:RevenantMCFrameResourceAck payload:plist(@{@"id": @1})] && !closedWithin(valid, 1),
          @"frames: a resource ack for an unknown transfer is not an error");

    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"frame-guest"];
    Recorder *guestRecorder = [[Recorder alloc] init];
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    invite(guest, guestPeer, hostPeer, port);
    check(until(15, ^BOOL {
        return [hostRecorder isConnectedTo:@"frame-guest"] && [guestRecorder isConnectedTo:@"frame-host"];
    }), @"frames: the session still accepts and connects a good peer after the malformed input");
    [guest sendData:text(@"still here") toPeers:@[hostPeer] withMode:MCSessionSendDataReliable error:NULL];
    check(until(5, ^BOOL {
        return [hostRecorder hasMessage:@"still here"];
    }), @"frames: data from the good peer still arrives");
    [advertiser stopAdvertisingPeer];
}

static void mode_mesh(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"mesh-host"];
    MCPeerID *peerPeer = [[MCPeerID alloc] initWithDisplayName:@"mesh-peer"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Recorder *peerRecorder = [[Recorder alloc] init];
    Acceptor *hostAcceptor = [[Acceptor alloc] init];
    Acceptor *peerAcceptor = [[Acceptor alloc] init];
    uint16_t hostPort = 0;
    uint16_t peerPort = 0;
    MCNearbyServiceAdvertiser *hostAdvertiser = advertise(hostPeer, hostAcceptor, &hostPort);
    MCNearbyServiceAdvertiser *peerAdvertiser = advertise(peerPeer, peerAcceptor, &peerPort);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    MCSession *peer = plainSession(peerPeer, peerRecorder);
    hostAcceptor.session = host;
    peerAcceptor.session = peer;
    uint16_t hostMesh = [host revenantMeshPort];
    uint16_t peerMesh = [peer revenantMeshPort];

    RevenantMCConnection *introducerToHost = dial(hostPort);
    check(introducerToHost != nil && introduceRaw(introducerToHost, hello(@"intro-a", @"intro-a-id", 0), nil, NO), @"mesh: an introducer attaches to the host");
    RevenantMCConnection *introducerToPeer = dial(peerPort);
    check(introducerToPeer != nil && introduceRaw(introducerToPeer, hello(@"intro-b", @"intro-b-id", 0), nil, NO), @"mesh: an introducer attaches to the peer");

    NSDictionary *aboutPeer = @{@"id": peerPeer.revenantIdentifier, @"name": @"mesh-peer", @"host": @"127.0.0.1", @"port": @(peerMesh), @"secret": kSecret};
    NSDictionary *aboutHost = @{@"id": hostPeer.revenantIdentifier, @"name": @"mesh-host", @"host": @"127.0.0.1", @"port": @(hostMesh), @"secret": kSecret};
    check([introducerToHost writeFrameType:RevenantMCFrameIntroduce payload:plist(@{@"members": @[aboutPeer]})]
          && [introducerToPeer writeFrameType:RevenantMCFrameIntroduce payload:plist(@{@"members": @[aboutHost]})],
          @"mesh: the introducer sends both sides the same secret");
    check(until(20, ^BOOL {
        return [hostRecorder isConnectedTo:@"mesh-peer"] && [peerRecorder isConnectedTo:@"mesh-host"];
    }), @"mesh: the introduced pair connects with the secret");

    RevenantMCConnection *withoutSecret = dial(peerMesh);
    check(withoutSecret == nil || !introduceRaw(withoutSecret, hello(@"stranger", @"stranger-id", 0), plist(@{@"context": [NSData data], @"mesh": @YES}), YES),
          @"mesh: a mesh invitation with no introduction is refused");
    NSString *thirdSecret = @"fedcba9876543210fedcba9876543210";
    NSDictionary *third = @{@"id": @"mesh-third-id", @"name": @"mesh-third", @"host": @"127.0.0.1", @"port": @1, @"secret": thirdSecret};
    check([introducerToPeer writeFrameType:RevenantMCFrameIntroduce payload:plist(@{@"members": @[third]})],
          @"mesh: the introducer names a third peer to the peer");
    spin(0.3);
    RevenantMCConnection *wrongSecret = dial(peerMesh);
    check(wrongSecret == nil || !introduceRaw(wrongSecret, hello(@"mesh-third", @"mesh-third-id", 0), plist(@{@"context": [NSData data], @"mesh": @YES, @"secret": @"guessed"}), YES),
          @"mesh: a mesh invitation with a wrong secret is refused");
    RevenantMCConnection *rightSecret = dial(peerMesh);
    check(rightSecret != nil && introduceRaw(rightSecret, hello(@"mesh-third", @"mesh-third-id", 0), plist(@{@"context": [NSData data], @"mesh": @YES, @"secret": thirdSecret}), YES),
          @"mesh: the introduced peer's invitation with its secret is accepted");
    check(until(10, ^BOOL {
        return [peerRecorder isConnectedTo:@"mesh-third"];
    }), @"mesh: the accepted peer is connected to the session that introduced it");
    RevenantMCConnection *thirdReplay = dial(peerMesh);
    check(thirdReplay == nil || !introduceRaw(thirdReplay, hello(@"mesh-third", @"mesh-third-id", 0), plist(@{@"context": [NSData data], @"mesh": @YES, @"secret": thirdSecret}), YES),
          @"mesh: the same secret is refused a second time");
    RevenantMCConnection *replay = dial(peerMesh);
    check(replay == nil || !introduceRaw(replay, hello(@"mesh-host", hostPeer.revenantIdentifier, hostMesh), plist(@{@"context": [NSData data], @"mesh": @YES, @"secret": kSecret}), YES),
          @"mesh: a secret that has been used once is refused the second time");
    check(![peerRecorder isConnectedTo:@"stranger"] && ![hostRecorder isConnectedTo:@"stranger"],
          @"mesh: no stranger is connected");
    [hostAdvertiser stopAdvertisingPeer];
    [peerAdvertiser stopAdvertisingPeer];
}

static void mode_admission(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"admit-host"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;

    NSMutableArray *idle = [NSMutableArray array];
    NSDate *connecting = [NSDate dateWithTimeIntervalSinceNow:30];
    while (idle.count < 64 && [connecting timeIntervalSinceNow] > 0) {
        int descriptor = RevenantMCConnectAny(loopback(port), [NSDate dateWithTimeIntervalSinceNow:5]);
        if (descriptor >= 0) {
            [idle addObject:@(descriptor)];
        } else {
            spin(0.01);
        }
    }
    check(idle.count == 64, @"admission: 64 strangers connect and send nothing");
    spin(1.5);
    NSUInteger closedAtOnce = 0;
    for (NSNumber *number in idle) {
        struct pollfd entry = {.fd = number.intValue, .events = POLLIN, .revents = 0};
        uint8_t byte;
        if (poll(&entry, 1, 0) == 1 && recv(number.intValue, &byte, 1, MSG_DONTWAIT) == 0) {
            closedAtOnce++;
        }
    }
    check(closedAtOnce >= 32, [NSString stringWithFormat:@"admission: strangers beyond the pending limit are closed at once (%lu of 64)", (unsigned long)closedAtOnce]);
    spin(11);
    NSUInteger closedAfterDeadline = 0;
    for (NSNumber *number in idle) {
        struct pollfd entry = {.fd = number.intValue, .events = POLLIN, .revents = 0};
        uint8_t byte;
        if (poll(&entry, 1, 0) == 1 && recv(number.intValue, &byte, 1, MSG_DONTWAIT) == 0) {
            closedAfterDeadline++;
        }
        close(number.intValue);
    }
    check(closedAfterDeadline == 64, [NSString stringWithFormat:@"admission: every silent stranger is closed by its deadline (%lu of 64)", (unsigned long)closedAfterDeadline]);
    [advertiser stopAdvertisingPeer];
}

static void mode_resources(int part)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"res-host"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];

    if (part == 0) {
    RevenantMCConnection *traversal = dial(port);
    check(traversal != nil && introduceRaw(traversal, hello(@"evil", @"evil-id", 0), nil, NO), @"resources: a peer attaches to send a resource");
    NSString *escapeName = [NSString stringWithFormat:@"../../revenant-escape-%@.txt", [[NSUUID UUID] UUIDString]];
    check([traversal writeFrameType:RevenantMCFrameResourceBegin payload:plist(@{@"id": @1, @"name": escapeName, @"size": @4})]
          && [traversal writeFrameType:RevenantMCFrameResourceData payload:frameWithIdentifier(1, text(@"abcd"))]
          && [traversal writeFrameType:RevenantMCFrameResourceEnd payload:plist(@{@"id": @1})],
          @"resources: the peer sends a resource named with parent directories");
    check(until(5, ^BOOL {
        @synchronized (hostRecorder) {
            return hostRecorder.resources.count == 1;
        }
    }), @"resources: the traversal name is delivered to the delegate");
    NSDictionary *record = hostRecorder.resources.firstObject;
    check([record[@"name"] isEqualToString:escapeName], @"resources: the delegate gets the name as the peer sent it");
    NSURL *url = [record[@"url"] isKindOfClass:[NSURL class]] ? record[@"url"] : nil;
    NSString *standard = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByStandardizingPath].path;
    NSString *where = [url.URLByStandardizingPath.path stringByStandardizingPath];
    check(url != nil && [where hasPrefix:standard], [NSString stringWithFormat:@"resources: the file is written inside the temporary directory (%@)", where]);
    check([[[NSString alloc] initWithData:[NSData dataWithContentsOfURL:url] encoding:NSUTF8StringEncoding] isEqualToString:@"abcd"],
          @"resources: the contents of the traversal-named file arrive intact");
    check(![[NSFileManager defaultManager] fileExistsAtPath:[standard stringByAppendingPathComponent:[escapeName stringByReplacingOccurrencesOfString:@"../../" withString:@"../"]]],
          @"resources: nothing is written outside the transfer directory");

    [[NSFileManager defaultManager] removeItemAtURL:url.URLByDeletingLastPathComponent error:NULL];
    }
    if (part == 1) {
    RevenantMCConnection *interrupted = dial(port);
    check(interrupted != nil && introduceRaw(interrupted, hello(@"cut", @"cut-id", 0), nil, NO), @"resources: a peer attaches to send a resource it will not finish");
    NSString *cutMarker = [NSString stringWithFormat:@"cut-%@", [[NSUUID UUID] UUIDString]];
    check([interrupted writeFrameType:RevenantMCFrameResourceBegin payload:plist(@{@"id": @2, @"name": @"interrupted.txt", @"size": @4096})]
          && [interrupted writeFrameType:RevenantMCFrameResourceData payload:frameWithIdentifier(2, text(cutMarker))],
          @"resources: a partial resource is sent");
    spin(0.3);
    [interrupted close];
    check(until(5, ^BOOL {
        @synchronized (hostRecorder) {
            for (NSDictionary *item in hostRecorder.resources) {
                if ([item[@"name"] isEqualToString:@"interrupted.txt"]) {
                    return YES;
                }
            }
            return NO;
        }
    }), @"resources: the receiver is told that the interrupted resource failed");
    @synchronized (hostRecorder) {
        for (NSDictionary *item in hostRecorder.resources) {
            if ([item[@"name"] isEqualToString:@"interrupted.txt"]) {
                check([item[@"error"] isKindOfClass:[NSError class]] && [item[@"url"] isKindOfClass:[NSNull class]],
                      @"resources: the interrupted resource is reported with an error and no file");
            }
        }
    }
    NSDirectoryEnumerator *walk = [[NSFileManager defaultManager] enumeratorAtPath:NSTemporaryDirectory()];
    BOOL leftover = NO;
    for (NSString *entry in walk) {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:entry];
        NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:NULL];
        if (data && [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] containsString:cutMarker]) {
            leftover = YES;
        }
    }
    check(!leftover, @"resources: the partial file of the interrupted resource is deleted");

    }
    if (part == 2) {
    RevenantMCListener *receiverListener = nil;
    __block RevenantMCConnection *held = nil;
    receiverListener = [[RevenantMCListener alloc] initWithHandler:^(int descriptor, void (^finished)(void)) {
        RevenantMCConnection *connection = [[RevenantMCConnection alloc] initWithSocket:descriptor];
        uint8_t type = 0;
        NSData *payload = nil;
        if ([connection readFrameType:&type payload:&payload] && [connection readFrameType:&type payload:&payload]) {
            [connection writeFrameType:RevenantMCFrameAccept payload:plist(@{@"secure": @NO, @"enc": @2, @"port": @0})];
            held = connection;
        }
        finished();
    }];
    [receiverListener start];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"res-guest"];
    MCPeerID *stalledPeer = [[MCPeerID alloc] initWithDisplayName:@"res-stalled"];
    Recorder *guestRecorder = [[Recorder alloc] init];
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        RevenantMCSendInvitation(loopback(receiverListener.port), stalledPeer, guest, text(@"accept"), 20, guestPeer, nil);
    });
    check(until(15, ^BOOL {
        return [guestRecorder isConnectedTo:@"res-stalled"];
    }), @"resources: the sender connects to a receiver that stops reading");
    NSURL *big = [NSURL fileURLWithPath:[directory stringByAppendingPathComponent:@"big.bin"]];
    [[NSMutableData dataWithLength:64 * 1024 * 1024] writeToURL:big atomically:NO];
    NSObject *gate = [[NSObject alloc] init];
    __block BOOL completed = NO;
    __block NSError *completionError = nil;
    NSProgress *progress = [guest sendResourceAtURL:big withName:@"big.bin" toPeer:stalledPeer withCompletionHandler:^(NSError *error) {
        @synchronized (gate) {
            completionError = error;
            completed = YES;
        }
    }];
    spin(2);
    check(progress != nil && progress.completedUnitCount < 16 * 1024 * 1024,
          [NSString stringWithFormat:@"resources: progress counts what is sent, not what is read (%lld bytes counted after 2 s)", (long long)progress.completedUnitCount]);
    [progress cancel];
    BOOL finished = until(3, ^BOOL {
        @synchronized (gate) {
            return completed;
        }
    });
    NSInteger completedCode = 0;
    @synchronized (gate) {
        completedCode = completionError.code;
    }
    check(finished && completedCode == MCErrorCancelled, @"resources: cancelling the progress cancels the transfer with MCErrorCancelled");
    [[NSFileManager defaultManager] removeItemAtPath:directory error:NULL];
    [receiverListener stop];
    }
    [advertiser stopAdvertisingPeer];
}

static void mode_streams(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"str-host"];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"str-guest"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Recorder *guestRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    invite(guest, guestPeer, hostPeer, port);
    check(until(15, ^BOOL {
        return [hostRecorder isConnectedTo:@"str-guest"] && [guestRecorder isConnectedTo:@"str-host"];
    }), @"streams: the pair connects");

    NSOutputStream *output = [guest startStreamWithName:@"bulk" toPeer:hostPeer error:NULL];
    [output open];
    NSMutableData *chunk = [NSMutableData dataWithLength:16 * 1024];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (int written = 0; written < 128; written++) {
            NSUInteger offset = 0;
            NSInteger count = 0;
            while (offset < chunk.length) {
                count = [output write:(const uint8_t *)chunk.bytes + offset maxLength:chunk.length - offset];
                if (count > 0) {
                    offset += (NSUInteger)count;
                } else {
                    usleep(1000);
                }
            }
        }
    });
    spin(1);
    NSError *pingError = nil;
    BOOL pingSent = [guest sendData:text(@"ping") toPeers:@[hostPeer] withMode:MCSessionSendDataReliable error:&pingError];
    BOOL pingArrived = until(5, ^BOOL {
        return [hostRecorder hasMessage:@"ping"];
    });
    check(pingArrived, [NSString stringWithFormat:@"streams: a message gets through while a stream the receiver does not read is full (sent %d, error %@, received %lu)", pingSent, pingError.localizedDescription, (unsigned long)[hostRecorder messageCount]]);
    check(hostRecorder.streams.count == 1, @"streams: the receiver is handed the stream");
    NSInputStream *bulk = hostRecorder.streams.firstObject;
    [bulk open];
    __block unsigned long long drained = 0;
    NSMutableData *scratch = [NSMutableData dataWithLength:8192];
    BOOL everything = until(60, ^BOOL {
        NSInteger count;
        while ([bulk hasBytesAvailable] && (count = [bulk read:scratch.mutableBytes maxLength:scratch.length]) > 0) {
            drained += (unsigned long long)count;
        }
        return drained >= 128ull * 16 * 1024;
    });
    check(everything, [NSString stringWithFormat:@"streams: the receiver reads all 2 MiB of the stream once it reads (%llu bytes)", drained]);

    RevenantMCConnection *window = dial(port);
    check(window != nil && introduceRaw(window, hello(@"greedy", @"greedy-id", 0), nil, NO), @"streams: a peer attaches to overrun a stream");
    check([window writeFrameType:RevenantMCFrameStreamOpen payload:plist(@{@"id": @9, @"name": @"flood"})], @"streams: the peer opens a stream");
    NSData *block = frameWithIdentifier(9, [NSMutableData dataWithLength:16 * 1024]);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        for (int index = 0; index < 400; index++) {
            if (![window writeFrameType:RevenantMCFrameStreamData payload:block]) {
                break;
            }
        }
    });
    check(closedWithin(window, 5), @"streams: a sender that ignores the window is disconnected");
    [advertiser stopAdvertisingPeer];
}

static void mode_disconnect(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"dis-host"];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"dis-guest"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Recorder *guestRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    invite(guest, guestPeer, hostPeer, port);
    check(until(15, ^BOOL {
        return [hostRecorder isConnectedTo:@"dis-guest"] && [guestRecorder isConnectedTo:@"dis-host"];
    }), @"disconnect: the pair connects");
    NSData *body = [NSMutableData dataWithLength:64 * 1024];
    for (int index = 0; index < 200; index++) {
        [guest sendData:body toPeers:@[hostPeer] withMode:MCSessionSendDataReliable error:NULL];
    }
    [guest disconnect];
    check(until(30, ^BOOL {
        return [hostRecorder messageCount] == 200;
    }), [NSString stringWithFormat:@"disconnect: all 200 reliable messages sent before disconnect arrive (%lu arrived)", (unsigned long)[hostRecorder messageCount]]);
    check(until(10, ^BOOL {
        return [hostRecorder isDisconnectedFrom:@"dis-guest"];
    }), @"disconnect: the receiver sees the peer leave after the data");
    [advertiser stopAdvertisingPeer];
}

static void mode_large(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"large-host"];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"large-guest"];
    Recorder *hostRecorder = [[Recorder alloc] init];
    Recorder *guestRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, hostRecorder);
    acceptor.session = host;
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    invite(guest, guestPeer, hostPeer, port);
    check(until(15, ^BOOL {
        return [hostRecorder isConnectedTo:@"large-guest"] && [guestRecorder isConnectedTo:@"large-host"];
    }), @"large: the pair connects");
    NSMutableData *body = [NSMutableData dataWithLength:1024 * 1024 + 7];
    arc4random_buf(body.mutableBytes, body.length);
    NSArray *directions = @[@[guest, hostPeer, hostRecorder], @[host, guestPeer, guestRecorder]];
    for (NSArray *direction in directions) {
        MCSession *from = direction[0];
        Recorder *receiver = direction[2];
        [from sendData:body toPeers:@[direction[1]] withMode:MCSessionSendDataReliable error:NULL];
        check(until(15, ^BOOL {
            return [receiver messageCount] == 1;
        }), @"large: a message of more than 1 MiB arrives");
        @synchronized (receiver) {
            check([receiver.messages[0] isEqual:body], @"large: the message arrives unchanged");
        }
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
        [body writeToFile:path atomically:YES];
        __block BOOL completed = NO;
        __block NSError *completion = nil;
        [from sendResourceAtURL:[NSURL fileURLWithPath:path] withName:@"large" toPeer:direction[1] withCompletionHandler:^(NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion = error;
                completed = YES;
            });
        }];
        BOOL arrived = until(15, ^BOOL {
            return completed;
        });
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        check(arrived && completion == nil, @"large: a resource of more than 1 MiB is acknowledged");
        @synchronized (receiver) {
            NSURL *url = [receiver.resources.lastObject objectForKey:@"url"];
            check([url isKindOfClass:[NSURL class]] && [[NSData dataWithContentsOfURL:url] isEqual:body], @"large: the resource arrives unchanged");
            [[NSFileManager defaultManager] removeItemAtURL:[url URLByDeletingLastPathComponent] error:NULL];
        }
    }
    [advertiser stopAdvertisingPeer];
}

static void mode_resource_refused(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"refuse-host"];
    Recorder *recorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, recorder);
    acceptor.session = host;
    RevenantMCConnection *raw = dial(port);
    check(offMain(^BOOL {
        return introduceRaw(raw, hello(@"refuser", @"refuser-id", 0), plist(@{@"context": [NSData data], @"mesh": @0}), NO);
    }) && until(10, ^BOOL {
        return [recorder isConnectedTo:@"refuser"];
    }), @"resource-refused: the raw peer connects");
    [raw setDeadline:[NSDate dateWithTimeIntervalSinceNow:10]];
    [raw writeFrameType:RevenantMCFrameResourceBegin payload:plist(@{@"id": @9, @"name": @"short", @"size": @10})];
    [raw writeFrameType:RevenantMCFrameResourceEnd payload:plist(@{@"id": @9})];
    __block NSDictionary *answer = nil;
    offMain(^BOOL {
        uint8_t type = 0;
        NSData *payload = nil;
        while ([raw readFrameType:&type payload:&payload]) {
            if (type == RevenantMCFrameResourceAck) {
                answer = RevenantMCDecodePropertyList(payload);
                return YES;
            }
        }
        return NO;
    });
    check([answer[@"id"] integerValue] == 9 && [answer[@"failed"] boolValue], @"resource-refused: the sender of a resource that did not arrive whole is told");
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    [text(@"refused") writeToFile:path atomically:YES];
    __block BOOL completed = NO;
    __block NSError *completion = nil;
    [host sendResourceAtURL:[NSURL fileURLWithPath:path] withName:@"refused" toPeer:host.connectedPeers.firstObject withCompletionHandler:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion = error;
            completed = YES;
        });
    }];
    [raw setDeadline:[NSDate dateWithTimeIntervalSinceNow:10]];
    offMain(^BOOL {
        uint8_t type = 0;
        NSData *payload = nil;
        while ([raw readFrameType:&type payload:&payload]) {
            if (type == RevenantMCFrameResourceEnd) {
                NSNumber *identifier = [RevenantMCDecodePropertyList(payload) objectForKey:@"id"];
                return [raw writeFrameType:RevenantMCFrameResourceAck payload:plist(@{@"id": identifier, @"failed": @YES})];
            }
        }
        return NO;
    });
    until(10, ^BOOL {
        return completed;
    });
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    check(completed && completion != nil, @"resource-refused: a transfer the receiver could not store completes with an error");
    [raw close];
    [advertiser stopAdvertisingPeer];
}

static void mode_vanished(void)
{
    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"van-host"];
    MCPeerID *guestPeer = [[MCPeerID alloc] initWithDisplayName:@"van-guest"];
    Recorder *recorder = [[Recorder alloc] init];
    Recorder *guestRecorder = [[Recorder alloc] init];
    Acceptor *acceptor = [[Acceptor alloc] init];
    uint16_t port = 0;
    MCNearbyServiceAdvertiser *advertiser = advertise(hostPeer, acceptor, &port);
    MCSession *host = plainSession(hostPeer, recorder);
    acceptor.session = host;
    MCSession *guest = plainSession(guestPeer, guestRecorder);
    invite(guest, guestPeer, hostPeer, port);
    RevenantMCConnection *raw = dial(port);
    check(offMain(^BOOL {
        return introduceRaw(raw, hello(@"vanisher", @"vanisher-id", 0), plist(@{@"context": [NSData data], @"mesh": @0}), NO);
    }) && until(10, ^BOOL {
        return [recorder isConnectedTo:@"vanisher"] && [recorder isConnectedTo:@"van-guest"];
    }), @"vanished: a quiet pair and a peer that goes silent connect");
    check(until(40, ^BOOL {
        return [recorder isDisconnectedFrom:@"vanisher"];
    }), @"vanished: a peer that stops answering is reported as not connected");
    spin(5);
    check(![recorder isDisconnectedFrom:@"van-guest"] && ![guestRecorder isDisconnectedFrom:@"van-host"] && guest.connectedPeers.count == 1,
          @"vanished: a quiet peer that is still there stays connected");
    [raw close];
    [advertiser stopAdvertisingPeer];
}

@interface FixedService : NSNetService
@property (nonatomic, strong) NSData *record;
@property (nonatomic) BOOL stopped;
@end

@implementation FixedService
- (NSData *)TXTRecordData
{
    return self.record;
}
- (void)resolveWithTimeout:(NSTimeInterval)timeout
{
}
- (void)stop
{
    self.stopped = YES;
}
@end

@interface PeerLog : NSObject <MCNearbyServiceBrowserDelegate>
@property (nonatomic, strong) NSMutableArray *events;
@end

@implementation PeerLog
- (void)browser:(MCNearbyServiceBrowser *)browser foundPeer:(MCPeerID *)peerID withDiscoveryInfo:(NSDictionary *)info
{
    [self.events addObject:[@"found " stringByAppendingString:peerID.displayName]];
}
- (void)browser:(MCNearbyServiceBrowser *)browser lostPeer:(MCPeerID *)peerID
{
    [self.events addObject:[@"lost " stringByAppendingString:peerID.displayName]];
}
@end

static FixedService *fixedService(NSString *name)
{
    FixedService *service = [[FixedService alloc] initWithDomain:@"local." type:@"_rvnt-none._tcp." name:name];
    service.record = [NSNetService dataFromTXTRecordDictionary:@{
        REVENANT_MC_TXT_KEY_VERSION: text([@(REVENANT_MC_PROTOCOL_VERSION) stringValue]),
        REVENANT_MC_TXT_KEY_IDENTIFIER: text([name stringByAppendingString:@"-id"]),
        REVENANT_MC_TXT_KEY_DISPLAY_NAME: text(name),
    }];
    return service;
}

static void mode_found_once(void)
{
    MCNearbyServiceBrowser *browser = [[MCNearbyServiceBrowser alloc] initWithPeer:[[MCPeerID alloc] initWithDisplayName:@"looker"] serviceType:serviceType()];
    id<NSNetServiceBrowserDelegate, NSNetServiceDelegate> events = (id)browser;
    NSNetServiceBrowser *search = [[NSNetServiceBrowser alloc] init];
    PeerLog *log = [[PeerLog alloc] init];
    log.events = [NSMutableArray array];
    browser.delegate = log;

    FixedService *service = fixedService(@"one");
    [events netServiceBrowser:search didFindService:service moreComing:NO];
    [events netServiceDidResolveAddress:service];
    [events netServiceDidResolveAddress:service];
    spin(0.1);
    check([log.events isEqualToArray:@[@"found one"]], @"found-once: a peer whose service resolves a second address is found once");

    FixedService *again = fixedService(@"one");
    [events netServiceBrowser:search didFindService:again moreComing:NO];
    [events netServiceDidResolveAddress:again];
    spin(0.1);
    check([log.events isEqualToArray:@[@"found one"]], @"found-once: a peer seen through a second interface is found once");

    [events netServiceBrowser:search didRemoveService:fixedService(@"one") moreComing:NO];
    spin(0.1);
    check([log.events isEqualToArray:(@[@"found one", @"lost one"])], @"found-once: a peer that leaves is lost once");

    FixedService *back = fixedService(@"one");
    [events netServiceBrowser:search didFindService:back moreComing:NO];
    [events netServiceDidResolveAddress:back];
    spin(0.1);
    check([log.events isEqualToArray:(@[@"found one", @"lost one", @"found one"])], @"found-once: a peer that comes back is found again");

    [log.events removeAllObjects];
    FixedService *gone = fixedService(@"gone");
    [events netServiceBrowser:search didFindService:gone moreComing:NO];
    [events netServiceBrowser:search didRemoveService:fixedService(@"gone") moreComing:NO];
    if (gone.delegate == events) {
        [events netServiceDidResolveAddress:gone];
    }
    spin(0.1);
    check(gone.stopped && log.events.count == 0, @"found-once: a service that leaves while it resolves is not reported");
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        setlinebuf(stdout);
        NSString *mode = argc > 1 ? [NSString stringWithUTF8String:argv[1]] : @"";
        if ([mode isEqualToString:@"lifetime"]) {
            mode_lifetime();
        } else if ([mode isEqualToString:@"descriptors"]) {
            mode_descriptors();
        } else if ([mode isEqualToString:@"connection"]) {
            mode_connection();
        } else if ([mode isEqualToString:@"frames"]) {
            mode_frames();
        } else if ([mode isEqualToString:@"mesh"]) {
            mode_mesh();
        } else if ([mode isEqualToString:@"admission"]) {
            mode_admission();
        } else if ([mode isEqualToString:@"resource-names"]) {
            mode_resources(0);
        } else if ([mode isEqualToString:@"resource-interrupted"]) {
            mode_resources(1);
        } else if ([mode isEqualToString:@"resource-progress"]) {
            mode_resources(2);
        } else if ([mode isEqualToString:@"streams"]) {
            mode_streams();
        } else if ([mode isEqualToString:@"disconnect"]) {
            mode_disconnect();
        } else if ([mode isEqualToString:@"large"]) {
            mode_large();
        } else if ([mode isEqualToString:@"resource-refused"]) {
            mode_resource_refused();
        } else if ([mode isEqualToString:@"vanished"]) {
            mode_vanished();
        } else if ([mode isEqualToString:@"found-once"]) {
            mode_found_once();
        } else {
            fail([NSString stringWithFormat:@"unknown mode %@", mode]);
        }
    }
    printf("PASS %s\n", argc > 1 ? argv[1] : "");
    return 0;
}
