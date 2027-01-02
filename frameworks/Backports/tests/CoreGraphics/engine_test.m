#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include "../../src/CoreGraphics/revenant_colour.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *space_names[REVENANT_SPACE_COUNT] = {"sRGB", "Display P3", "Adobe RGB", "ROMM RGB", "generic RGB", "generic gray", "generic gray 2.2"};

typedef struct {
    const char *name;
    unsigned bits, bpp;
    uint32_t info;
    BOOL premultiplied;
    BOOL alpha;
    BOOL grey;
} revenant_test_format;

static const revenant_test_format formats[] = {
    {"8 RGB", 8, 24, kCGImageAlphaNone, NO, NO, NO},
    {"8 RGBX", 8, 32, kCGImageAlphaNoneSkipLast, NO, NO, NO},
    {"8 xRGB", 8, 32, kCGImageAlphaNoneSkipFirst, NO, NO, NO},
    {"8 RGBA", 8, 32, kCGImageAlphaLast, NO, YES, NO},
    {"8 ARGB", 8, 32, kCGImageAlphaFirst, NO, YES, NO},
    {"8 RGBA premultiplied", 8, 32, kCGImageAlphaPremultipliedLast, YES, YES, NO},
    {"8 ARGB premultiplied", 8, 32, kCGImageAlphaPremultipliedFirst, YES, YES, NO},
    {"16 RGBA big", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder16Big, NO, YES, NO},
    {"16 RGBA little", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder16Little, NO, YES, NO},
    {"float RGBA little", 32, 128, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"float RGB big", 32, 96, kCGImageAlphaNone | kCGBitmapFloatComponents | kCGBitmapByteOrder32Big, NO, NO, NO},
    {"8 gray", 8, 8, kCGImageAlphaNone, NO, NO, YES},
    {"8 gray alpha", 8, 16, kCGImageAlphaLast, NO, YES, YES},
    {"8 gray alpha premultiplied", 8, 16, kCGImageAlphaPremultipliedFirst, YES, YES, YES},
};

static const int levels[17] = {0, 16, 32, 48, 64, 80, 96, 112, 128, 143, 159, 175, 191, 207, 223, 239, 255};

static void put_sample(uint8_t *p, const revenant_test_format *format, double value, BOOL big)
{
    if (format->bits == 8 && !(format->info & kCGBitmapFloatComponents)) {
        p[0] = (uint8_t)lround(value * 255);
    } else if (format->bits == 16) {
        uint16_t word = (uint16_t)lround(value * 65535);
        if (big) {
            p[0] = word >> 8, p[1] = word & 0xFF;
        } else {
            p[0] = word & 0xFF, p[1] = word >> 8;
        }
    } else {
        float f = (float)value;
        uint8_t raw[4];
        memcpy(raw, &f, 4);
        for (int i = 0; i < 4; i++)
            p[i] = big ? raw[3 - i] : raw[i];
    }
}

static double get_sample(const uint8_t *p, const revenant_test_format *format, BOOL big)
{
    if (format->bits == 8)
        return p[0] / 255.0;
    if (format->bits == 16 && !(format->info & kCGBitmapFloatComponents)) {
        uint16_t word = big ? (uint16_t)(p[0] << 8 | p[1]) : (uint16_t)(p[1] << 8 | p[0]);
        return word / 65535.0;
    }
    uint8_t raw[4];
    for (int i = 0; i < 4; i++)
        raw[i] = big ? p[3 - i] : p[i];
    float f;
    memcpy(&f, raw, 4);
    return f;
}

static BOOL big_endian_of(const revenant_test_format *format)
{
    uint32_t order = format->info & kCGBitmapByteOrderMask;
    return !(order == kCGBitmapByteOrder16Little || order == kCGBitmapByteOrder32Little);
}

static NSUInteger colour_index(const revenant_test_format *format, BOOL unused)
{
    uint32_t mode = format->info & kCGBitmapAlphaInfoMask;
    BOOL first = mode == kCGImageAlphaFirst || mode == kCGImageAlphaPremultipliedFirst || mode == kCGImageAlphaNoneSkipFirst;
    return first ? 1 : 0;
}

