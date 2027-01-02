#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include "../../src/CoreGraphics/revenant_colour.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *space_names[REVENANT_SPACE_COUNT] = {"sRGB", "Display P3", "Adobe RGB", "ROMM RGB", "gray 2.2", "linear sRGB", "linear gray",
                                                       "ITU-R 709", "ITU-R 2020"};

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
    {"8 XRGB", 8, 32, kCGImageAlphaNoneSkipFirst, NO, NO, NO},
    {"8 RGBA", 8, 32, kCGImageAlphaLast, NO, YES, NO},
    {"8 ARGB", 8, 32, kCGImageAlphaFirst, NO, YES, NO},
    {"8 RGBA premultiplied", 8, 32, kCGImageAlphaPremultipliedLast, YES, YES, NO},
    {"8 ARGB premultiplied", 8, 32, kCGImageAlphaPremultipliedFirst, YES, YES, NO},
    {"8 BGRA", 8, 32, kCGImageAlphaFirst | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"8 ABGR", 8, 32, kCGImageAlphaLast | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"8 BGRA premultiplied", 8, 32, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little, YES, YES, NO},
    {"8 BGRX", 8, 32, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little, NO, NO, NO},
    {"8 XBGR", 8, 32, kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Little, NO, NO, NO},
    {"16 RGB big", 16, 48, kCGImageAlphaNone | kCGBitmapByteOrder16Big, NO, NO, NO},
    {"16 RGBA big", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder16Big, NO, YES, NO},
    {"16 RGBA little", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder16Little, NO, YES, NO},
    {"16 RGBA 32Little", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"16 BGRA 32Little", 16, 64, kCGImageAlphaFirst | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"float RGBA little", 32, 128, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"float BGRA little", 32, 128, kCGImageAlphaFirst | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"float RGB big", 32, 96, kCGImageAlphaNone | kCGBitmapFloatComponents | kCGBitmapByteOrder32Big, NO, NO, NO},
    {"half RGBA little", 16, 64, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder16Little, NO, YES, NO},
    {"half RGBA big", 16, 64, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder16Big, NO, YES, NO},
    {"8 gray", 8, 8, kCGImageAlphaNone, NO, NO, YES},
    {"8 gray alpha", 8, 16, kCGImageAlphaLast, NO, YES, YES},
    {"8 gray alpha first", 8, 16, kCGImageAlphaFirst, NO, YES, YES},
    {"8 gray alpha premultiplied", 8, 16, kCGImageAlphaPremultipliedFirst, YES, YES, YES},
    {"16 gray alpha little", 16, 32, kCGImageAlphaLast | kCGBitmapByteOrder16Little, NO, YES, YES},
    {"8 RGBA 16Little", 8, 32, kCGImageAlphaLast | kCGBitmapByteOrder16Little, NO, YES, NO},
    {"float RGBA 16Little", 32, 128, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder16Little, NO, YES, NO},
    {"16 RGBA default", 16, 64, kCGImageAlphaLast, NO, YES, NO},
    {"8 RGBA 32Big", 8, 32, kCGImageAlphaLast | kCGBitmapByteOrder32Big, NO, YES, NO},
    {"8 RGBA 16Big", 8, 32, kCGImageAlphaLast | kCGBitmapByteOrder16Big, NO, YES, NO},
    {"half RGBA 32Little", 16, 64, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little, NO, YES, NO},
    {"float RGBA 32Big", 32, 128, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Big, NO, YES, NO},
    {"float RGBA default", 32, 128, kCGImageAlphaLast | kCGBitmapFloatComponents, NO, YES, NO},
    {"float gray alpha little", 32, 64, kCGImageAlphaLast | kCGBitmapFloatComponents | kCGBitmapByteOrder32Little, NO, YES, YES},
};
#define format_total (sizeof formats / sizeof formats[0])

static const int levels[17] = {0, 16, 32, 48, 64, 80, 96, 112, 128, 143, 159, 175, 191, 207, 223, 239, 255};

