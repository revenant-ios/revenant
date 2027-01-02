#include "../revenant_impl.h"
#import <CoreGraphics/CoreGraphics.h>
#include <dispatch/dispatch.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "revenant_colour.h"
#include "revenant_colour_cg.h"

#define REVENANT_MAX_PAIRS 16

typedef struct CGColorTransform *CGColorTransformRef;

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
    int pairs;
    revenant_transform *transform[REVENANT_MAX_PAIRS];
} RevenantColorConversion;

static void revenant_conversion_finalize(CFTypeRef cf)
{
    RevenantColorConversion *info = (RevenantColorConversion *)cf;
    for (int i = 0; i < info->pairs; i++)
        revenant_transform_free(info->transform[i]);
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

static RevenantColorConversion *revenant_conversion_new(void)
{
    RevenantColorConversion *info = (RevenantColorConversion *)_CFRuntimeCreateInstance(kCFAllocatorDefault, revenant_conversion_type(),
                                                                                       sizeof(RevenantColorConversion) - sizeof(RevenantCFBase), NULL);
    if (info)
        info->pairs = 0;
    return info;
}

static CGColorConversionInfoRef revenant_conversion_from_pairs(CGColorSpaceRef *sources, CGColorSpaceRef *destinations, int pairs)
{
    if (pairs < 1 || pairs > REVENANT_MAX_PAIRS)
        return NULL;
    RevenantColorConversion *info = revenant_conversion_new();
    if (!info)
        return NULL;
    for (int i = 0; i < pairs; i++) {
        info->transform[i] = revenant_transform_between(sources[i], destinations[i]);
        if (!info->transform[i]) {
            for (int j = 0; j < i; j++)
                revenant_transform_free(info->transform[j]);
            CFRelease((CFTypeRef)info);
            return NULL;
        }
        info->pairs = i + 1;
    }
    return (CGColorConversionInfoRef)info;
}

CFTypeID BACKPORT_IMPL(CGColorConversionInfoGetTypeID)(void)
{
    return revenant_conversion_type();
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreate)(CGColorSpaceRef src, CGColorSpaceRef dst)
{
    CGColorSpaceRef sources[1] = {src}, destinations[1] = {dst};
    return revenant_conversion_from_pairs(sources, destinations, 1);
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateWithOptions)(CGColorSpaceRef src, CGColorSpaceRef dst, CFDictionaryRef options)
{
    CGColorSpaceRef sources[1] = {src}, destinations[1] = {dst};
    return revenant_conversion_from_pairs(sources, destinations, 1);
}

CGColorConversionInfoRef BACKPORT_IMPL(CGColorConversionInfoCreateFromListWithArguments)(CFDictionaryRef options, CGColorSpaceRef space, CGColorConversionInfoTransformType transform, CGColorRenderingIntent intent, va_list arguments)
{
    CGColorSpaceRef spaces[2 * REVENANT_MAX_PAIRS];
    int types[2 * REVENANT_MAX_PAIRS];
    int count = 0;
    spaces[count] = space;
    types[count++] = (int)transform;
    for (;;) {
        CGColorSpaceRef next = va_arg(arguments, CGColorSpaceRef);
        if (!next)
            break;
        if (count >= 2 * REVENANT_MAX_PAIRS - 1)
            return NULL;
        int type = va_arg(arguments, int);
        (void)va_arg(arguments, int);
        spaces[count] = next;
        types[count++] = type;
    }
    if (count < 2 || count % 2 != 0)
        return NULL;
    CGColorSpaceRef sources[REVENANT_MAX_PAIRS], destinations[REVENANT_MAX_PAIRS];
    for (int i = 0; i < count; i += 2) {
        if (!spaces[i] || !spaces[i + 1])
            return NULL;
        if (types[i] != kCGColorConversionTransformFromSpace || types[i + 1] != kCGColorConversionTransformToSpace)
            return NULL;
        sources[i / 2] = spaces[i];
        destinations[i / 2] = spaces[i + 1];
    }
    return revenant_conversion_from_pairs(sources, destinations, count / 2);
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
    return NULL;
}

static revenant_pixels revenant_float_layout(size_t channels, size_t width)
{
    revenant_pixels layout;
    uint32_t info = kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little;
    revenant_pixels_describe(32, (unsigned)(32 * (channels + 1)), width * 4 * (channels + 1), info, width, &layout);
    return layout;
}

bool BACKPORT_IMPL(CGColorConversionInfoConvertData)(CGColorConversionInfoRef info, size_t width, size_t height, void *dst_data, CGColorBufferFormat dst_format, const void *src_data, CGColorBufferFormat src_format, CFDictionaryRef options)
{
    RevenantColorConversion *conversion = (RevenantColorConversion *)info;
    if (!conversion || conversion->pairs < 1 || !dst_data || !src_data)
        return false;
    if (width == 0 || height == 0)
        return true;
    revenant_transform *first = conversion->transform[0];
    revenant_transform *last = conversion->transform[conversion->pairs - 1];
    revenant_pixels sourceLayout, destinationLayout;
    if (dst_format.version != 0 || src_format.version != 0)
        return false;
    if (!revenant_pixels_describe(src_format.bitsPerComponent, src_format.bitsPerPixel, src_format.bytesPerRow, src_format.bitmapInfo, width, &sourceLayout)
        || !revenant_pixels_describe(dst_format.bitsPerComponent, dst_format.bitsPerPixel, dst_format.bytesPerRow, dst_format.bitmapInfo, width, &destinationLayout))
        return false;
    if (sourceLayout.colour == 1 || destinationLayout.colour == 1)
        return false;
    if (sourceLayout.colour != (size_t)revenant_transform_channels(first, NO) || destinationLayout.colour != (size_t)revenant_transform_channels(last, YES))
        return false;
    if (conversion->pairs == 1)
        return revenant_transform_rows(first, width, height, dst_data, &destinationLayout, src_data, &sourceLayout);
    size_t channelsMax = 3;
    size_t rowBytes = width * 4 * (channelsMax + 1);
    uint8_t *buffers[2] = {malloc(rowBytes), malloc(rowBytes)};
    if (!buffers[0] || !buffers[1]) {
        free(buffers[0]);
        free(buffers[1]);
        return false;
    }
    const uint8_t *from = src_data;
    uint8_t *to = dst_data;
    bool ok = true;
    for (size_t y = 0; y < height && ok; y++) {
        const uint8_t *sourceRow = from + y * src_format.bytesPerRow;
        uint8_t *destinationRow = to + y * dst_format.bytesPerRow;
        int current = 0;
        revenant_pixels output = revenant_float_layout((size_t)revenant_transform_channels(first, YES), width);
        ok = revenant_transform_rows(first, width, 1, buffers[current], &output, sourceRow, &sourceLayout);
        for (int i = 1; ok && i < conversion->pairs - 1; i++) {
            revenant_transform *stage = conversion->transform[i];
            revenant_pixels input = revenant_float_layout((size_t)revenant_transform_channels(stage, NO), width);
            revenant_pixels middle = revenant_float_layout((size_t)revenant_transform_channels(stage, YES), width);
            ok = revenant_transform_rows(stage, width, 1, buffers[1 - current], &middle, buffers[current], &input);
            current = 1 - current;
        }
        if (ok) {
            revenant_pixels input = revenant_float_layout((size_t)revenant_transform_channels(last, NO), width);
            ok = revenant_transform_rows(last, width, 1, destinationRow, &destinationLayout, buffers[current], &input);
        }
    }
    free(buffers[0]);
    free(buffers[1]);
    return ok;
}
