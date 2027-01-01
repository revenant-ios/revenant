#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>
#import <Social/Social.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"

@interface RevenantSocialCompose : SLComposeServiceViewController
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL posted;
@property (nonatomic, strong) NSArray *items;
@end

@implementation RevenantSocialCompose
- (void)didSelectCancel { self.cancelled = YES; }
- (void)didSelectPost { self.posted = YES; }
- (NSArray *)configurationItems { return self.items; }
@end

static void revenant_social_pump(NSTimeInterval seconds)
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

static void revenant_flag(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

REVENANT_CASE(social_compose)
{
    revenant_text_host();
    UIWindow *window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    UIViewController *root = [[UIViewController alloc] init];
    window.rootViewController = root;
    [window makeKeyAndVisible];

    SLComposeSheetConfigurationItem *item = [[SLComposeSheetConfigurationItem alloc] init];
    item.title = @"Account";
    item.value = @"@ada";
    item.valuePending = NO;
    __block BOOL tapped = NO;
    item.tapHandler = ^{ tapped = YES; };
    revenant_flag(@"a configuration item keeps its title, value and tap handler",
                  [item.title isEqualToString:@"Account"] && [item.value isEqualToString:@"@ada"] && item.tapHandler != nil && !item.valuePending,
                  item.title ?: @"nil", negative);

    NSArray *missing = @[SLServiceTypeTencentWeibo ?: @"", SLServiceTypeLinkedIn ?: @""];
    revenant_flag(@"the Tencent Weibo and LinkedIn constants exist", [missing[0] length] > 0 && [missing[1] length] > 0, @"a constant is nil", negative);
    Class composeClass = NSClassFromString(@"SLComposeViewController");
    BOOL tencent = [(id)composeClass isAvailableForServiceType:(NSString *)SLServiceTypeTencentWeibo];
    BOOL linkedIn = [(id)composeClass isAvailableForServiceType:(NSString *)SLServiceTypeLinkedIn];
    revenant_flag(@"Tencent Weibo and LinkedIn are not available as compose services", !tencent && !linkedIn,
                  @"a missing service reports available", negative);

    RevenantSocialCompose *compose = [[RevenantSocialCompose alloc] init];
    compose.items = @[item, [[SLComposeSheetConfigurationItem alloc] init]];
    [root presentViewController:compose animated:NO completion:nil];
    [compose.view layoutIfNeeded];
    revenant_social_pump(0.2);

    UINavigationController *navigation = nil;
    for (UIViewController *child in compose.childViewControllers) {
        if ([child isKindOfClass:[UINavigationController class]])
            navigation = (UINavigationController *)child;
    }
    UIViewController *sheet = navigation.topViewController;
    revenant_flag(@"the compose sheet is a navigation bar over the sheet's controller", navigation != nil && sheet != nil, @"no navigation bar", negative);
    revenant_flag(@"the sheet has a text view", [compose.textView isKindOfClass:[UITextView class]], @"no text view", negative);
    revenant_flag(@"the bar has Cancel on the left", sheet.navigationItem.leftBarButtonItem != nil, @"no left item", negative);
    UIBarButtonItem *post = sheet.navigationItem.rightBarButtonItem;
    revenant_flag(@"a valid sheet enables Post", post != nil && post.enabled, post ? @"Post is disabled" : @"no Post item", negative);

    compose.charactersRemaining = @(-3);
    revenant_flag(@"a negative count disables Post", !post.enabled && ![compose isContentValid], @"Post stayed enabled", negative);
    UILabel *counter = [sheet valueForKey:@"counterLabel"];
    revenant_flag(@"the remaining count shows on the sheet", !counter.hidden && [counter.text isEqualToString:@"-3"], counter.text ?: @"no count", negative);
    compose.charactersRemaining = @(12);
    revenant_flag(@"a positive count enables Post again", post.enabled && [counter.text isEqualToString:@"12"], counter.text ?: @"no count", negative);

    UITableView *table = [sheet valueForKey:@"table"];
    id controller = sheet;
    revenant_flag(@"the configuration items are listed as rows", [table numberOfRowsInSection:0] == 2, [NSString stringWithFormat:@"%ld rows", (long)[table numberOfRowsInSection:0]], negative);
    [controller tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    revenant_flag(@"tapping a configuration item runs its handler", tapped, @"the handler did not run", negative);

    [compose pushConfigurationViewController:[[UIViewController alloc] init]];
    revenant_social_pump(0.5);
    revenant_flag(@"a configuration screen is pushed on the sheet's navigation bar", navigation.viewControllers.count == 2, [NSString stringWithFormat:@"%lu screens", (unsigned long)navigation.viewControllers.count], negative);
    [compose popConfigurationViewController];
    revenant_social_pump(0.5);
    revenant_flag(@"popping returns to the sheet", navigation.viewControllers.count == 1, [NSString stringWithFormat:@"%lu screens", (unsigned long)navigation.viewControllers.count], negative);

    [post.target performSelector:post.action withObject:post];
    revenant_flag(@"Post calls didSelectPost", compose.posted, @"didSelectPost was not called", negative);
    [compose cancel];
    revenant_flag(@"cancel calls didSelectCancel", compose.cancelled, @"didSelectCancel was not called", negative);
    window.hidden = YES;
}