static void encode_grid(const revenant_test_format *format, const int *grid, NSUInteger count, NSUInteger channels, double alpha, uint8_t *out)
{
    BOOL big = big_endian_of(format);
    NSUInteger components = format->bpp / format->bits;
    NSUInteger pixel = format->bpp / 8;
    BOOL first = colour_index(format, YES) == 1;
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t *p = out + i * pixel;
        double c[3] = {0, 0, 0};
        for (NSUInteger k = 0; k < channels; k++)
            c[k] = grid[i * channels + k] / 255.0;
        if (format->premultiplied)
            for (NSUInteger k = 0; k < channels; k++)
                c[k] *= alpha;
        NSUInteger lead = first ? 1 : 0;
        for (NSUInteger k = 0; k < channels; k++)
            put_sample(p + (lead + k) * format->bits / 8, format, c[k], big);
        if (format->alpha)
            put_sample(p + (first ? 0 : components - 1) * format->bits / 8, format, alpha, big);
        else if (components > channels)
            put_sample(p + (first ? 0 : components - 1) * format->bits / 8, format, 1.0, big);
    }
}

static NSUInteger worst_index;

static double largest_difference(const revenant_test_format *format, const uint8_t *ours, const uint8_t *apple, NSUInteger count, NSUInteger channels)
{
    BOOL big = big_endian_of(format);
    NSUInteger components = format->bpp / format->bits;
    NSUInteger pixel = format->bpp / 8;
    NSUInteger lead = colour_index(format, YES);
    double largest = 0;
    for (NSUInteger i = 0; i < count; i++)
        for (NSUInteger k = 0; k < channels; k++) {
            NSUInteger at = i * pixel + (lead + k) * format->bits / 8;
            double a = get_sample(ours + at, format, big) * 255;
            double b = get_sample(apple + at, format, big) * 255;
            if (fabs(a - b) > largest) {
                largest = fabs(a - b);
                worst_index = i;
            }
        }
    (void)components;
    return largest;
}

static CGColorSpaceRef apple_profile(const uint8_t *bytes, size_t length)
{
    CFDataRef data = CFDataCreate(kCFAllocatorDefault, bytes, (CFIndex)length);
    CGColorSpaceRef space = CGColorSpaceCreateWithICCData(data);
    CFRelease(data);
    return space;
}

static BOOL convert_both(revenant_profile *sourceProfile, revenant_profile *destinationProfile, CGColorConversionInfoRef apple,
                         const revenant_test_format *from, const revenant_test_format *to, const uint8_t *input, NSUInteger count,
                         uint8_t *ours, uint8_t *reference, NSUInteger channels)
{
    (void)sourceProfile;
    (void)destinationProfile;
    revenant_transform *transform = revenant_transform_create(sourceProfile, destinationProfile);
    if (!transform) {
        fprintf(stderr, "no transform\n");
        return NO;
    }
    revenant_pixels sourceLayout, destinationLayout;
    NSUInteger width = count;
    if (!revenant_pixels_describe(from->bits, from->bpp, width * from->bpp / 8, from->info, width, &sourceLayout)
        || !revenant_pixels_describe(to->bits, to->bpp, width * to->bpp / 8, to->info, width, &destinationLayout)) {
        fprintf(stderr, "describe refused %s / %s\n", from->name, to->name);
        revenant_transform_free(transform);
        return NO;
    }
    BOOL converted = revenant_transform_rows(transform, width, 1, ours, &destinationLayout, input, &sourceLayout);
    revenant_transform_free(transform);
    if (!converted) {
        fprintf(stderr, "rows refused %s / %s\n", from->name, to->name);
        return NO;
    }
    CGColorBufferFormat in = {0, from->info, from->bits, from->bpp, (uint32_t)(width * from->bpp / 8)};
    CGColorBufferFormat out = {0, to->info, to->bits, to->bpp, (uint32_t)(width * to->bpp / 8)};
    if (!CGColorConversionInfoConvertData(apple, width, 1, reference, out, input, in, NULL)) {
        fprintf(stderr, "Apple refused %s / %s\n", from->name, to->name);
        return NO;
    }
    (void)channels;
    return YES;
}

