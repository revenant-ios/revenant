#import "../Foundation/check.h"
#include "../../src/revenant_impl.h"
#include <stdarg.h>

CFStringRef BACKPORT_IMPL(CFStringCreateStringWithValidatedFormat)(CFAllocatorRef alloc, CFDictionaryRef formatOptions, CFStringRef validFormatSpecifiers, CFStringRef format, CFErrorRef *errorPtr, ...);
CFStringRef BACKPORT_IMPL(CFStringCreateStringWithValidatedFormatAndArguments)(CFAllocatorRef alloc, CFDictionaryRef formatOptions, CFStringRef validFormatSpecifiers, CFStringRef format, va_list arguments, CFErrorRef *errorPtr);

static NSString *revenant_validated_list(CFStringRef format, CFStringRef specifiers, CFErrorRef *error, ...)
{
    va_list arguments;
    va_start(arguments, error);
    CFStringRef made = BACKPORT_IMPL(CFStringCreateStringWithValidatedFormatAndArguments)(NULL, NULL, specifiers, format, arguments, error);
    va_end(arguments);
    return (__bridge_transfer NSString *)made;
}

int main(int argc, char **argv)
{
    CFErrorRef error = NULL;
    NSString *fromVarargs = (__bridge_transfer NSString *)BACKPORT_IMPL(CFStringCreateStringWithValidatedFormat)(NULL, NULL, CFSTR("%@%d"), CFSTR("%@ is %d"), &error, CFSTR("x"), 3);
    revenant_expect_string("validated format renders its varargs", fromVarargs, @"x is 3");
    revenant_check(error == NULL, "a valid format sets no error", [NSString stringWithFormat:@"error %@", (__bridge NSError *)error]);
    NSString *fromList = revenant_validated_list(CFSTR("%@ is %d"), CFSTR("%@%d"), &error, CFSTR("x"), 3);
    revenant_expect_string("validated format from a va_list matches the varargs form", fromList, fromVarargs);
    CFErrorRef mismatch = NULL;
    CFStringRef rejected = BACKPORT_IMPL(CFStringCreateStringWithValidatedFormat)(NULL, NULL, CFSTR("%@"), CFSTR("%d"), &mismatch, 3);
    revenant_check(rejected == NULL && mismatch != NULL, "a format outside the valid specifiers returns NULL and an error",
                   [NSString stringWithFormat:@"returned %@, error %@", (__bridge NSString *)rejected, (__bridge NSError *)mismatch]);
    if (mismatch)
        CFRelease(mismatch);
    return revenant_finish();
}
