#include "../setup.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static BOOL (*revenant_original_unwind)(id, SEL, SEL, UIViewController *, id);

REVENANT_SETUP(load, revenant_unwind_installer)
{
    Method old = class_getInstanceMethod([UIViewController class], @selector(canPerformUnwindSegueAction:fromViewController:withSender:));
    if (!old)
        return;
    revenant_original_unwind = (void *)method_getImplementation(old);
    method_setImplementation(old, imp_implementationWithBlock(^BOOL(UIViewController *controller, SEL action, UIViewController *fromViewController, id sender) {
        return [controller canPerformUnwindSegueAction:action fromViewController:fromViewController sender:sender];
    }));
}


@implementation UIViewController (RevenantUnwind13)

- (BOOL)canPerformUnwindSegueAction:(SEL)action fromViewController:(UIViewController *)fromViewController sender:(id)sender
{
    return revenant_original_unwind ? revenant_original_unwind(self, @selector(canPerformUnwindSegueAction:fromViewController:withSender:), action, fromViewController, sender) : NO;
}

@end
