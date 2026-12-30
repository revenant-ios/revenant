#include "../revenant_impl.h"
#include "../revenant_image_type.h"
#include <dispatch/dispatch.h>
#include <dlfcn.h>

#define SYSTEM_CORE_GRAPHICS(name)                                                                             \
    static __typeof__(&name) system;                                                                           \
    static dispatch_once_t once;                                                                               \
    dispatch_once(&once, ^{                                                                                    \
        void *library = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW);    \
        system = (__typeof__(&name))dlsym(library, #name);                                                     \
    })

CFStringRef BACKPORT_IMPL(CGImageGetUTType)(CGImageRef image)
{
    return revenant_image_type(image);
}

CGImageRef CGImageCreateCopy(CGImageRef image)
{
    SYSTEM_CORE_GRAPHICS(CGImageCreateCopy);
    return revenant_image_of_type(system(image), revenant_image_type(image));
}

CGImageRef CGImageCreateCopyWithColorSpace(CGImageRef image, CGColorSpaceRef space)
{
    SYSTEM_CORE_GRAPHICS(CGImageCreateCopyWithColorSpace);
    return revenant_image_of_type(system(image, space), revenant_image_type(image));
}

CGImageRef CGImageCreateWithPNGDataProvider(CGDataProviderRef source, const CGFloat *decode, bool shouldInterpolate, CGColorRenderingIntent intent)
{
    SYSTEM_CORE_GRAPHICS(CGImageCreateWithPNGDataProvider);
    return revenant_image_of_type(system(source, decode, shouldInterpolate, intent), CFSTR("public.png"));
}

CGImageRef CGImageCreateWithJPEGDataProvider(CGDataProviderRef source, const CGFloat *decode, bool shouldInterpolate, CGColorRenderingIntent intent)
{
    SYSTEM_CORE_GRAPHICS(CGImageCreateWithJPEGDataProvider);
    return revenant_image_of_type(system(source, decode, shouldInterpolate, intent), CFSTR("public.jpeg"));
}
