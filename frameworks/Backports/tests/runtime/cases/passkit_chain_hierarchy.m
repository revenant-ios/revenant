#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>

void revenant_text_host(void);

static void revenant_hierarchy_pump(NSTimeInterval seconds, BOOL (^done)(void))
{
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
}

REVENANT_CASE(passkit_chain_hierarchy)
{
    revenant_text_host();
    UIWindow *window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *app = [[UIViewController alloc] init];
    window.rootViewController = app;
    [window makeKeyAndVisible];

    UIViewController *first = [[UIViewController alloc] init];
    [app presentViewController:first animated:NO completion:nil];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return app.presentedViewController == first;
    });
    UIViewController *second = [[UIViewController alloc] init];
    [first presentViewController:second animated:NO completion:nil];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return first.presentedViewController == second;
    });
    revenant_expect_true(@"the hierarchy is app, first sheet and the second sheet it presents",
                         (app.presentedViewController == first && first.presentedViewController == second) != (BOOL)negative,
                         @"hierarchy not built");

    __block BOOL oldDismissed = NO;
    [first dismissViewControllerAnimated:NO completion:^{
        oldDismissed = YES;
    }];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return oldDismissed;
    });
    revenant_expect_true(@"dismissing the first sheet itself leaves the sheet it presents and the first sheet on screen",
                         (oldDismissed && first.presentedViewController == nil && app.presentedViewController == first) != (BOOL)negative,
                         @"the first sheet was removed by the call on first");

    __block BOOL presenterDismissed = NO;
    [app dismissViewControllerAnimated:NO completion:^{
        presenterDismissed = YES;
    }];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return presenterDismissed;
    });
    revenant_expect_true(@"dismissing from the presenter of the first sheet removes it",
                         (presenterDismissed && app.presentedViewController == nil) != (BOOL)negative,
                         @"the first sheet is still presented");

    UIViewController *appFirst = [[UIViewController alloc] init];
    UIViewController *appSecond = [[UIViewController alloc] init];
    [app presentViewController:appFirst animated:NO completion:nil];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return app.presentedViewController == appFirst;
    });
    [appFirst presentViewController:appSecond animated:NO completion:nil];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return appFirst.presentedViewController == appSecond;
    });
    __block BOOL sheetsGone = NO;
    if (appFirst.presentedViewController)
        [appFirst dismissViewControllerAnimated:NO completion:^{
            sheetsGone = appFirst.presentedViewController == nil;
        }];
    revenant_hierarchy_pump(3.0, ^BOOL {
        return sheetsGone;
    });
    revenant_expect_true(@"before the application is told, nothing the first sheet presents is left on screen",
                         (sheetsGone && appFirst.presentedViewController == nil && app.presentedViewController == appFirst) != (BOOL)negative,
                         @"a sheet the first sheet presents is still on screen");
}
