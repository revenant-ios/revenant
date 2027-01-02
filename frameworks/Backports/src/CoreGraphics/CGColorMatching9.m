#include "../revenant_impl.h"
#import <CoreGraphics/CoreGraphics.h>
#include <pthread.h>
#include <stdint.h>
#include "revenant_colour.h"
#include "revenant_colour_cg.h"

typedef struct CGColorTransform *CGColorTransformRef;
CGColorTransformRef CGColorTransformCreate(CGColorSpaceRef space, CFDictionaryRef options);
CGColorRef CGColorTransformConvertColor(CGColorTransformRef transform, CGColorRef color, CGColorRenderingIntent intent);
void CGColorTransformRelease(CGColorTransformRef transform);

static BOOL revenant_is_pattern(CGColorSpaceRef space)
{
    return CGColorSpaceGetModel(space) == kCGColorSpaceModelPattern;
}

static CFDataRef revenant_profile_data(CGColorSpaceRef space)
{
    CFDataRef profile = CGColorSpaceCopyICCProfile(space);
    if (profile)
        return profile;
    int name = -1;
    CGColorSpaceModel model = CGColorSpaceGetModel(space);
    if (model == kCGColorSpaceModelRGB)
        name = REVENANT_SPACE_SRGB;
    else if (model == kCGColorSpaceModelMonochrome)
        name = REVENANT_SPACE_GRAY_GAMMA_2_2;
    if (name < 0)
        return NULL;
    uint8_t *bytes = malloc(8192);
    size_t length = bytes ? revenant_space_profile(name, bytes, 8192) : 0;
    profile = length > 0 ? CFDataCreate(kCFAllocatorDefault, bytes, (CFIndex)length) : NULL;
    free(bytes);
    return profile;
}

#define REVENANT_MATCH_CACHE 4

typedef struct {
    CFDataRef source, destination;
    revenant_transform *transform;
    uint64_t used;
} revenant_match_entry;

static pthread_mutex_t revenant_match_lock = PTHREAD_MUTEX_INITIALIZER;
static revenant_match_entry revenant_match_cache[REVENANT_MATCH_CACHE];
static uint64_t revenant_match_clock;

static revenant_transform *revenant_transform_from_data(CFDataRef sourceData, CFDataRef destinationData)
{
    revenant_profile *from = revenant_profile_parse(CFDataGetBytePtr(sourceData), (size_t)CFDataGetLength(sourceData));
    revenant_profile *to = revenant_profile_parse(CFDataGetBytePtr(destinationData), (size_t)CFDataGetLength(destinationData));
    revenant_transform *transform = from && to ? revenant_transform_create(from, to) : NULL;
    revenant_profile_free(from);
    revenant_profile_free(to);
    return transform;
}

static revenant_transform *revenant_cached_transform(CFDataRef sourceData, CFDataRef destinationData)
{
    revenant_match_entry *found = NULL, *oldest = &revenant_match_cache[0];
    for (int i = 0; i < REVENANT_MATCH_CACHE; i++) {
        revenant_match_entry *entry = &revenant_match_cache[i];
        if (entry->transform && CFEqual(entry->source, sourceData) && CFEqual(entry->destination, destinationData)) {
            found = entry;
            break;
        }
        if (!entry->transform || entry->used < oldest->used)
            oldest = entry;
    }
    if (!found) {
        revenant_transform *transform = revenant_transform_from_data(sourceData, destinationData);
        if (!transform)
            return NULL;
        if (oldest->transform) {
            revenant_transform_free(oldest->transform);
            CFRelease(oldest->source);
            CFRelease(oldest->destination);
        }
        oldest->source = CFRetain(sourceData);
        oldest->destination = CFRetain(destinationData);
        oldest->transform = transform;
        found = oldest;
    }
    found->used = ++revenant_match_clock;
    return found->transform;
}

static CGColorRef revenant_match_by_engine(CGColorSpaceRef space, CGColorRef color, CFDataRef sourceData, CFDataRef destinationData)
{
    CGColorRef matched = NULL;
    if (sourceData && destinationData) {
        pthread_mutex_lock(&revenant_match_lock);
        revenant_transform *transform = revenant_cached_transform(sourceData, destinationData);
        if (transform && CGColorGetNumberOfComponents(color) == (size_t)revenant_transform_channels(transform, NO) + 1) {
            size_t inputChannels = (size_t)revenant_transform_channels(transform, NO);
            size_t outputChannels = (size_t)revenant_transform_channels(transform, YES);
            const CGFloat *components = CGColorGetComponents(color);
            float input[4], output[4];
            for (size_t i = 0; i <= inputChannels; i++)
                input[i] = (float)components[i];
            uint32_t layoutInfo = kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little;
            revenant_pixels inputLayout, outputLayout;
            BOOL described = revenant_pixels_describe(32, (unsigned)(32 * (inputChannels + 1)), 16, layoutInfo, 1, &inputLayout)
                && revenant_pixels_describe(32, (unsigned)(32 * (outputChannels + 1)), 16, layoutInfo, 1, &outputLayout);
            if (described && revenant_transform_rows(transform, 1, 1, output, &outputLayout, input, &inputLayout)) {
                CGFloat values[4];
                for (size_t i = 0; i <= outputChannels; i++)
                    values[i] = output[i];
                matched = CGColorCreate(space, values);
            }
        }
        pthread_mutex_unlock(&revenant_match_lock);
    }
    return matched;
}