static size_t memory_offset(const revenant_test_format *f, size_t component, size_t byte)
{
    size_t unit = f->bits / 8, pixel = f->bpp / 8;
    size_t logical = component * unit + byte;
    uint32_t order = f->info & kCGBitmapByteOrderMask;
    size_t group = order == kCGBitmapByteOrder16Little ? 2 : order == kCGBitmapByteOrder32Little ? 4 : 1;
    if (group == 1)
        return logical;
    if (pixel % group != 0)
        group = pixel;
    return (logical / group) * group + (group - 1 - logical % group);
}

static uint32_t word_at(const uint8_t *p, const revenant_test_format *f, size_t k)
{
    uint32_t word = 0;
    for (size_t b = 0; b < f->bits / 8; b++)
        word = word << 8 | p[memory_offset(f, k, b)];
    return word;
}

static void set_word(uint8_t *p, const revenant_test_format *f, size_t k, uint32_t word)
{
    size_t unit = f->bits / 8;
    for (size_t b = 0; b < unit; b++)
        p[memory_offset(f, k, b)] = (uint8_t)(word >> (8 * (unit - 1 - b)));
}

static double value_at(const uint8_t *p, const revenant_test_format *f, size_t k)
{
    uint32_t word = word_at(p, f, k);
    if (f->bits == 8)
        return word / 255.0;
    if (!(f->info & kCGBitmapFloatComponents))
        return word / 65535.0;
    if (f->bits == 16) {
        uint16_t half = (uint16_t)word;
        _Float16 value;
        memcpy(&value, &half, sizeof half);
        return (double)value;
    }
    float value;
    memcpy(&value, &word, sizeof value);
    return value;
}

static void put_value(uint8_t *p, const revenant_test_format *f, size_t k, double v)
{
    uint32_t word;
    if (f->bits == 8 && !(f->info & kCGBitmapFloatComponents)) {
        word = (uint32_t)lround(fmin(fmax(v, 0), 1) * 255);
    } else if (!(f->info & kCGBitmapFloatComponents)) {
        word = (uint32_t)lround(fmin(fmax(v, 0), 1) * 65535);
    } else if (f->bits == 16) {
        _Float16 value = (_Float16)v;
        uint16_t half;
        memcpy(&half, &value, sizeof half);
        word = half;
    } else {
        float value = (float)v;
        memcpy(&word, &value, sizeof word);
    }
    set_word(p, f, k, word);
}

static NSUInteger alpha_index(const revenant_test_format *f)
{
    BOOL first = (f->info & kCGBitmapAlphaInfoMask) == kCGImageAlphaFirst || (f->info & kCGBitmapAlphaInfoMask) == kCGImageAlphaPremultipliedFirst
                 || (f->info & kCGBitmapAlphaInfoMask) == kCGImageAlphaNoneSkipFirst;
    return first ? 0 : f->bpp / f->bits - 1;
}

static NSUInteger colour_lead(const revenant_test_format *f, NSUInteger channels)
{
    return (f->bpp / f->bits > channels && alpha_index(f) == 0) ? 1 : 0;
}

static void encode_grid(const revenant_test_format *f, const int *colours, NSUInteger count, NSUInteger channels, double alpha, uint8_t *out)
{
    NSUInteger pixel = f->bpp / 8;
    NSUInteger components = f->bpp / f->bits;
    NSUInteger lead = colour_lead(f, channels);
    for (NSUInteger i = 0; i < count; i++) {
        uint8_t *p = out + i * pixel;
        memset(p, 0, pixel);
        for (NSUInteger k = 0; k < channels; k++) {
            double c = colours[i * channels + k] / 255.0;
            if (f->premultiplied)
                c *= alpha;
            put_value(p, f, lead + k, c);
        }
        if (f->alpha)
            put_value(p, f, alpha_index(f), alpha);
        else if (components > channels)
            set_word(p, f, alpha_index(f), 0);
    }
}

typedef struct {
    double white[2];
    double primaries[3][2];
    int curve;
    double gamma;
} exact_space;

