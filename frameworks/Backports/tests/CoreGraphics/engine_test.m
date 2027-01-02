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

static uint32_t bytes_be32(const uint8_t *p)
{
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

static double bytes_s15(const uint8_t *p)
{
    return (int32_t)bytes_be32(p) / 65536.0;
}

static const uint8_t *bytes_tag(const uint8_t *profile, uint32_t signature)
{
    uint32_t count = bytes_be32(profile + 128);
    for (uint32_t i = 0; i < count; i++) {
        const uint8_t *entry = profile + 132 + 12 * i;
        if (bytes_be32(entry) == signature)
            return profile + bytes_be32(entry + 4);
    }
    return NULL;
}

typedef struct {
    int para;
    double g, a, b, c, d;
    uint32_t n;
    double table[4096];
} bytes_curve;

static void bytes_read_curve(const uint8_t *profile, uint32_t signature, bytes_curve *curve)
{
    const uint8_t *t = bytes_tag(profile, signature);
    memset(curve, 0, sizeof *curve);
    if (memcmp(t, "para", 4) == 0) {
        curve->para = 1;
        curve->g = bytes_s15(t + 12), curve->a = bytes_s15(t + 16), curve->b = bytes_s15(t + 20);
        curve->c = bytes_s15(t + 24), curve->d = bytes_s15(t + 28);
        return;
    }
    curve->n = bytes_be32(t + 8);
    for (uint32_t i = 0; i < curve->n; i++)
        curve->table[i] = (t[12 + 2 * i] << 8 | t[13 + 2 * i]) / 65535.0;
}

static double bytes_decode(const bytes_curve *c, double x)
{
    if (c->para) {
        if (x >= c->d)
            return pow(c->a * x + c->b, c->g);
        return c->c * x;
    }
    if (c->n == 0)
        return x;
    double position = x * (c->n - 1);
    if (position <= 0)
        return c->table[0];
    if (position >= c->n - 1)
        return c->table[c->n - 1];
    uint32_t i = (uint32_t)position;
    double f = position - i;
    return c->table[i] + f * (c->table[i + 1] - c->table[i]);
}

static double bytes_encode(const bytes_curve *c, double y)
{
    if (c->para && c->d > 0 && y >= c->c * c->d)
        return (pow(y, 1 / c->g) - c->b) / c->a;
    if (c->para && c->d > 0)
        return y / c->c;
    double lo = 0, hi = 1;
    for (int k = 0; k < 80; k++) {
        double mid = (lo + hi) / 2;
        if (bytes_decode(c, mid) < y)
            lo = mid;
        else
            hi = mid;
    }
    return (lo + hi) / 2;
}

typedef struct {
    int channels;
    double m[3][3], minv[3][3], white[3];
    bytes_curve curve[3];
} bytes_space;

static void bytes_invert3(const double m[3][3], double out[3][3])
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

static void bytes_space_make(const uint8_t *profile, bytes_space *space)
{
    if (bytes_tag(profile, 0x7258595Au)) {
        space->channels = 3;
        const uint8_t *r = bytes_tag(profile, 0x7258595Au), *g = bytes_tag(profile, 0x6758595Au), *b = bytes_tag(profile, 0x6258595Au);
        for (int i = 0; i < 3; i++)
            space->m[i][0] = bytes_s15(r + 8 + 4 * i), space->m[i][1] = bytes_s15(g + 8 + 4 * i), space->m[i][2] = bytes_s15(b + 8 + 4 * i);
        bytes_invert3(space->m, space->minv);
        bytes_read_curve(profile, 0x72545243u, &space->curve[0]);
        bytes_read_curve(profile, 0x67545243u, &space->curve[1]);
        bytes_read_curve(profile, 0x62545243u, &space->curve[2]);
    } else {
        space->channels = 1;
        bytes_read_curve(profile, 0x6B545243u, &space->curve[0]);
    }
    const uint8_t *w = bytes_tag(profile, 0x77747074u);
    for (int i = 0; i < 3; i++)
        space->white[i] = w ? bytes_s15(w + 8 + 4 * i) : 0;
}

#define DARK_LINEAR 2.5e-5

static double bytes_floor(void)
{
    return 0.5 / 65535.0;
}

static BOOL exact_convert(const bytes_space *src, const bytes_space *dst, const double in[3], double out[3])
{
    BOOL dark = NO;
    double xyz[3], linear[3];
    if (src->channels == 1) {
        double y = bytes_decode(&src->curve[0], in[0]);
        for (int i = 0; i < 3; i++)
            xyz[i] = y * src->white[i];
    } else {
        for (int c = 0; c < 3; c++)
            linear[c] = bytes_decode(&src->curve[c], in[c]);
        for (int i = 0; i < 3; i++)
            xyz[i] = src->m[i][0] * linear[0] + src->m[i][1] * linear[1] + src->m[i][2] * linear[2];
    }
    if (dst->channels == 1) {
        double y = xyz[1] < 0 ? 0 : xyz[1] > 1 ? 1 : xyz[1];
        dark = xyz[1] > 0 && xyz[1] < DARK_LINEAR;
        out[0] = y < bytes_floor() ? 0 : bytes_encode(&dst->curve[0], y);
        return dark;
    }
    double target[3];
    for (int i = 0; i < 3; i++)
        target[i] = dst->minv[i][0] * xyz[0] + dst->minv[i][1] * xyz[1] + dst->minv[i][2] * xyz[2];
    for (int c = 0; c < 3; c++) {
        double y = target[c] < 0 ? 0 : target[c] > 1 ? 1 : target[c];
        dark = dark || (target[c] > 0 && target[c] < DARK_LINEAR);
        out[c] = y < bytes_floor() ? 0 : bytes_encode(&dst->curve[c], y);
    }
    return dark;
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
                if (isnan(expected[i * channels + (k - lead)]))
                    continue;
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

static revenant_profile *fast_profile(int space)
{
    uint8_t *bytes = malloc(8192);
    size_t length = revenant_space_profile(space, bytes, 8192);
    revenant_profile *profile = revenant_profile_parse(bytes, length);
    free(bytes);
    return profile;
}

static NSUInteger fast_disagreements(const revenant_test_format *f8, const revenant_test_format *f16, const uint8_t *eight, const uint8_t *wide,
                                     NSUInteger count, int *worst)
{
    NSUInteger bad = 0, components = f8->bpp / f8->bits, alpha = alpha_index(f8);
    for (NSUInteger p = 0; p < count; p++) {
        const uint8_t *a = eight + p * f8->bpp / 8, *b = wide + p * f16->bpp / 8;
        for (NSUInteger k = 0; k < components; k++) {
            int w8 = (int)word_at(a, f8, k), expected = ((int)word_at(b, f16, k) + 128) / 257;
            int diff = abs(w8 - expected);
            if (diff > *worst)
                *worst = diff;
            if (diff > (k == alpha ? 0 : 1))
                bad++;
        }
    }
    return bad;
}

static NSUInteger fast_against_general_from(const revenant_test_format *from)
{
    static const revenant_test_format eightOut[] = {
        {"8 RGBA", 8, 32, kCGImageAlphaLast, NO, YES, NO},
        {"8 XRGB", 8, 32, kCGImageAlphaNoneSkipFirst, NO, NO, NO},
        {"8 BGRA", 8, 32, kCGImageAlphaFirst | kCGBitmapByteOrder32Little, NO, YES, NO},
        {"8 RGBA premultiplied", 8, 32, kCGImageAlphaPremultipliedLast, YES, YES, NO},
        {"8 ARGB", 8, 32, kCGImageAlphaFirst, NO, YES, NO},
    };
    static const revenant_test_format wideOut[] = {
        {"16 RGBA", 16, 64, kCGImageAlphaLast | kCGBitmapByteOrder16Big, NO, YES, NO},
        {"16 XRGB", 16, 64, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder16Big, NO, NO, NO},
        {"16 ARGB", 16, 64, kCGImageAlphaFirst | kCGBitmapByteOrder16Big, NO, YES, NO},
        {"16 RGBA premultiplied", 16, 64, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder16Big, YES, YES, NO},
        {"16 ARGB", 16, 64, kCGImageAlphaFirst | kCGBitmapByteOrder16Big, NO, YES, NO},
    };
    static const int pairs[][2] = {{REVENANT_SPACE_SRGB, REVENANT_SPACE_DISPLAY_P3}, {REVENANT_SPACE_DISPLAY_P3, REVENANT_SPACE_SRGB},
                                   {REVENANT_SPACE_ROMM_RGB, REVENANT_SPACE_ADOBE_RGB}, {REVENANT_SPACE_ADOBE_RGB, REVENANT_SPACE_SRGB},
                                   {REVENANT_SPACE_SRGB, REVENANT_SPACE_ROMM_RGB}, {REVENANT_SPACE_SRGB, REVENANT_SPACE_LINEAR_SRGB},
                                   {REVENANT_SPACE_LINEAR_SRGB, REVENANT_SPACE_SRGB}, {REVENANT_SPACE_ITU_R_2020, REVENANT_SPACE_SRGB}};
    NSUInteger grid = 17 * 17 * 17, random = 20000, count = grid + random, bad = 0;
    uint8_t *input = malloc(count * 4);
    NSUInteger n = 0;
    for (int r = 0; r < 17; r++)
        for (int g = 0; g < 17; g++)
            for (int b = 0; b < 17; b++, n++) {
                input[n * 4] = (uint8_t)levels[r];
                input[n * 4 + 1] = (uint8_t)levels[g];
                input[n * 4 + 2] = (uint8_t)levels[b];
                input[n * 4 + 3] = (uint8_t)levels[(r + g + b) % 17];
            }
    srand(20260102);
    for (NSUInteger i = grid; i < count; i++)
        for (int k = 0; k < 4; k++)
            input[i * 4 + k] = (uint8_t)(rand() & 255);
    for (size_t pair = 0; pair < sizeof pairs / sizeof pairs[0]; pair++) {
        revenant_profile *source = fast_profile(pairs[pair][0]), *destination = fast_profile(pairs[pair][1]);
        revenant_transform *transform = revenant_transform_create(source, destination);
        if (!transform) {
            printf("fast path: no transform for %s to %s\n", space_names[pairs[pair][0]], space_names[pairs[pair][1]]);
            bad++;
            continue;
        }
        for (size_t out = 0; out < sizeof eightOut / sizeof eightOut[0]; out++) {
            uint8_t *eight = malloc(count * eightOut[out].bpp / 8), *wide = malloc(count * wideOut[out].bpp / 8);
            BOOL fast = convert_ours(transform, from, &eightOut[out], input, count, eight);
            BOOL general = convert_ours(transform, from, &wideOut[out], input, count, wide);
            int worst = 0;
            NSUInteger disagree = fast && general ? fast_disagreements(&eightOut[out], &wideOut[out], eight, wide, count, &worst) : count;
            printf("fast path %-12s to %-12s %-22s worst difference %d step, disagreements %lu\n", space_names[pairs[pair][0]],
                   space_names[pairs[pair][1]], eightOut[out].name, worst, (unsigned long)disagree);
            bad += disagree;
            uint8_t *same = malloc(count * 4);
            memcpy(same, input, count * 4);
            if (!convert_ours(transform, from, &eightOut[out], same, count, same) || memcmp(same, eight, count * 4)) {
                printf("fast path: converting %s to %s in place gives other pixels\n", from->name, eightOut[out].name);
                bad++;
            }
            free(same);
            free(eight);
            free(wide);
        }
        revenant_transform_free(transform);
        revenant_profile_free(source);
        revenant_profile_free(destination);
    }
    free(input);
    return bad;
}

static NSUInteger fast_against_general(void)
{
    static const revenant_test_format plain = {"8 RGBA", 8, 32, kCGImageAlphaLast, NO, YES, NO};
    static const revenant_test_format premultiplied = {"8 RGBA premultiplied", 8, 32, kCGImageAlphaPremultipliedLast, YES, YES, NO};
    return fast_against_general_from(&plain) + fast_against_general_from(&premultiplied);
}

int main(void)
{
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        NSUInteger fastBad = fast_against_general();
        if (fastBad) {
            printf("FAILED: the 8-bit path differs from the general path by more than one step, or alpha differs (%lu pixels)\n", (unsigned long)fastBad);
            return 1;
        }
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
        bytes_space spaces[REVENANT_SPACE_COUNT];
        CFStringRef names[REVENANT_SPACE_COUNT] = {kCGColorSpaceSRGB, kCGColorSpaceDisplayP3, kCGColorSpaceAdobeRGB1998, kCGColorSpaceROMMRGB,
                                                   kCGColorSpaceGenericGrayGamma2_2, kCGColorSpaceLinearSRGB, kCGColorSpaceLinearGray,
                                                   kCGColorSpaceITUR_709, kCGColorSpaceITUR_2020};
        for (int s = 0; s < REVENANT_SPACE_COUNT; s++) {
            profileLength[s] = revenant_space_profile(s, profiles[s], sizeof profiles[s]);
            parsed[s] = revenant_profile_parse(profiles[s], profileLength[s]);
            apple[s] = CGColorSpaceCreateWithName(names[s]);
            bytes_space_make(profiles[s], &spaces[s]);
            printf("%s: profile %zu bytes, parsed %s, Apple %s\n", space_names[s], profileLength[s], parsed[s] ? "yes" : "NO", apple[s] ? "yes" : "NO");
        }

        double formatEngine[format_total], formatApple[format_total], formatAppleExact[format_total];
        for (NSUInteger f = 0; f < format_total; f++)
            formatEngine[f] = formatApple[f] = formatAppleExact[f] = 0;
        double overall = 0, greyOverall = 0, exactOverall = 0;
        long darkPixels = 0;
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
                            BOOL dark = exact_convert(&spaces[src], &spaces[dst], in3, out3);
                            if (dark)
                                darkPixels++;
                            for (NSUInteger c = 0; c < dstChannels; c++)
                                ideal[p * dstChannels + c] = dark ? NAN : out3[c];
                            idealAlpha[p] = inAlphas[p];
                        }
                        for (NSUInteger p = 0; p < count; p++) {
                            for (NSUInteger c = 0; c < dstChannels; c++)
                                ideal_q[p * dstChannels + c] = to->premultiplied ? ideal[p * dstChannels + c] * idealAlpha[p] : ideal[p * dstChannels + c];
                            ideal_qa[p] = to->alpha ? idealAlpha[p] : 1;
                        }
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
                        for (NSUInteger p = 0; p < count; p++)
                            if (isnan(ideal[p * dstChannels])) {
                                for (NSUInteger c = 0; c < dstChannels; c++)
                                    apple_q[p * dstChannels + c] = NAN;
                            }
                        BOOL skipNow = NO;
                        double engineExact = compare_output(to, ours, ideal_q, ideal_qa, count, dstChannels, &skipNow);
                        double exactLimit = to->bits == 8 && !(to->info & kCGBitmapFloatComponents) ? 0.51 : (to->bits == 16 && (to->info & kCGBitmapFloatComponents)) ? 0.07 : 0.02;
                        if (engineExact > exactLimit)
                            passed = NO;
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
        printf("pixels whose linear value is below %.1e, outside the exact comparison: %ld\n", DARK_LINEAR, darkPixels);
        printf("pixels with a linear value below %.1e, outside the exact comparison: %ld\n", DARK_LINEAR, darkPixels);
        printf("engine vs exact: RGB %.3f, grey %.3f; engine vs Apple RGB %.3f; refused by both %d; disagreements %d; skipped byte set %s\n", overall, greyOverall,
               exactOverall, refused, failures, skipSet ? "yes" : "no");
        if (!passed || failures || skipSet) {
            printf("FAILED: a pair differs from Apple by more than 2 steps (RGB) or 1 step (grey), or a conversion disagrees\n");
            return 1;
        }
    }
    return 0;
}