static CGColorRef revenant_match_by_system(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    CGColorTransformRef transform = CGColorTransformCreate(space, options);
    if (!transform)
        return NULL;
    CGColorRef matched = CGColorTransformConvertColor(transform, color, intent);
    CGColorTransformRelease(transform);
    return matched;
}

static CGColorRef revenant_drawn_rgb(CGColorRef color)
{
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGColorRef opaque = CGColorCreateCopyWithAlpha(color, 1);
    uint8_t pixel[4] = {0, 0, 0, 0};
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, rgb, kCGImageAlphaNoneSkipLast);
    CGColorRef drawn = NULL;
    if (context && opaque) {
        CGContextSetFillColorWithColor(context, opaque);
        CGContextFillRect(context, CGRectMake(0, 0, 1, 1));
        CGFloat components[4] = {pixel[0] / 255.0, pixel[1] / 255.0, pixel[2] / 255.0, CGColorGetAlpha(color)};
        drawn = CGColorCreate(rgb, components);
    }
    if (context)
        CGContextRelease(context);
    if (opaque)
        CGColorRelease(opaque);
    CGColorSpaceRelease(rgb);
    return drawn;
}

static CGColorRef revenant_rgb_of(CGColorRef color, CGColorRenderingIntent intent, CFDictionaryRef options)
{
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CFDataRef sourceData = revenant_profile_data(CGColorGetColorSpace(color)), rgbData = revenant_profile_data(rgb);
    CGColorRef matched = NULL;
    if (sourceData && rgbData)
        matched = CFEqual(sourceData, rgbData) ? CGColorRetain(color) : revenant_match_by_engine(rgb, color, sourceData, rgbData);
    else
        matched = revenant_match_by_system(rgb, intent, color, options);
    if (sourceData)
        CFRelease(sourceData);
    if (rgbData)
        CFRelease(rgbData);
    CGColorSpaceRelease(rgb);
    return matched;
}

static CGColorRef revenant_match_by_formula(CGColorSpaceRef space, CGColorRef rgb)
{
    if (CGColorGetNumberOfComponents(rgb) != 4)
        return NULL;
    const CGFloat *components = CGColorGetComponents(rgb);
    CGFloat r = components[0], g = components[1], b = components[2];
    CGFloat key = 1 - fmax(r, fmax(g, b));
    CGFloat scale = key < 1 ? 1 / (1 - key) : 0;
    CGFloat out[5] = {(1 - r - key) * scale, (1 - g - key) * scale, (1 - b - key) * scale, key, components[3]};
    return CGColorCreate(space, out);
}

static CGColorRef revenant_match_to_cmyk(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    CGColorRef rgb = revenant_rgb_of(color, intent, options);
    if (!rgb)
        return NULL;
    CGColorRef matched = revenant_match_by_formula(space, rgb);
    CGColorRelease(rgb);
    return matched;
}

static CGColorRef revenant_match_profiled(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    CFDataRef sourceData = revenant_profile_data(CGColorGetColorSpace(color)), destinationData = revenant_profile_data(space);
    CGColorRef matched = NULL;
    if (sourceData && destinationData)
        matched = CFEqual(sourceData, destinationData) ? CGColorRetain(color) : revenant_match_by_engine(space, color, sourceData, destinationData);
    else
        matched = revenant_match_by_system(space, intent, color, options);
    if (sourceData)
        CFRelease(sourceData);
    if (destinationData)
        CFRelease(destinationData);
    return matched;
}

CGColorRef BACKPORT_IMPL(CGColorCreateCopyByMatchingToColorSpace)(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    if (!space || !color)
        return NULL;
    CGColorSpaceRef source = CGColorGetColorSpace(color);
    if (!source || revenant_is_pattern(space) || revenant_is_pattern(source))
        return NULL;
    CGColorSpaceModel sourceModel = CGColorSpaceGetModel(source), destinationModel = CGColorSpaceGetModel(space);
    if (sourceModel == kCGColorSpaceModelCMYK && destinationModel == kCGColorSpaceModelCMYK)
        return CGColorRetain(color);
    if (destinationModel == kCGColorSpaceModelCMYK)
        return revenant_match_to_cmyk(space, intent, color, options);
    if (sourceModel == kCGColorSpaceModelCMYK) {
        CGColorRef drawn = revenant_drawn_rgb(color);
        if (!drawn)
            return NULL;
        CGColorRef matched = revenant_match_profiled(space, intent, drawn, options);
        CGColorRelease(drawn);
        return matched;
    }
    return revenant_match_profiled(space, intent, color, options);
}