static const exact_space exact_spaces[REVENANT_SPACE_COUNT] = {
    {{0.3127, 0.3290}, {{0.64, 0.33}, {0.30, 0.60}, {0.15, 0.06}}, 1, 0},
    {{0.3127, 0.3290}, {{0.680, 0.320}, {0.265, 0.690}, {0.150, 0.060}}, 1, 0},
    {{0.3127, 0.3290}, {{0.64, 0.33}, {0.21, 0.71}, {0.15, 0.06}}, 0, 563.0 / 256.0},
    {{0.3457, 0.3585}, {{0.7347, 0.2653}, {0.1596, 0.8404}, {0.0366, 0.0001}}, 0, 1.8},
    {{0.3457, 0.3585}, {{0, 0}, {0, 0}, {0, 0}}, 1, 0},
    {{0.3127, 0.3290}, {{0.64, 0.33}, {0.30, 0.60}, {0.15, 0.06}}, 0, 1.0},
    {{0.3457, 0.3585}, {{0, 0}, {0, 0}, {0, 0}}, 0, 1.0},
    {{0.3127, 0.3290}, {{0.64, 0.33}, {0.30, 0.60}, {0.15, 0.06}}, 0, 2.4},
    {{0.3127, 0.3290}, {{0.708, 0.292}, {0.170, 0.797}, {0.131, 0.046}}, 0, 2.4},
};

static const double exact_bradford[3][3] = {{0.8951, 0.2664, -0.1614}, {-0.7502, 1.7135, 0.0367}, {0.0389, -0.0685, 1.0296}};
static const double exact_bradford_inverse[3][3] = {{0.9869929, -0.1470543, 0.1599627}, {0.4323053, 0.5183603, 0.0492912}, {-0.0085287, 0.0400428, 0.9684867}};
static const double exact_d50[3] = {0.9642, 1.0, 0.8249};

static void invert3(const double m[3][3], double out[3][3])
{
    double det = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
                 + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
    out[0][0] = (m[1][1] * m[2][2] - m[1][2] * m[2][1]) / det;
    out[0][1] = (m[0][2] * m[2][1] - m[0][1] * m[2][2]) / det;
    out[0][2] = (m[0][1] * m[1][2] - m[0][2] * m[1][1]) / det;
    out[1][0] = (m[1][2] * m[2][0] - m[1][0] * m[2][2]) / det;
    out[1][1] = (m[0][0] * m[2][2] - m[0][2] * m[2][0]) / det;
    out[1][2] = (m[0][2] * m[1][0] - m[0][0] * m[1][2]) / det;
    out[2][0] = (m[1][0] * m[2][1] - m[1][1] * m[2][0]) / det;
    out[2][1] = (m[0][1] * m[2][0] - m[0][0] * m[2][1]) / det;
    out[2][2] = (m[0][0] * m[1][1] - m[0][1] * m[1][0]) / det;
}

static void multiply3(const double a[3][3], const double b[3][3], double out[3][3])
{
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            out[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j];
}

static void apply3(const double m[3][3], const double v[3], double out[3])
{
    for (int i = 0; i < 3; i++)
        out[i] = m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2];
}

static void exact_matrix(int s, double out[3][3])
{
    const exact_space *d = &exact_spaces[s];
    double P[3][3], W[3], S[3], M[3][3], diagonal[3][3] = {{0, 0, 0}, {0, 0, 0}, {0, 0, 0}};
    for (int i = 0; i < 3; i++) {
        double x = d->primaries[i][0], y = d->primaries[i][1];
        P[0][i] = x / y, P[1][i] = 1, P[2][i] = (1 - x - y) / y;
    }
    W[0] = d->white[0] / d->white[1], W[1] = 1, W[2] = (1 - d->white[0] - d->white[1]) / d->white[1];
    double Pinverse[3][3];
    invert3(P, Pinverse);
    apply3(Pinverse, W, S);
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            M[i][j] = P[i][j] * S[j];
    double coneWhite[3], coneD50[3];
    apply3(exact_bradford, W, coneWhite);
    apply3(exact_bradford, exact_d50, coneD50);
    for (int i = 0; i < 3; i++)
        diagonal[i][i] = coneD50[i] / coneWhite[i];
    double scaled[3][3], adapt[3][3];
    multiply3(diagonal, exact_bradford, scaled);
    multiply3(exact_bradford_inverse, scaled, adapt);
    multiply3(adapt, M, out);
}

static double exact_decode(int s, double v)
{
    const exact_space *d = &exact_spaces[s];
    if (d->curve == 1)
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4);
    return pow(v, d->gamma);
}

static double exact_encode(int s, double v)
{
    const exact_space *d = &exact_spaces[s];
    if (d->curve == 1)
        return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055;
    return pow(v, 1 / d->gamma);
}

