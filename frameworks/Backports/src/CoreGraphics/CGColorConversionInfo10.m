#include "../revenant_impl.h"
#import <CoreGraphics/CoreGraphics.h>
#include <dispatch/dispatch.h>
#include <stdarg.h>
#include <stdint.h>

typedef struct CGColorTransform *CGColorTransformRef;
CGColorTransformRef CGColorTransformCreate(CGColorSpaceRef space, CFDictionaryRef options);
CGColorRef CGColorTransformConvertColor(CGColorTransformRef transform, CGColorRef color, CGColorRenderingIntent intent);
void CGColorTransformRelease(CGColorTransformRef transform);
CFDataRef CGColorSpaceCopyICCProfile(CGColorSpaceRef space);

typedef struct {
    uintptr_t isa;
    uint8_t info[4];
#if __LP64__
    uint32_t rc;
#endif
} RevenantCFBase;

typedef struct {
    CFIndex version;
    const char *className;
    void (*init)(CFTypeRef cf);
    CFTypeRef (*copy)(CFAllocatorRef allocator, CFTypeRef cf);
    void (*finalize)(CFTypeRef cf);
    Boolean (*equal)(CFTypeRef cf1, CFTypeRef cf2);
    CFHashCode (*hash)(CFTypeRef cf);
    CFStringRef (*copyFormattingDesc)(CFTypeRef cf, CFDictionaryRef formatOptions);
    CFStringRef (*copyDebugDesc)(CFTypeRef cf);
} RevenantCFRuntimeClass;

CFTypeID _CFRuntimeRegisterClass(const RevenantCFRuntimeClass *cls);
CFTypeRef _CFRuntimeCreateInstance(CFAllocatorRef allocator, CFTypeID typeID, CFIndex extraBytes, unsigned char *category);

typedef struct {
    RevenantCFBase base;
    CGColorSpaceRef source;
    CGColorSpaceRef destination;
    CGColorTransformRef transform;
    CGColorRenderingIntent intent;
} RevenantColorConversion;

typedef struct {
    size_t step;
    size_t lead;
    BOOL hasAlpha;
    BOOL alphaFirst;
    BOOL premultiplied;
} RevenantPixelLayout;

static void revenant_conversion_finalize(CFTypeRef cf)
{
    RevenantColorConversion *info = (RevenantColorConversion *)cf;
    CGColorTransformRelease(info->transform);
    CGColorSpaceRelease(info->source);
    CGColorSpaceRelease(info->destination);
}

static const RevenantCFRuntimeClass revenant_conversion_class = {0, "CGColorConversionInfo", NULL, NULL, revenant_conversion_finalize, NULL, NULL, NULL, NULL};

static CFTypeID revenant_conversion_type(void)
{
    static CFTypeID identifier;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        identifier = _CFRuntimeRegisterClass(&revenant_conversion_class);
    });
    return identifier;
}

static BOOL revenant_calibrated(CGColorSpaceRef space)
{
    if (!space)
        return NO;
    switch (CGColorSpaceGetModel(space)) {
    case kCGColorSpaceModelRGB:
    case kCGColorSpaceModelMonochrome:
    case kCGColorSpaceModelCMYK:
    case kCGColorSpaceModelLab:
        break;
    default:
        return NO;
    }
    CFDataRef profile = CGColorSpaceCopyICCProfile(space);
    if (!profile)
        return NO;
    CFRelease(profile);
    return YES;
}

static BOOL revenant_same_space(CGColorSpaceRef first, CGColorSpaceRef second)
{
    if (first == second)
        return YES;
    CFDataRef firstProfile = CGColorSpaceCopyICCProfile(first);
    CFDataRef secondProfile = CGColorSpaceCopyICCProfile(second);
    BOOL same = firstProfile && secondProfile && CFEqual(firstProfile, secondProfile);
    if (firstProfile)
        CFRelease(firstProfile);
    if (secondProfile)
        CFRelease(secondProfile);
    return same;
}