static double matching_difference(CGColorSpaceRef source, CGColorSpaceRef destination, revenant_profile *sourceProfile,
                                  revenant_profile *destinationProfile, const int *colours, NSUInteger count, NSUInteger channels)
{
    revenant_transform *transform = revenant_transform_create(sourceProfile, destinationProfile);
    if (!transform)
        return -1;
    revenant_pixels in, out;
    revenant_pixels_describe(8, 8 * channels, channels, kCGImageAlphaNone, 1, &in);
    NSUInteger outChannels = revenant_transform_channels(transform, YES);
    revenant_pixels_describe(8, 8 * outChannels, outChannels, kCGImageAlphaNone, 1, &out);
    double largest = 0;
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t pixel[3] = {0, 0, 0}, ours[3] = {0, 0, 0};
        CGFloat components[4] = {0, 0, 0, 0};
        for (NSUInteger k = 0; k < channels; k++) {
            pixel[k] = (uint8_t)colours[i * channels + k];
            components[k] = colours[i * channels + k] / 255.0;
        }
        components[channels] = 1;
        CGColorRef color = CGColorCreate(source, components);
        CGColorRef matched = CGColorCreateCopyByMatchingToColorSpace(destination, kCGRenderingIntentDefault, color, NULL);
        if (!color || !matched)
            return -1;
        const CGFloat *reference = CGColorGetComponents(matched);
        revenant_transform_rows(transform, 1, 1, ours, &out, pixel, &in);
        for (NSUInteger k = 0; k < outChannels; k++) {
            double difference = fabs(ours[k] - reference[k] * 255.0);
            if (difference > largest)
                largest = difference;
        }
        CGColorRelease(color);
        CGColorRelease(matched);
    }
    revenant_transform_free(transform);
    return largest;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        NSUInteger grid = 17 * 17 * 17;
        int *rgb = malloc(sizeof(int) * grid * 3);
        int *gray = malloc(sizeof(int) * 17);
        NSUInteger n = 0;
        for (int r = 0; r < 17; r++)
            for (int g = 0; g < 17; g++)
                for (int b = 0; b < 17; b++, n++) {
                    rgb[n * 3] = levels[r], rgb[n * 3 + 1] = levels[g], rgb[n * 3 + 2] = levels[b];
                }
        for (int i = 0; i < 17; i++)
            gray[i] = levels[i];

        uint8_t profiles[REVENANT_SPACE_COUNT][4096];
        size_t profileLength[REVENANT_SPACE_COUNT];
        revenant_profile *parsed[REVENANT_SPACE_COUNT];
        CGColorSpaceRef apple[REVENANT_SPACE_COUNT];
        CGColorSpaceRef named[REVENANT_SPACE_COUNT];
        CFStringRef names[REVENANT_SPACE_COUNT] = {kCGColorSpaceSRGB, kCGColorSpaceDisplayP3, kCGColorSpaceAdobeRGB1998,
                                                   kCGColorSpaceROMMRGB, kCGColorSpaceGenericRGB, kCGColorSpaceGenericGray,
                                                   kCGColorSpaceGenericGrayGamma2_2};
        for (int s = 0; s < REVENANT_SPACE_COUNT; s++) {
            profileLength[s] = revenant_space_profile(s, profiles[s], sizeof profiles[s]);
            parsed[s] = revenant_profile_parse(profiles[s], profileLength[s]);
            apple[s] = apple_profile(profiles[s], profileLength[s]);
            named[s] = CGColorSpaceCreateWithName(names[s]);
            printf("%s: profile %zu bytes, parsed %s, Apple %s, named %s\n", space_names[s], profileLength[s],
                   parsed[s] ? "yes" : "NO", apple[s] ? "yes" : "NO", named[s] ? "yes" : "NO");
        }

        double overall = 0;
        int failures = 0;
        BOOL passed = YES;
        for (int src = 0; src < REVENANT_SPACE_COUNT; src++)
            for (int dst = 0; dst < REVENANT_SPACE_COUNT; dst++) {
                if (src == dst || !parsed[src] || !parsed[dst] || !apple[src] || !apple[dst])
                    continue;
                CGColorRenderingIntent intent = getenv("REVENANT_INTENT") ? (CGColorRenderingIntent)atoi(getenv("REVENANT_INTENT")) : kCGRenderingIntentDefault;
                CGColorConversionInfoRef info = CGColorConversionInfoCreateFromList(NULL, apple[src], kCGColorConversionTransformFromSpace, intent, apple[dst],
                                                                                   kCGColorConversionTransformToSpace, intent, NULL);
                if (!info) {
                    printf("%s -> %s: Apple creates no conversion\n", space_names[src], space_names[dst]);
                    continue;
                }
                NSUInteger srcChannels = revenant_profile_channels(parsed[src]);
                NSUInteger dstChannels = revenant_profile_channels(parsed[dst]);
                NSUInteger count = srcChannels == 1 ? 17 : grid;
                int *colours = srcChannels == 1 ? gray : rgb;
                double pairLargest = 0;
                NSUInteger pairFailures = 0;
                const char *worstFormat = "";
                static const int rgbFormats[] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10};
                static const int grayFormats[] = {11, 12, 13};
                int steps = 11;
                for (int f = 0; f < steps; f++) {
                    const revenant_test_format *from = &formats[srcChannels == 1 ? grayFormats[f % 3] : rgbFormats[f]];
                    const revenant_test_format *to = &formats[dstChannels == 1 ? grayFormats[f % 3] : rgbFormats[f]];
                    NSUInteger pixel = from->bpp / 8;
                    uint8_t *input = calloc(count, pixel), *ours = calloc(count, to->bpp / 8), *reference = calloc(count, to->bpp / 8);
                    encode_grid(from, colours, count, srcChannels, 200 / 255.0, input);
                    if (convert_both(parsed[src], parsed[dst], info, from, to, input, count, ours, reference, dstChannels)) {
                        double difference = largest_difference(to, ours, reference, count, dstChannels);
                        if (difference > pairLargest) {
                            pairLargest = difference;
                            worstFormat = from->name;
                            if (getenv("REVENANT_DEBUG")) {
                                BOOL big = big_endian_of(to);
                                NSUInteger lead = colour_index(to, YES);
                                NSUInteger pixel = to->bpp / 8;
                                printf("  worst at input %d,%d,%d: ours", colours[worst_index * srcChannels], srcChannels == 3 ? colours[worst_index * 3 + 1] : 0, srcChannels == 3 ? colours[worst_index * 3 + 2] : 0);
                                for (NSUInteger k = 0; k < dstChannels; k++)
                                    printf(" %.2f", get_sample(ours + worst_index * pixel + (lead + k) * to->bits / 8, to, big) * 255);
                                printf(" apple");
                                for (NSUInteger k = 0; k < dstChannels; k++)
                                    printf(" %.2f", get_sample(reference + worst_index * pixel + (lead + k) * to->bits / 8, to, big) * 255);
                                printf("\n");
                            }
                        }
                    } else {
                        failures++;
                        pairFailures++;
                    }
                    free(input);
                    free(ours);
                    free(reference);
                }
                if (srcChannels == 1 || dstChannels == 1) {
                    double matched = matching_difference(apple[src], apple[dst], parsed[src], parsed[dst], colours, count, srcChannels);
                    printf("%s -> %s: colour matching reference, largest difference %.3f of 255\n", space_names[src], space_names[dst], matched);
                    if (matched > overall)
                        overall = matched;
                    if (matched < 0 || matched > 0.75)
                        passed = NO;
                    CFRelease(info);
                    continue;
                }
                printf("%s -> %s: largest difference %.3f of 255 (format %s)\n", space_names[src], space_names[dst], pairLargest, worstFormat);
                if (pairLargest > overall)
                    overall = pairLargest;
                if (pairFailures || pairLargest > 1.1)
                    passed = NO;
                CFRelease(info);
            }
        printf("largest difference over all pairs and formats: %.3f of 255; conversions not made: %d\n", overall, failures);
        if (!passed)
            return 1;
        free(rgb);
        free(gray);
    }
    return 0;
}
