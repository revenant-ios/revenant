#include "../revenant_impl.h"
#import <CoreGraphics/CoreGraphics.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "revenant_colour.h"
#include "revenant_colour_cg.h"

typedef CGColorSpaceRef (*revenant_create_named)(CFStringRef name);

static int revenant_named_space(CFStringRef name)
{
    if (!name)
        return -1;
    if (CFEqual(name, kCGColorSpaceSRGB))
        return REVENANT_SPACE_SRGB;
    if (CFEqual(name, kCGColorSpaceDisplayP3))
        return REVENANT_SPACE_DISPLAY_P3;
    if (CFEqual(name, kCGColorSpaceAdobeRGB1998))
        return REVENANT_SPACE_ADOBE_RGB;
    if (CFEqual(name, kCGColorSpaceROMMRGB))
        return REVENANT_SPACE_ROMM_RGB;
    if (CFEqual(name, kCGColorSpaceGenericGrayGamma2_2))
        return REVENANT_SPACE_GRAY_GAMMA_2_2;
    if (CFEqual(name, kCGColorSpaceLinearSRGB))
        return REVENANT_SPACE_LINEAR_SRGB;
    if (CFEqual(name, kCGColorSpaceLinearGray))
        return REVENANT_SPACE_LINEAR_GRAY;
    if (CFEqual(name, kCGColorSpaceITUR_709))
        return REVENANT_SPACE_ITU_R_709;
    if (CFEqual(name, kCGColorSpaceITUR_2020))
        return REVENANT_SPACE_ITU_R_2020;
    return -1;
}

static void revenant_release_bytes(void *info, const void *data, size_t size)
{
    free((void *)data);
}

static CGColorSpaceRef revenant_icc_space(const uint8_t *bytes, size_t length, int channels)
{
    uint8_t *copy = malloc(length);
    if (!copy)
        return NULL;
    memcpy(copy, bytes, length);
    CGDataProviderRef provider = CGDataProviderCreateWithData(copy, copy, length, revenant_release_bytes);
    const CGFloat range[6] = {0, 1, 0, 1, 0, 1};
    CGColorSpaceRef space = CGColorSpaceCreateICCBased((size_t)channels, range, provider, NULL);
    CGDataProviderRelease(provider);
    return space;
}

static CGColorSpaceRef revenant_system_named(CFStringRef name)
{
    static revenant_create_named function;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY | RTLD_NOLOAD);
        function = handle ? (revenant_create_named)dlsym(handle, "CGColorSpaceCreateWithName") : NULL;
    });
    return function ? function(name) : NULL;
}

CGColorSpaceRef BACKPORT_IMPL(CGColorSpaceCreateWithName)(CFStringRef name)
{
    CGColorSpaceRef system = revenant_system_named(name);
    int space = revenant_named_space(name);
    if (system || space < 0)
        return system;
    uint8_t *bytes = malloc(8192);
    if (!bytes)
        return NULL;
    size_t length = revenant_space_profile(space, bytes, 8192);
    CGColorSpaceRef result = NULL;
    revenant_profile *profile = length > 0 ? revenant_profile_parse(bytes, length) : NULL;
    int channels = profile ? revenant_profile_channels(profile) : 0;
    revenant_profile_free(profile);
    if (channels > 0)
        result = revenant_icc_space(bytes, length, channels);
    free(bytes);
    return result;
}

CGColorSpaceRef BACKPORT_IMPL(CGColorSpaceCreateWithICCData)(CFTypeRef data)
{
    if (!data)
        return NULL;
    CFDataRef bytes = NULL;
    BOOL owned = NO;
    if (CFGetTypeID(data) == CFDataGetTypeID()) {
        bytes = (CFDataRef)data;
    } else if (CFGetTypeID(data) == CGDataProviderGetTypeID()) {
        bytes = CGDataProviderCopyData((CGDataProviderRef)data);
        owned = YES;
    }
    if (!bytes)
        return NULL;
    CGColorSpaceRef result = NULL;
    revenant_profile *profile = revenant_profile_parse(CFDataGetBytePtr(bytes), (size_t)CFDataGetLength(bytes));
    int channels = revenant_profile_channels(profile);
    if (channels > 0)
        result = revenant_icc_space(CFDataGetBytePtr(bytes), (size_t)CFDataGetLength(bytes), channels);
    revenant_profile_free(profile);
    if (owned)
        CFRelease(bytes);
    return result;
}