static BOOL revenant_engine_converts(CGColorSpaceRef source, CGColorTransformRef transform, CGColorRenderingIntent intent)
{
    size_t count = CGColorSpaceGetNumberOfComponents(source);
    CGFloat components[5];
    for (size_t i = 0; i < count; i++)
        components[i] = 0.5;
    components[count] = 1;
    CGColorRef colour = CGColorCreate(source, components);
    if (!colour)
        return NO;
    CGColorRef converted = CGColorTransformConvertColor(transform, colour, intent);
    CGColorRelease(colour);
    if (converted)
        CGColorRelease(converted);
    return converted != NULL;
}

static CGColorConversionInfoRef revenant_conversion_create(CGColorSpaceRef source, CGColorSpaceRef destination, CFDictionaryRef options, CGColorRenderingIntent intent)
{
    if (!revenant_calibrated(source) || !revenant_calibrated(destination) || revenant_same_space(source, destination))
        return NULL;
    CGColorTransformRef transform = CGColorTransformCreate(destination, options);
    if (!transform)
        return NULL;
    if (!revenant_engine_converts(source, transform, intent)) {
        CGColorTransformRelease(transform);
        return NULL;
    }
    RevenantColorConversion *info = (RevenantColorConversion *)_CFRuntimeCreateInstance(kCFAllocatorDefault, revenant_conversion_type(),
                                                                                       sizeof(RevenantColorConversion) - sizeof(RevenantCFBase), NULL);
    info->source = CGColorSpaceRetain(source);
    info->destination = CGColorSpaceRetain(destination);
    info->transform = transform;
    info->intent = intent;
    return (CGColorConversionInfoRef)info;
}

CFTypeID BACKPORT_IMPL(CGColorConversionInfoGetTypeID)(void)
{
    return revenant_conversion_type();
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreate)(CGColorSpaceRef src, CGColorSpaceRef dst)
{
    return revenant_conversion_create(src, dst, NULL, kCGRenderingIntentDefault);
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateWithOptions)(CGColorSpaceRef src, CGColorSpaceRef dst, CFDictionaryRef options)
{
    return revenant_conversion_create(src, dst, options, kCGRenderingIntentDefault);
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateFromListWithArguments)(CFDictionaryRef options, CGColorSpaceRef space, CGColorConversionInfoTransformType transform, CGColorRenderingIntent intent, va_list arguments)
{
    if (transform != kCGColorConversionTransformFromSpace || !space)
        return NULL;
    CGColorSpaceRef destination = va_arg(arguments, CGColorSpaceRef);
    if (!destination)
        return NULL;
    CGColorConversionInfoTransformType to = va_arg(arguments, CGColorConversionInfoTransformType);
    CGColorRenderingIntent toIntent = va_arg(arguments, CGColorRenderingIntent);
    CGColorSpaceRef terminator = va_arg(arguments, CGColorSpaceRef);
    if (to != kCGColorConversionTransformToSpace || terminator)
        return NULL;
    return revenant_conversion_create(space, destination, options, toIntent);
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateFromList)(CFDictionaryRef options, CGColorSpaceRef space, CGColorConversionInfoTransformType transform, CGColorRenderingIntent intent, ...)
{
    va_list arguments;
    va_start(arguments, intent);
    CGColorConversionInfoRef info = BACKPORT_IMPL(CGColorConversionInfoCreateFromListWithArguments)(options, space, transform, intent, arguments);
    va_end(arguments);
    return info;
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateForToneMapping)(CGColorSpaceRef from, float source_headroom, CGColorSpaceRef to, float target_headroom, CGToneMapping method, CFDictionaryRef options, CFErrorRef *error)
{
    if (error)
        *error = CFErrorCreate(kCFAllocatorDefault, CFSTR("NSCocoaErrorDomain"), 3328, NULL);
    return NULL;
}

