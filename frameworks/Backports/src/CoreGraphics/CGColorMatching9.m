#include "../revenant_impl.h"
#import <CoreGraphics/CoreGraphics.h>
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

static BOOL revenant_is_calibrated(CGColorSpaceRef space)
{
    CFDataRef profile = CGColorSpaceCopyICCProfile(space);
    if (profile)
        CFRelease(profile);
    return profile != NULL;
}

static CGColorRef revenant_match_by_engine(CGColorSpaceRef space, CGColorRef color, CGColorSpaceRef source)
{
    revenant_transform *transform = revenant_transform_between(source, space);
    if (!transform)
        return NULL;
    size_t inputChannels = (size_t)revenant_transform_channels(transform, NO);
    size_t outputChannels = (size_t)revenant_transform_channels(transform, YES);
    if (CGColorGetNumberOfComponents(color) != inputChannels + 1) {
        revenant_transform_free(transform);
        return NULL;
    }
    const CGFloat *components = CGColorGetComponents(color);
    float input[4], output[4];
    for (size_t i = 0; i <= inputChannels; i++)
        input[i] = (float)components[i];
    uint32_t layoutInfo = kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little;
    revenant_pixels inputLayout, outputLayout;
    BOOL described = revenant_pixels_describe(32, (unsigned)(32 * (inputChannels + 1)), 16, layoutInfo, 1, &inputLayout)
        && revenant_pixels_describe(32, (unsigned)(32 * (outputChannels + 1)), 16, layoutInfo, 1, &outputLayout);
    BOOL converted = described && revenant_transform_rows(transform, 1, 1, output, &outputLayout, input, &inputLayout);
    revenant_transform_free(transform);
    if (!converted)
        return NULL;
    CGFloat matched[4];
    for (size_t i = 0; i <= outputChannels; i++)
        matched[i] = output[i];
    return CGColorCreate(space, matched);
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

CGColorRef BACKPORT_IMPL(CGColorCreateCopyByMatchingToColorSpace)(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    if (!space || !color)
        return NULL;
    CGColorSpaceRef source = CGColorGetColorSpace(color);
    if (!source || revenant_is_pattern(space) || revenant_is_pattern(source))
        return NULL;
    if (revenant_is_calibrated(source) && revenant_is_calibrated(space)) {
        if (revenant_spaces_same(source, space))
            return CGColorRetain(color);
        return revenant_match_by_engine(space, color, source);
    }
    return revenant_match_by_system(space, intent, color, options);
}
