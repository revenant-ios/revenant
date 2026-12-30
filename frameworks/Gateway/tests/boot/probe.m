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

int main(void)
{
    @autoreleasepool {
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
