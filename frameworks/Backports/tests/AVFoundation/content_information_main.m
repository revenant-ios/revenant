#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSArray<NSString *> *content_information_selectors(void)
{
    return @[@"contentType", @"setContentType:", @"contentLength", @"setContentLength:",
             @"isByteRangeAccessSupported", @"setByteRangeAccessSupported:", @"allowedContentTypes",
             @"renewalDate", @"setRenewalDate:", @"isEntireLengthAvailableOnDemand", @"setEntireLengthAvailableOnDemand:"];
}

int main(void)
{
    @autoreleasepool {
        Class cls = NSClassFromString(@"AVAssetResourceLoadingContentInformationRequest");
        if (!cls) {
            printf("class missing\n");
            return 1;
        }
        printf("superclass: %s\n", class_getName(class_getSuperclass(cls)));
        for (NSString *name in content_information_selectors()) {
            Method method = class_getInstanceMethod(cls, NSSelectorFromString(name));
            printf("%s: %s\n", [name UTF8String], method ? method_getTypeEncoding(method) : "missing");
        }
        printf("ok\n");
    }
    return 0;
}
