#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include "../setup.h"

static NSURL *revenant_receipt(NSBundle *bundle)
{
    return [bundle.bundleURL URLByAppendingPathComponent:@"StoreKit/receipt"];
}

REVENANT_SETUP(load, revenant_install_receipt_url)
{
    SEL selector = @selector(appStoreReceiptURL);
    IMP replacement = imp_implementationWithBlock(^NSURL *(NSBundle *self_) {
        return revenant_receipt(self_);
    });
    Method method = class_getInstanceMethod([NSBundle class], selector);
    if (method)
        method_setImplementation(method, replacement);
    else
        class_addMethod([NSBundle class], selector, replacement, "@@:");
}

@implementation NSBundle (RevenantReceiptURL)

- (NSURL *)appStoreReceiptURL
{
    return revenant_receipt(self);
}

@end