static BOOL revenant_layout(CGColorBufferFormat format, RevenantPixelLayout *layout)
{
    if (format.version != 0 || format.bitsPerComponent != 8)
        return NO;
    CGImageAlphaInfo alpha = (CGImageAlphaInfo)(format.bitmapInfo & kCGBitmapAlphaInfoMask);
    if (alpha == kCGImageAlphaOnly)
        return NO;
    BOOL withAlpha = alpha != kCGImageAlphaNone;
    if (format.bitsPerPixel != (withAlpha ? 32 : 24))
        return NO;
    layout->step = format.bitsPerPixel / 8;
    layout->hasAlpha = alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaLast || alpha == kCGImageAlphaPremultipliedFirst
        || alpha == kCGImageAlphaPremultipliedLast;
    layout->premultiplied = alpha == kCGImageAlphaPremultipliedFirst || alpha == kCGImageAlphaPremultipliedLast;
    layout->alphaFirst = alpha == kCGImageAlphaFirst || alpha == kCGImageAlphaPremultipliedFirst || alpha == kCGImageAlphaNoneSkipFirst;
    layout->lead = withAlpha && layout->alphaFirst ? 1 : 0;
    return YES;
}

static uint8_t revenant_byte(CGFloat component)
{
    CGFloat scaled = component * 255.0 + 0.5;
    if (scaled <= 0)
        return 0;
    if (scaled >= 255)
        return 255;
    return (uint8_t)scaled;
}

bool BACKPORT_IMPL(CGColorConversionInfoConvertData)(CGColorConversionInfoRef info, size_t width, size_t height, void *dst_data, CGColorBufferFormat dst_format, const void *src_data, CGColorBufferFormat src_format, CFDictionaryRef options)
{
    RevenantColorConversion *conversion = (RevenantColorConversion *)info;
    RevenantPixelLayout source, destination;
    if (!conversion || !revenant_layout(src_format, &source) || !revenant_layout(dst_format, &destination))
        return false;
    if (CGColorSpaceGetModel(conversion->source) != kCGColorSpaceModelRGB || CGColorSpaceGetModel(conversion->destination) != kCGColorSpaceModelRGB)
        return false;
    const uint8_t *from = src_data;
    uint8_t *to = dst_data;
    for (size_t y = 0; y < height; y++) {
        const uint8_t *sourceRow = from + y * src_format.bytesPerRow;
        uint8_t *destinationRow = to + y * dst_format.bytesPerRow;
        for (size_t x = 0; x < width; x++) {
            const uint8_t *pixel = sourceRow + x * source.step;
            uint8_t alpha = source.hasAlpha ? (source.alphaFirst ? pixel[0] : pixel[3]) : 255;
            CGFloat rgba[4];
            for (int c = 0; c < 3; c++) {
                uint8_t value = pixel[source.lead + c];
                if (source.premultiplied && alpha == 0)
                    value = 0;
                else if (source.premultiplied) {
                    unsigned int straight = (value * 255u + alpha / 2u) / alpha;
                    value = straight > 255 ? 255 : (uint8_t)straight;
                }
                rgba[c] = value / 255.0;
            }
            rgba[3] = alpha / 255.0;
            CGColorRef color = CGColorCreate(conversion->source, rgba);
            CGColorRef converted = CGColorTransformConvertColor(conversion->transform, color, conversion->intent);
            CGColorRelease(color);
            if (!converted)
                return false;
            const CGFloat *out = CGColorGetComponents(converted);
            CGFloat outAlpha = CGColorGetNumberOfComponents(converted) >= 4 ? out[3] : 1.0;
            uint8_t *target = destinationRow + x * destination.step;
            for (int c = 0; c < 3; c++) {
                CGFloat value = destination.premultiplied ? out[c] * outAlpha : out[c];
                target[destination.lead + c] = revenant_byte(value);
            }
            if (destination.hasAlpha)
                target[destination.alphaFirst ? 0 : 3] = revenant_byte(outAlpha);
            CGColorRelease(converted);
        }
    }
    return true;
}
