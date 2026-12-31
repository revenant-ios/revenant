#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>

REVENANT_CASE(accessibility_custom_actions)
{
    UIView *view = [[UIView alloc] initWithFrame:CGRectZero];
    revenant_expect_true(@"a view starts with no actions", view.accessibilityCustomActions == nil, [view.accessibilityCustomActions description]);
    UIAccessibilityCustomAction *action = [[UIAccessibilityCustomAction alloc] initWithName:@"Archive" target:view selector:@selector(description)];
    view.accessibilityCustomActions = @[action];
    IMP getter = [NSObject instanceMethodForSelector:@selector(accessibilityCustomActions)];

    const char *bundle = "/System/Library/PrivateFrameworks/UIAccessibility.framework/UIAccessibility";
    revenant_expect_true(@"the system's accessibility library loads", dlopen(bundle, RTLD_NOW) != NULL, @(dlerror() ?: ""));
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];

    revenant_expect_integer(@"the actions outlive the load of the accessibility library", view.accessibilityCustomActions.count, negative ? 2 : 1);
    revenant_expect_true(@"the action is the one that was set", view.accessibilityCustomActions.firstObject == action, [view.accessibilityCustomActions description]);
    revenant_expect_true(@"the getter is still the backport's",
                         ([NSObject instanceMethodForSelector:@selector(accessibilityCustomActions)] == getter) != (BOOL)negative, @"");
}
