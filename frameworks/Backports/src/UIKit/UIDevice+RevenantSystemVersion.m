#include "../setup.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include "../Release/RevenantRelease.h"

@implementation UIDevice (RevenantSystemVersion)


@end

REVENANT_SETUP(load, revenant_install_system_version)
{
    if (!revenant_process_uses_release())
        return;
    Method inherited = class_getInstanceMethod([UIDevice class], @selector(systemVersion));
    IMP replacement = imp_implementationWithBlock(^NSString *(UIDevice *device) {
        return [NSString stringWithUTF8String:revenant_process_product()];
    });
    class_replaceMethod([UIDevice class], @selector(systemVersion), replacement, method_getTypeEncoding(inherited));
}

