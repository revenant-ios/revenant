#import <UIKit/UIKit.h>
#include <dlfcn.h>
#import <objc/runtime.h>
#include <stdio.h>

#define GATEWAY(name) REVENANT_GATEWAY_FOLDER "/lib" name "Gateway.dylib"

static int failures;

static void check(const char *name, BOOL ok)
{
    failures += !ok;
    printf("%s %s\n", ok ? "ok" : "FAIL", name);
}

static BOOL from(Class class, const char *image)
{
    Dl_info info = {0};
    return dladdr((__bridge const void *)class, &info) != 0 && strcmp(info.dli_fname, image) == 0;
}

static BOOL system_method(Class class, SEL selector)
{
    Dl_info info = {0};
    return dladdr((const void *)class_getMethodImplementation(class, selector), &info) != 0
        && strncmp(info.dli_fname, "/System/", strlen("/System/")) == 0;
}

@interface ProbeSilentView : UIView
@end

@implementation ProbeSilentView

+ (BOOL)resolveInstanceMethod:(SEL)selector
{
    return NO;
}

+ (BOOL)resolveClassMethod:(SEL)selector
{
    return NO;
}

@end

static int asked;

static BOOL system_resolvers_ask(SEL resolver)
{
    static const char *const names[] = {"CoreData", "QuartzCore", "AVFoundation", "MapKit", "MediaPlayer", "StoreKit", "GameKit", "EventKit",
                                        "AddressBookUI", "MessageUI", "Social", "Accounts", "CoreImage", "CoreBluetooth", "PassKit"};
    for (size_t index = 0; index < sizeof names / sizeof *names; index++) {
        NSString *image = [NSString stringWithFormat:@"/System/Library/Frameworks/%s.framework/%s", names[index], names[index]];
        dlopen(image.fileSystemRepresentation, RTLD_NOW);
    }
    Class root = object_getClass([NSObject class]);
    Method method = class_getInstanceMethod(root, resolver);
    BOOL (*original)(Class, SEL, SEL) = (void *)method_getImplementation(method);
    IMP counting = imp_implementationWithBlock(^BOOL(Class self, SEL selector) {
        asked++;
        return original(self, resolver, selector);
    });
    method_setImplementation(method, counting);
    BOOL all = YES;
    unsigned count = 0;
    Class *classes = objc_copyClassList(&count);
    for (unsigned index = 0; index < count; index++) {
        Class base = classes[index];
        while (class_getSuperclass(base))
            base = class_getSuperclass(base);
        Class meta = object_getClass(classes[index]);
        Class above = class_getSuperclass(classes[index]);
        if (base != [NSObject class] || !above || class_getMethodImplementation(meta, resolver) == class_getMethodImplementation(object_getClass(above), resolver)
            || !system_method(meta, resolver))
            continue;
        asked = 0;
        ((BOOL (*)(Class, SEL, SEL))class_getMethodImplementation(meta, resolver))(classes[index], resolver, sel_registerName("revenantProbe"));
        if (!asked)
            printf("%s does not pass %s on\n", class_getName(classes[index]), sel_getName(resolver));
        all = all && asked;
    }
    free(classes);
    method_setImplementation(method, (IMP)original);
    return all;
}

int main(void)
{
    @autoreleasepool {
        check("a class with a resolver of its own has the added methods", [ProbeSilentView instancesRespondToSelector:@selector(safeAreaInsets)]
              && [ProbeSilentView respondsToSelector:@selector(performWithoutAnimation:)]);
        check("every system resolver reaches the added methods", system_resolvers_ask(@selector(resolveInstanceMethod:))
              && system_resolvers_ask(@selector(resolveClassMethod:)));
        NSURLComponents *url = [[NSURLComponents alloc] initWithString:@"https://example.org:81/a?b=c"];
        check("url components", [url.host isEqualToString:@"example.org"] && url.port.intValue == 81);
        NSString *date = [[[NSISO8601DateFormatter alloc] init] stringFromDate:[NSDate dateWithTimeIntervalSince1970:0]];
        check("iso 8601 date", [date isEqualToString:@"1970-01-01T00:00:00Z"]);
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"t" message:@"m" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"ok" style:UIAlertActionStyleDefault handler:nil]];
        check("alert controller", [alert.title isEqualToString:@"t"] && alert.actions.count == 1);
        check("added Foundation class", from([NSURLComponents class], GATEWAY("Foundation")));
        check("added UIKit classes", from([UIAlertController class], GATEWAY("UIKit"))
              && from([UIStackView class], GATEWAY("UIKit")));
        check("system Foundation class", from([NSFileManager class], "/System/Library/Frameworks/Foundation.framework/Foundation"));
        check("system UIKit class", from([UIView class], "/System/Library/Frameworks/UIKit.framework/UIKit"));
        [NSError setUserInfoValueProviderForDomain:@"probe" provider:^id(NSError *error, NSString *key) {
            return [key isEqualToString:NSLocalizedDescriptionKey] ? @"provided" : nil;
        }];
        check("a system method asks an added one", [[NSError errorWithDomain:@"probe" code:1 userInfo:nil].localizedDescription isEqualToString:@"provided"]);
        check("a system UIKit method is extended", !system_method([UITextView class], @selector(canBecomeFirstResponder))
              && system_method([UITextView class], @selector(hasText)));
        NSOperatingSystemVersion seen = [NSProcessInfo processInfo].operatingSystemVersion;
        check("process version is the SDK's", seen.majorVersion * 10000 + seen.minorVersion * 100 + seen.patchVersion == __IPHONE_OS_VERSION_MAX_ALLOWED);
        NSArray *parts = [[UIDevice currentDevice].systemVersion componentsSeparatedByString:@"."];
        check("device version is the process version", [parts[0] integerValue] == seen.majorVersion
              && [parts[1] integerValue] == seen.minorVersion);
        BOOL available = NO;
        if (@available(iOS 13.0, *))
            available = YES;
        check("a newer release is available where libSystem is dressed", available == REVENANT_LIBSYSTEM_DRESSED);
        printf("GATEWAY-DONE %d\n", failures);
    }
    return failures != 0;
}
