#import "../app/revenant_check.h"
#import <Foundation/Foundation.h>
#import <MultipeerConnectivity/MultipeerConnectivity.h>
#import <UIKit/UIKit.h>
#import <arpa/inet.h>
#import <netinet/in.h>
#import <objc/runtime.h>

@interface MCNearbyServiceAdvertiser (RevenantRuntime)
- (uint16_t)revenantListeningPort;
@end

extern void RevenantMCSendInvitation(NSArray *addresses, MCPeerID *peerID, MCSession *session, NSData *context, NSTimeInterval timeout, MCPeerID *myPeerID, NSString *introduction);

@interface RevenantRuntimeAssistantDelegate : NSObject <MCAdvertiserAssistantDelegate>
@property (nonatomic, assign) BOOL presented;
@end

@implementation RevenantRuntimeAssistantDelegate
- (void)advertiserAssistantWillPresentInvitation:(MCAdvertiserAssistant *)advertiserAssistant
{
    self.presented = YES;
}
@end

static UIView *revenant_find_view(UIView *root, Class cls)
{
    if ([root isKindOfClass:cls]) {
        return root;
    }
    for (UIView *child in root.subviews) {
        UIView *found = revenant_find_view(child, cls);
        if (found) {
            return found;
        }
    }
    return nil;
}

static void revenant_wait(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

REVENANT_CASE(multipeer_ui)
{
    revenant_text_host();
    UIWindow *window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *root = [[UIViewController alloc] init];
    window.rootViewController = root;
    [window makeKeyAndVisible];

    MCPeerID *hostPeer = [[MCPeerID alloc] initWithDisplayName:@"runtime-ui-host"];
    MCSession *session = [[MCSession alloc] initWithPeer:hostPeer];
    MCBrowserViewController *browserController = [[MCBrowserViewController alloc] initWithServiceType:@"rvnt-run" session:session];
    [root presentViewController:browserController animated:NO completion:nil];
    revenant_wait(1);
    UITableView *table = (UITableView *)revenant_find_view(browserController.view, [UITableView class]);
    revenant_expect_true(@"the browser screen has a list of nearby players", table != nil, @"no table view on the screen");

    if (!negative) {
        [browserController browser:browserController.browser foundPeer:[[MCPeerID alloc] initWithDisplayName:@"runtime-remote"] withDiscoveryInfo:nil];
    }
    [table layoutIfNeeded];
    NSInteger rows = table ? [table numberOfRowsInSection:0] : 0;
    revenant_expect_true(@"the browser screen lists the peer it found", rows == 1, [NSString stringWithFormat:@"%ld rows", (long)rows]);
    if (rows == 1) {
        UITableViewCell *cell = [table.dataSource tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        revenant_expect_string(@"the listed player has its display name", cell.textLabel.text, @"runtime-remote");
    }
    [browserController dismissViewControllerAnimated:NO completion:nil];

    MCPeerID *remotePeer = [[MCPeerID alloc] initWithDisplayName:@"runtime-assistant-remote"];
    MCSession *remoteSession = [[MCSession alloc] initWithPeer:remotePeer];
    RevenantRuntimeAssistantDelegate *assistantDelegate = [[RevenantRuntimeAssistantDelegate alloc] init];
    MCAdvertiserAssistant *assistant = [[MCAdvertiserAssistant alloc] initWithServiceType:@"rvnt-run" discoveryInfo:nil session:session];
    assistant.delegate = assistantDelegate;
    if (!negative) {
        [assistant start];
    }
    revenant_wait(0.5);
    Ivar advertiserIvar = class_getInstanceVariable([assistant class], "_advertiser");
    MCNearbyServiceAdvertiser *inner = advertiserIvar ? object_getIvar(assistant, advertiserIvar) : nil;
    uint16_t port = [inner revenantListeningPort];
    if (port != 0) {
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
        NSData *context = [@"accept" dataUsingEncoding:NSUTF8StringEncoding];
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            RevenantMCSendInvitation(addresses, hostPeer, remoteSession, context, 20, remotePeer, nil);
        });
    }

    Ivar alertIvar = class_getInstanceVariable([assistant class], "_alert");
    UIAlertView *alert = nil;
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
    while (alert.window == nil && [limit timeIntervalSinceNow] > 0) {
        revenant_wait(0.2);
        alert = alertIvar ? (UIAlertView *)object_getIvar(assistant, alertIvar) : nil;
    }
    if (alert.window == nil || alert.hidden) {
        alert = nil;
    }
    revenant_expect_true(@"an invitation is shown on the screen by the advertiser assistant", alert != nil && assistantDelegate.presented,
                         negative ? @"the assistant was never started, so no invitation was shown" : @"no alert appeared");
    if (alert) {
        [alert dismissWithClickedButtonIndex:1 animated:NO];
    }
    [assistant stop];
    window.hidden = YES;
}
