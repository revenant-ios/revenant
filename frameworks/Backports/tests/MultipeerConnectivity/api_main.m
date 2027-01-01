#if defined(REVENANT_HOST_BUILD)
#import "../../src/MultipeerConnectivity/RevenantMCNames.h"
#endif

#import <Foundation/Foundation.h>
#import <MultipeerConnectivity/MCPeerID.h>
#import <MultipeerConnectivity/MCSession.h>
#import <MultipeerConnectivity/MCError.h>
#import <MultipeerConnectivity/MCNearbyServiceAdvertiser.h>
#import <MultipeerConnectivity/MCNearbyServiceBrowser.h>

static void report_raise(NSString *label, void (^body)(void))
{
    @try {
        body();
        printf("%s: no exception\n", label.UTF8String);
    } @catch (NSException *exception) {
        printf("%s: raised %s\n", label.UTF8String, exception.name.UTF8String);
    }
}

static void check_service_type(NSString *type)
{
    NSString *label = [NSString stringWithFormat:@"service type [%@]", type ?: @"nil"];
    report_raise(label, ^{
        MCPeerID *peer = [[MCPeerID alloc] initWithDisplayName:@"api-peer"];
        MCNearbyServiceAdvertiser *advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:peer discoveryInfo:nil serviceType:type];
        MCNearbyServiceBrowser *browser = [[MCNearbyServiceBrowser alloc] initWithPeer:peer serviceType:type];
        printf("%s advertiser type %s browser type %s\n", label.UTF8String, advertiser.serviceType.UTF8String, browser.serviceType.UTF8String);
    });
}

static void check_info(NSString *label, NSDictionary *info)
{
    report_raise(label, ^{
        MCPeerID *peer = [[MCPeerID alloc] initWithDisplayName:@"api-peer"];
        MCNearbyServiceAdvertiser *advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:peer discoveryInfo:info serviceType:@"rvnt-api"];
        [advertiser startAdvertisingPeer];
        [advertiser stopAdvertisingPeer];
    });
}

static NSString *repeated(NSString *character, NSUInteger count)
{
    return [@"" stringByPaddingToLength:count withString:character startingAtIndex:0];
}

static void check_session_errors(void)
{
    MCPeerID *me = [[MCPeerID alloc] initWithDisplayName:@"api-me"];
    MCPeerID *other = [[MCPeerID alloc] initWithDisplayName:@"api-other"];
    MCSession *session = [[MCSession alloc] initWithPeer:me securityIdentity:nil encryptionPreference:MCEncryptionOptional];
    NSData *bytes = [NSData dataWithBytes:"x" length:1];
    NSError *error = nil;
    BOOL sent = [session sendData:bytes toPeers:@[other] withMode:MCSessionSendDataReliable error:&error];
    printf("sendData unconnected: sent %d domain %s code %ld description %s\n", sent, error.domain.UTF8String, (long)error.code, error.localizedDescription.UTF8String);
    error = nil;
    sent = [session sendData:bytes toPeers:@[] withMode:MCSessionSendDataUnreliable error:&error];
    printf("sendData no peers: sent %d domain %s code %ld description %s\n", sent, error.domain.UTF8String, (long)error.code, error.localizedDescription.UTF8String);
    error = nil;
    sent = [session sendData:[NSData data] toPeers:@[] withMode:MCSessionSendDataReliable error:&error];
    printf("empty data no peers: sent %d code %ld\n", sent, (long)error.code);
    error = nil;
    NSOutputStream *stream = [session startStreamWithName:@"stream" toPeer:other error:&error];
    printf("stream unconnected: stream %s domain %s code %ld\n", stream ? "created" : "nil", error.domain.UTF8String, (long)error.code);
    __block NSError *completed = nil;
    __block BOOL called = NO;
    NSProgress *progress = [session sendResourceAtURL:[NSURL fileURLWithPath:@"/nonexistent/api-resource"] withName:@"resource" toPeer:other withCompletionHandler:^(NSError *resourceError) {
        completed = resourceError;
        called = YES;
    }];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    printf("resource unconnected: progress %s completion called %d domain %s code %ld\n", progress ? "returned" : "nil", called, completed.domain.UTF8String, (long)completed.code);
}

