#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

static char revenant_custom_compositor_key;

@implementation AVVideoComposition (RevenantCustomCompositor9)

- (Class)customVideoCompositorClass
{
    return objc_getAssociatedObject(self, &revenant_custom_compositor_key);
}

- (void)setCustomVideoCompositorClass:(Class)customVideoCompositorClass
{
    objc_setAssociatedObject(self, &revenant_custom_compositor_key, customVideoCompositorClass, OBJC_ASSOCIATION_ASSIGN);
}

- (id)revenant_copyWithZone:(NSZone *)zone
{
    id copy = [self revenant_copyWithZone:zone];
    Class compositorClass = objc_getAssociatedObject(self, &revenant_custom_compositor_key);
    if (compositorClass)
        objc_setAssociatedObject(copy, &revenant_custom_compositor_key, compositorClass, OBJC_ASSOCIATION_ASSIGN);
    return copy;
}

@end

REVENANT_SETUP(load, revenant_install_custom_compositor_copy9)
{
    Class cls = [AVVideoComposition class];
    Method original = class_getInstanceMethod(cls, @selector(copyWithZone:));
    Method replacement = class_getInstanceMethod(cls, @selector(revenant_copyWithZone:));
    if (original && replacement)
        method_exchangeImplementations(original, replacement);
}