static BOOL exact_is_grey(int s)
{
    return s == REVENANT_SPACE_GRAY_GAMMA_2_2 || s == REVENANT_SPACE_LINEAR_GRAY;
}

static void exact_convert(int src, int dst, const double matrices[][3][3], const double inverses[][3][3], const double in[3], double out[3])
{
    double xyz[3], linear[3];
    if (exact_is_grey(src)) {
        double y = exact_decode(src, in[0]);
        for (int i = 0; i < 3; i++)
            xyz[i] = y * exact_d50[i];
    } else {
        for (int c = 0; c < 3; c++)
            linear[c] = exact_decode(src, in[c]);
        apply3(matrices[src], linear, xyz);
    }
    if (exact_is_grey(dst)) {
        double y = fmin(fmax(xyz[1], 0), 1);
        out[0] = exact_encode(dst, y);
        return;
    }
    double target[3];
    apply3(inverses[dst], xyz, target);
    for (int c = 0; c < 3; c++)
        out[c] = exact_encode(dst, fmin(fmax(target[c], 0), 1));
}

static void requantise(const revenant_test_format *f, const double *values, const double *alphas, NSUInteger count, NSUInteger channels,
                       double *out, double *outAlpha)
{
    NSUInteger pixel = f->bpp / 8;
    uint8_t *buffer = calloc(pixel, 1);
    NSUInteger lead = colour_lead(f, channels);
    for (NSUInteger i = 0; i < count; i++) {
        memset(buffer, 0, pixel);
        for (NSUInteger c = 0; c < channels; c++) {
            double v = values[i * channels + c];
            put_value(buffer, f, lead + c, f->premultiplied ? v * alphas[i] : v);
        }
        if (f->alpha)
            put_value(buffer, f, alpha_index(f), alphas[i]);
        for (NSUInteger c = 0; c < channels; c++)
            out[i * channels + c] = value_at(buffer, f, lead + c);
        outAlpha[i] = f->alpha ? value_at(buffer, f, alpha_index(f)) : 1;
    }
    free(buffer);
}

static void decode_input(const revenant_test_format *f, const uint8_t *input, NSUInteger count, NSUInteger channels, double *values, double *alphas)
{
    NSUInteger pixel = f->bpp / 8;
    NSUInteger lead = colour_lead(f, channels);
    for (NSUInteger i = 0; i < count; i++) {
        const uint8_t *p = input + i * pixel;
        alphas[i] = f->alpha ? value_at(p, f, alpha_index(f)) : 1;
        for (NSUInteger c = 0; c < channels; c++) {
            double v = value_at(p, f, lead + c);
            values[i * channels + c] = f->premultiplied && alphas[i] > 0 ? v / alphas[i] : v;
        }
    }
}

static void decode_output(const revenant_test_format *f, const uint8_t *buffer, NSUInteger count, NSUInteger channels, double *values, double *alphas)
{
    NSUInteger pixel = f->bpp / 8;
    NSUInteger lead = colour_lead(f, channels);
    for (NSUInteger i = 0; i < count; i++) {
        const uint8_t *p = buffer + i * pixel;
        alphas[i] = f->alpha ? value_at(p, f, alpha_index(f)) : 1;
        for (NSUInteger c = 0; c < channels; c++)
            values[i * channels + c] = value_at(p, f, lead + c);
    }
}

static NSUInteger worst_pixel;

static double compare_output(const revenant_test_format *f, const uint8_t *ours, const double *expected, const double *expectedAlpha,
                             NSUInteger count, NSUInteger channels, BOOL *skipSet)
{
    NSUInteger pixel = f->bpp / 8;
    NSUInteger components = f->bpp / f->bits;
    NSUInteger lead = colour_lead(f, channels);
    BOOL extra = components > channels;
    double largest = 0;
    for (NSUInteger i = 0; i < count; i++) {
        const uint8_t *p = ours + i * pixel;
        for (NSUInteger k = 0; k < components; k++) {
            double difference;
            if (extra && k == alpha_index(f)) {
                if (f->alpha)
                    difference = fabs(value_at(p, f, k) - expectedAlpha[i]) * 255;
                else {
                    difference = 0;
                    if (word_at(p, f, k) != 0)
                        *skipSet = YES;
                }
            } else {
                difference = fabs(value_at(p, f, k) - expected[i * channels + (k - lead)]) * 255;
            }
            if (difference > largest) {
                largest = difference;
                worst_pixel = i;
            }
        }
    }
    return largest;
}

