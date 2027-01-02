#import "../app/revenant_check.h"
#import <CoreFoundation/CoreFoundation.h>
#include <stdarg.h>

static CFStringRef revenant_validated_list(CFStringRef format, CFStringRef specifiers, CFErrorRef *error, ...)
{
    va_list arguments;
    va_start(arguments, error);
    CFStringRef made = CFStringCreateStringWithValidatedFormatAndArguments(kCFAllocatorDefault, NULL, specifiers, format, arguments, error);
    va_end(arguments);
    return made;
}

static void revenant_check(NSString *check, BOOL ok, int negative, NSString *detail)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

REVENANT_CASE(cf_validated_format)
{
    CFErrorRef error = NULL;
    CFStringRef varargs = CFStringCreateStringWithValidatedFormat(kCFAllocatorDefault, NULL, CFSTR("%@%d"), CFSTR("%@ is %d"), &error, CFSTR("x"), 3);
    revenant_check(@"the varargs form renders its arguments", varargs != NULL && [(__bridge NSString *)varargs isEqualToString:@"x is 3"], negative,
                   [NSString stringWithFormat:@"rendered %@", (__bridge NSString *)varargs]);
    revenant_check(@"a valid format sets no error", error == NULL, negative, [NSString stringWithFormat:@"error %@", (__bridge NSError *)error]);

    CFErrorRef listError = NULL;
    CFStringRef list = revenant_validated_list(CFSTR("%@ is %d"), CFSTR("%@%d"), &listError, CFSTR("x"), 3);
    revenant_check(@"the va_list form matches the varargs form", list != NULL && varargs != NULL
                   && [(__bridge NSString *)list isEqualToString:(__bridge NSString *)varargs], negative,
                   [NSString stringWithFormat:@"rendered %@", (__bridge NSString *)list]);
    if (varargs)
        CFRelease(varargs);
    if (list)
        CFRelease(list);

    CFErrorRef mismatch = NULL;
    CFStringRef rejected = CFStringCreateStringWithValidatedFormat(kCFAllocatorDefault, NULL, CFSTR("%@"), CFSTR("%d"), &mismatch, 3);
    revenant_check(@"a format outside the valid specifiers returns NULL", rejected == NULL, negative,
                   [NSString stringWithFormat:@"returned %@", (__bridge NSString *)rejected]);
    revenant_check(@"a mismatched format sets an error", mismatch != NULL, negative, @"no error set");
    if (mismatch) {
        revenant_check(@"the error is in NSCocoaErrorDomain",
                       [(__bridge NSString *)CFErrorGetDomain(mismatch) isEqualToString:@"NSCocoaErrorDomain"], negative,
                       (__bridge NSString *)CFErrorGetDomain(mismatch));
        revenant_check(@"the error is NSFormattingError", CFErrorGetCode(mismatch) == 2048, negative,
                       [NSString stringWithFormat:@"code %ld", (long)CFErrorGetCode(mismatch)]);
        CFRelease(mismatch);
    }
}