static void check_defaults(void)
{
    MCPeerID *me = [[MCPeerID alloc] initWithDisplayName:@"api-me"];
    MCSession *plain = [[MCSession alloc] initWithPeer:me];
    printf("initWithPeer: preference %ld identity %s connected %lu myPeerID %s\n", (long)plain.encryptionPreference, plain.securityIdentity ? "set" : "nil", (unsigned long)plain.connectedPeers.count, plain.myPeerID.displayName.UTF8String);
    MCSession *none = [[MCSession alloc] initWithPeer:me securityIdentity:nil encryptionPreference:MCEncryptionNone];
    printf("encryption None: preference %ld\n", (long)none.encryptionPreference);
    printf("peers: minimum %lu maximum %lu\n", (unsigned long)kMCSessionMinimumNumberOfPeers, (unsigned long)kMCSessionMaximumNumberOfPeers);
    printf("error domain %s\n", MCErrorDomain.UTF8String);
    printf("send modes: reliable %ld unreliable %ld\n", (long)MCSessionSendDataReliable, (long)MCSessionSendDataUnreliable);
    printf("encryption values: optional %ld required %ld none %ld\n", (long)MCEncryptionOptional, (long)MCEncryptionRequired, (long)MCEncryptionNone);
    printf("error codes: unknown %ld notConnected %ld invalid %ld unsupported %ld timedOut %ld cancelled %ld unavailable %ld\n", (long)MCErrorUnknown, (long)MCErrorNotConnected, (long)MCErrorInvalidParameter, (long)MCErrorUnsupported, (long)MCErrorTimedOut, (long)MCErrorCancelled, (long)MCErrorUnavailable);
    printf("session states: notConnected %ld connecting %ld connected %ld\n", (long)MCSessionStateNotConnected, (long)MCSessionStateConnecting, (long)MCSessionStateConnected);
    MCNearbyServiceAdvertiser *advertiser = [[MCNearbyServiceAdvertiser alloc] initWithPeer:me discoveryInfo:nil serviceType:@"rvnt-api"];
    printf("advertiser: info %s peer %s\n", advertiser.discoveryInfo ? "set" : "nil", advertiser.myPeerID.displayName.UTF8String);
    MCNearbyServiceBrowser *browser = [[MCNearbyServiceBrowser alloc] initWithPeer:me serviceType:@"rvnt-api"];
    printf("browser: peer %s\n", browser.myPeerID.displayName.UTF8String);
}

int main(void)
{
    @autoreleasepool {
        NSArray *types = @[@"rvnt-api", @"a", @"abcdefghijklmno", @"abcdefghijklmnop", @"ab-cd", @"ab--cd", @"-abcd", @"abcd-", @"ABCD", @"ab_cd", @"123", @"a1b2", @"", @"a b"];
        for (NSString *type in types) {
            check_service_type(type);
        }
        check_service_type(nil);
        check_info(@"discovery info nil", nil);
        check_info(@"discovery info empty", @{});
        check_info(@"discovery value 252 bytes", @{@"k": repeated(@"v", 252)});
        check_info(@"discovery value 253 bytes", @{@"k": repeated(@"v", 253)});
        check_info(@"discovery key 252 bytes", @{repeated(@"k", 252): @"v"});
        check_info(@"discovery key 253 bytes", @{repeated(@"k", 253): @"v"});
        check_info(@"discovery ten entries of 100 bytes", @{@"e0": repeated(@"v", 100), @"e1": repeated(@"v", 100), @"e2": repeated(@"v", 100), @"e3": repeated(@"v", 100), @"e4": repeated(@"v", 100), @"e5": repeated(@"v", 100), @"e6": repeated(@"v", 100), @"e7": repeated(@"v", 100), @"e8": repeated(@"v", 100), @"e9": repeated(@"v", 100)});
        check_defaults();
        check_session_errors();
    }
    return 0;
}