static void encode_input_colours(const revenant_test_format *f, const int *colours, NSUInteger count, NSUInteger channels, double alpha, uint8_t *out)
{
    encode_grid(f, colours, count, channels, alpha, out);
}

static BOOL convert_ours(revenant_transform *transform, const revenant_test_format *from, const revenant_test_format *to,
                         const uint8_t *input, NSUInteger count, uint8_t *ours)
{
    revenant_pixels sourceLayout, destinationLayout;
    if (!revenant_pixels_describe(from->bits, from->bpp, count * from->bpp / 8, from->info, count, &sourceLayout)
        || !revenant_pixels_describe(to->bits, to->bpp, count * to->bpp / 8, to->info, count, &destinationLayout)) {
        fprintf(stderr, "describe refused %s / %s\n", from->name, to->name);
        return NO;
    }
    return revenant_transform_rows(transform, count, 1, ours, &destinationLayout, input, &sourceLayout);
}

static BOOL convert_apple(CGColorConversionInfoRef apple, const revenant_test_format *from, const revenant_test_format *to,
                          const uint8_t *input, NSUInteger count, uint8_t *reference)
{
    CGColorBufferFormat in = {0, from->info, from->bits, from->bpp, (uint32_t)(count * from->bpp / 8)};
    CGColorBufferFormat out = {0, to->info, to->bits, to->bpp, (uint32_t)(count * to->bpp / 8)};
    return CGColorConversionInfoConvertData(apple, count, 1, reference, out, input, in, NULL);
}

