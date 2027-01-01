#include "../revenant_impl.h"
#import <Foundation/Foundation.h>

CFStringRef BACKPORT_IMPL(CFStringCreateStringWithValidatedFormatAndArguments)(CFAllocatorRef alloc, CFDictionaryRef formatOptions, CFStringRef validFormatSpecifiers, CFStringRef format, va_list arguments, CFErrorRef *errorPtr)
{
    NSError *error = nil;
    NSString *made = [[NSString alloc] initWithValidatedFormat:(__bridge NSString *)format validFormatSpecifiers:(__bridge NSString *)validFormatSpecifiers locale:nil arguments:arguments error:&error];
    if (errorPtr)
        *errorPtr = (__bridge_retained CFErrorRef)error;
    return (__bridge_retained CFStringRef)made;
}
