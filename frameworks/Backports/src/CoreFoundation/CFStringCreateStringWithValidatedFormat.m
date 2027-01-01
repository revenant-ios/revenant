#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#include <stdarg.h>

CFStringRef BACKPORT_IMPL(CFStringCreateStringWithValidatedFormatAndArguments)(CFAllocatorRef alloc, CFDictionaryRef formatOptions, CFStringRef validFormatSpecifiers, CFStringRef format, va_list arguments, CFErrorRef *errorPtr);

CFStringRef BACKPORT_IMPL(CFStringCreateStringWithValidatedFormat)(CFAllocatorRef alloc, CFDictionaryRef formatOptions, CFStringRef validFormatSpecifiers, CFStringRef format, CFErrorRef *errorPtr, ...)
{
    va_list arguments;
    va_start(arguments, errorPtr);
    CFStringRef made = BACKPORT_IMPL(CFStringCreateStringWithValidatedFormatAndArguments)(alloc, formatOptions, validFormatSpecifiers, format, arguments, errorPtr);
    va_end(arguments);
    return made;
}