int main(void)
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
        double matrices[REVENANT_SPACE_COUNT][3][3], inverses[REVENANT_SPACE_COUNT][3][3];
        CFStringRef names[REVENANT_SPACE_COUNT] = {kCGColorSpaceSRGB, kCGColorSpaceDisplayP3, kCGColorSpaceAdobeRGB1998, kCGColorSpaceROMMRGB,
                                                   kCGColorSpaceGenericGrayGamma2_2, kCGColorSpaceLinearSRGB, kCGColorSpaceLinearGray,
                                                   kCGColorSpaceITUR_709, kCGColorSpaceITUR_2020};
        for (int s = 0; s < REVENANT_SPACE_COUNT; s++) {
            profileLength[s] = revenant_space_profile(s, profiles[s], sizeof profiles[s]);
            parsed[s] = revenant_profile_parse(profiles[s], profileLength[s]);
            apple[s] = CGColorSpaceCreateWithName(names[s]);
            exact_matrix(s, matrices[s]);
            invert3(matrices[s], inverses[s]);
            printf("%s: profile %zu bytes, parsed %s, Apple %s\n", space_names[s], profileLength[s], parsed[s] ? "yes" : "NO", apple[s] ? "yes" : "NO");
        }

        double formatEngine[format_total], formatApple[format_total], formatAppleExact[format_total];
        for (NSUInteger f = 0; f < format_total; f++)
            formatEngine[f] = formatApple[f] = formatAppleExact[f] = 0;
        double overall = 0, greyOverall = 0, exactOverall = 0;
        int failures = 0, refused = 0;
        BOOL passed = YES;
        BOOL skipSet = NO;
        for (int src = 0; src < REVENANT_SPACE_COUNT; src++)
            for (int dst = 0; dst < REVENANT_SPACE_COUNT; dst++) {
                if (src == dst || !parsed[src] || !parsed[dst] || !apple[src] || !apple[dst])
                    continue;
                NSUInteger srcChannels = revenant_profile_channels(parsed[src]);
                NSUInteger dstChannels = revenant_profile_channels(parsed[dst]);
                const int *colours = srcChannels == 1 ? gray : rgb;
                NSUInteger count = srcChannels == 1 ? 17 : grid;
                NSUInteger inIndex[format_total], outIndex[format_total], inCount = 0, outCount = 0;
                for (NSUInteger f = 0; f < format_total; f++) {
                    if ((formats[f].grey ? 1u : 3u) == srcChannels)
                        inIndex[inCount++] = f;
                    if ((formats[f].grey ? 1u : 3u) == dstChannels)
                        outIndex[outCount++] = f;
                }
                BOOL viaApple = srcChannels == 3 && dstChannels == 3;
                CGColorConversionInfoRef info = NULL;
                if (viaApple) {
                    info = CGColorConversionInfoCreateFromList(NULL, apple[src], kCGColorConversionTransformFromSpace, kCGRenderingIntentDefault,
                                                               apple[dst], kCGColorConversionTransformToSpace, kCGRenderingIntentDefault, NULL);
                    if (!info) {
                        printf("%s -> %s: Apple creates no conversion\n", space_names[src], space_names[dst]);
                        failures++;
                        continue;
                    }
                }
                revenant_transform *transform = revenant_transform_create(parsed[src], parsed[dst]);
                if (!transform) {
                    printf("%s -> %s: no transform\n", space_names[src], space_names[dst]);
                    failures++;
                    continue;
                }
                NSUInteger total = inCount > outCount ? inCount : outCount;
                double pairEngine = 0, pairApple = 0, pairExact = 0;
                const char *pairFormat = "";
                for (NSUInteger i = 0; i < total; i++) {
                    const revenant_test_format *from = &formats[inIndex[i % inCount]];
                    NSUInteger outIdx = outIndex[i % outCount];
                    const revenant_test_format *to = &formats[outIdx];
                    NSUInteger inPixel = from->bpp / 8, outPixel = to->bpp / 8;
                    double alpha = from->alpha ? 200 / 255.0 : 1.0;
                    uint8_t *input = calloc(count, inPixel), *ours = calloc(count, outPixel), *apples = calloc(count, outPixel);
                    double *inValues = calloc(count * srcChannels, sizeof(double)), *inAlphas = calloc(count, sizeof(double));
                    double *ideal = calloc(count * dstChannels, sizeof(double)), *idealAlpha = calloc(count, sizeof(double));
                    double *ideal_q = calloc(count * dstChannels, sizeof(double)), *ideal_qa = calloc(count, sizeof(double));
                    double *appleValues = calloc(count * dstChannels, sizeof(double)), *appleAlphas = calloc(count, sizeof(double));
                    double *apple_q = calloc(count * dstChannels, sizeof(double)), *apple_qa = calloc(count, sizeof(double));
                    encode_input_colours(from, colours, count, srcChannels, alpha, input);
                    decode_input(from, input, count, srcChannels, inValues, inAlphas);
                    BOOL oursOK = convert_ours(transform, from, to, input, count, ours);
                    BOOL appleOK = viaApple ? convert_apple(info, from, to, input, count, apples) : oursOK;
                    if (!oursOK && !appleOK) {
                        refused++;
                    } else if (oursOK != appleOK) {
                        fprintf(stderr, "disagree %s / %s: engine %d, Apple %d\n", from->name, to->name, oursOK, appleOK);
                        failures++;
                    } else {
                        for (NSUInteger p = 0; p < count; p++) {
                            double in3[3] = {0, 0, 0}, out3[3] = {0, 0, 0};
                            for (NSUInteger c = 0; c < srcChannels; c++)
                                in3[c] = inValues[p * srcChannels + c];
                            exact_convert(src, dst, matrices, inverses, in3, out3);
                            for (NSUInteger c = 0; c < dstChannels; c++)
                                ideal[p * dstChannels + c] = out3[c];
                            idealAlpha[p] = inAlphas[p];
                        }
                        requantise(to, ideal, idealAlpha, count, dstChannels, ideal_q, ideal_qa);
                        if (viaApple) {
                            decode_output(to, apples, count, dstChannels, appleValues, appleAlphas);
                        } else {
                            for (NSUInteger p = 0; p < count; p++) {
                                CGFloat components[4] = {0, 0, 0, 0};
                                for (NSUInteger c = 0; c < srcChannels; c++)
                                    components[c] = inValues[p * srcChannels + c];
                                components[srcChannels] = inAlphas[p];
                                CGColorRef colour = CGColorCreate(apple[src], components);
                                CGColorRef matched = colour ? CGColorCreateCopyByMatchingToColorSpace(apple[dst], kCGRenderingIntentDefault, colour, NULL) : NULL;
                                if (!matched) {
                                    failures++;
                                    break;
                                }
                                const CGFloat *out = CGColorGetComponents(matched);
                                for (NSUInteger c = 0; c < dstChannels; c++)
                                    appleValues[p * dstChannels + c] = out[c];
                                appleAlphas[p] = out[dstChannels];
                                CGColorRelease(colour);
                                CGColorRelease(matched);
                            }
                            requantise(to, appleValues, appleAlphas, count, dstChannels, apple_q, apple_qa);
                        }
                        if (viaApple) {
                            memcpy(apple_q, appleValues, count * dstChannels * sizeof(double));
                            memcpy(apple_qa, appleAlphas, count * sizeof(double));
                        }
                        BOOL skipNow = NO;
                        double engineExact = compare_output(to, ours, ideal_q, ideal_qa, count, dstChannels, &skipNow);
                        double appleExact = 0, engineApple = 0;
                        for (NSUInteger p = 0; p < count; p++) {
                            for (NSUInteger c = 0; c < dstChannels; c++) {
                                double d = fabs(apple_q[p * dstChannels + c] - ideal_q[p * dstChannels + c]) * 255;
                                if (d > appleExact)
                                    appleExact = d;
                            }
                        }
                        BOOL none = NO;
                        uint8_t *appleBuffer = apples;
                        if (viaApple) {
                            engineApple = compare_output(to, ours, apple_q, apple_qa, count, dstChannels, &none);
                        } else {
                            engineApple = compare_output(to, ours, apple_q, apple_qa, count, dstChannels, &none);
                        }
                        (void)appleBuffer;
                        if (skipNow || none)
                            skipSet = YES;
                        if (engineExact > formatEngine[outIdx])
                            formatEngine[outIdx] = engineExact;
                        if (appleExact > formatAppleExact[outIdx])
                            formatAppleExact[outIdx] = appleExact;
                        if (engineApple > formatApple[outIdx])
                            formatApple[outIdx] = engineApple;
                        if (engineExact > pairEngine) {
                            pairEngine = engineExact;
                            pairFormat = to->name;
                        }
                        if (engineApple > pairApple)
                            pairApple = engineApple;
                        if (appleExact > pairExact)
                            pairExact = appleExact;
                    }
                    free(input), free(ours), free(apples), free(inValues), free(inAlphas), free(ideal), free(idealAlpha);
                    free(ideal_q), free(ideal_qa), free(appleValues), free(appleAlphas), free(apple_q), free(apple_qa);
                }
                if (info)
                    CFRelease(info);
                revenant_transform_free(transform);
                if (srcChannels == 1 || dstChannels == 1) {
                    if (pairApple > 1.05)
                        passed = NO;
                } else if (pairApple > 2.05) {
                    passed = NO;
                }
                printf("%s -> %s: engine vs exact %.3f (format %s), engine vs Apple %.3f, Apple vs exact %.3f\n", space_names[src], space_names[dst],
                       pairEngine, pairFormat, pairApple, pairExact);
                if (srcChannels == 1 || dstChannels == 1) {
                    if (pairEngine > greyOverall)
                        greyOverall = pairEngine;
                } else {
                    if (pairEngine > overall)
                        overall = pairEngine;
                    if (pairApple > exactOverall)
                        exactOverall = pairApple;
                }
            }
        printf("per format: largest difference of the engine from the exact result, of the engine from Apple, of Apple from the exact result (steps of 255)\n");
        for (NSUInteger f = 0; f < format_total; f++)
            printf("  %-28s %8.3f %8.3f %8.3f\n", formats[f].name, formatEngine[f], formatApple[f], formatAppleExact[f]);
        printf("engine vs exact: RGB %.3f, grey %.3f; engine vs Apple RGB %.3f; refused by both %d; disagreements %d; skipped byte set %s\n", overall, greyOverall,
               exactOverall, refused, failures, skipSet ? "yes" : "no");
        if (!passed || failures || skipSet) {
            printf("FAILED: a pair differs from Apple by more than 2 steps (RGB) or 1 step (grey), or a conversion disagrees\n");
            return 1;
        }
    }
    return 0;
}
