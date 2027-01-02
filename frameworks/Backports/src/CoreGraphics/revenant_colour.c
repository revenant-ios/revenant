#include "revenant_colour.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

#define REVENANT_LUT 2048
#define REVENANT_TABLE 1024
#define REVENANT_RESOLUTION (0.5 / 65535.0)
#define REVENANT_OCTAVES 20
#define REVENANT_STEPS 128
#define REVENANT_ENCODE (REVENANT_OCTAVES * REVENANT_STEPS)

#define TAG_RXYZ 0x7258595Au
#define TAG_GXYZ 0x6758595Au
#define TAG_BXYZ 0x6258595Au
#define TAG_RTRC 0x72545243u
#define TAG_GTRC 0x67545243u
#define TAG_BTRC 0x62545243u
#define TAG_KTRC 0x6B545243u
#define TAG_A2B0 0x41324230u
#define TAG_B2A0 0x42324130u
#define TYPE_XYZ 0x58595A20u
#define TYPE_CURV 0x63757276u
#define TYPE_PARA 0x70617261u
#define SPACE_RGB 0x52474220u
#define SPACE_GRAY 0x47524159u
#define SPACE_XYZ 0x58595A20u

#define CG_ALPHA_MASK 0x1Fu
#define CG_ALPHA_NONE 0u
#define CG_ALPHA_PREMULTIPLIED_LAST 1u
#define CG_ALPHA_PREMULTIPLIED_FIRST 2u
#define CG_ALPHA_LAST 3u
#define CG_ALPHA_FIRST 4u
#define CG_ALPHA_NONE_SKIP_LAST 5u
#define CG_ALPHA_NONE_SKIP_FIRST 6u
#define CG_ALPHA_ONLY 7u
#define CG_FLOAT_COMPONENTS 0x100u
#define CG_BYTE_ORDER_MASK 0x7000u
#define CG_BYTE_ORDER_16_LITTLE 0x1000u
#define CG_BYTE_ORDER_32_LITTLE 0x2000u
#define CG_BYTE_ORDER_16_BIG 0x3000u
#define CG_BYTE_ORDER_32_BIG 0x4000u

typedef struct {
    int kind;
    int para;
    double p[7];
    uint32_t count;
    const uint8_t *table;
} revenant_curve_description;

typedef struct {
    float forward[REVENANT_LUT];
    float inverse[REVENANT_LUT];
    uint32_t samples;
    float table[REVENANT_TABLE];
    int kind;
    int para;
    double p[7];
} revenant_curve;

struct revenant_profile {
    int channels;
    double colorants[3][3];
    double white[3];
    revenant_curve *curves;
};

struct revenant_transform {
    int source_channels;
    int destination_channels;
    revenant_curve source[3];
    revenant_curve destination[3];
    float source8[3][256];
    double matrix[3][3];
    float matrix32[3][3];
    uint16_t encode[3][REVENANT_ENCODE + 1];
    float forward[3][REVENANT_ENCODE + 1];
};

static uint32_t read_u32(const uint8_t *p)
{
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | (uint32_t)p[3];
}

static uint16_t read_u16(const uint8_t *p)
{
    return (uint16_t)(p[0] << 8 | p[1]);
}

static double read_s15(const uint8_t *p)
{
    return (double)(int32_t)read_u32(p) / 65536.0;
}

static bool finite_value(double value)
{
    return isfinite(value) != 0;
}

static bool find_tag(const uint8_t *bytes, size_t length, uint32_t signature, size_t *offset, size_t *size)
{
    if (length < 132)
        return false;
    uint32_t count = read_u32(bytes + 128);
    if (count > 512 || 132 + (size_t)count * 12 > length)
        return false;
    for (uint32_t i = 0; i < count; i++) {
        const uint8_t *entry = bytes + 132 + (size_t)i * 12;
        if (read_u32(entry) != signature)
            continue;
        size_t start = read_u32(entry + 4);
        size_t extent = read_u32(entry + 8);
        if (start > length || extent < 8 || extent > length - start)
            return false;
        *offset = start;
        *size = extent;
        return true;
    }
    return false;
}

static bool read_xyz(const uint8_t *bytes, size_t length, uint32_t signature, double out[3])
{
    size_t offset, size;
    if (!find_tag(bytes, length, signature, &offset, &size))
        return false;
    const uint8_t *tag = bytes + offset;
    if (size < 20 || read_u32(tag) != TYPE_XYZ)
        return false;
    for (int i = 0; i < 3; i++) {
        out[i] = read_s15(tag + 8 + 4 * i);
        if (!finite_value(out[i]))
            return false;
    }
    return true;
}

static bool read_curve(const uint8_t *bytes, size_t length, uint32_t signature, revenant_curve_description *curve)
{
    size_t offset, size;
    if (!find_tag(bytes, length, signature, &offset, &size))
        return false;
    const uint8_t *tag = bytes + offset;
    memset(curve, 0, sizeof *curve);
    if (size < 12)
        return false;
    if (read_u32(tag) == TYPE_CURV) {
        uint32_t count = read_u32(tag + 8);
        if (count > 65536 || (size_t)count * 2 > size - 12)
            return false;
        if (count == 1 && size < 14)
            return false;
        curve->count = count;
        if (count == 0) {
            curve->kind = 0;
        } else if (count == 1) {
            curve->kind = 1;
            curve->para = 0;
            curve->p[0] = read_u16(tag + 12) / 256.0;
        } else {
            curve->kind = 2;
            curve->table = tag + 12;
        }
        return true;
    }
    if (read_u32(tag) == TYPE_PARA) {
        static const unsigned parameters[5] = {1, 3, 4, 5, 7};
        uint16_t function = read_u16(tag + 8);
        if (function > 4 || size < 12 + 4 * (size_t)parameters[function])
            return false;
        curve->kind = 1;
        curve->para = function;
        for (unsigned i = 0; i < parameters[function]; i++) {
            curve->p[i] = read_s15(tag + 12 + 4 * i);
            if (!finite_value(curve->p[i]))
                return false;
        }
        return true;
    }
    return false;
}

static double evaluate(const revenant_curve_description *curve, double x)
{
    if (curve->kind == 0)
        return x;
    if (curve->kind == 2) {
        double position = x * (curve->count - 1);
        if (position <= 0)
            return read_u16(curve->table) / 65535.0;
        if (position >= curve->count - 1)
            return read_u16(curve->table + 2 * (curve->count - 1)) / 65535.0;
        size_t index = (size_t)position;
        double fraction = position - index;
        double low = read_u16(curve->table + 2 * index);
        double high = read_u16(curve->table + 2 * (index + 1));
        return (low + fraction * (high - low)) / 65535.0;
    }
    const double *p = curve->p;
    double base;
    switch (curve->para) {
    case 0:
        return pow(x < 0 ? 0 : x, p[0]);
    case 1:
        if (x < -p[2] / p[1])
            return 0;
        base = p[1] * x + p[2];
        return pow(base < 0 ? 0 : base, p[0]);
    case 2:
        if (x < -p[2] / p[1])
            return p[3];
        base = p[1] * x + p[2];
        return pow(base < 0 ? 0 : base, p[0]) + p[3];
    case 3:
        if (x < p[4]) {
            return p[3] * x;
        }
        base = p[1] * x + p[2];
        return pow(base < 0 ? 0 : base, p[0]);
    default:
        if (x < p[4])
            return p[3] * x + p[6];
        base = p[1] * x + p[2];
        return pow(base < 0 ? 0 : base, p[0]) + p[5];
    }
}

static double curve_value(const revenant_curve *curve, double x)
{
    if (curve->samples > 0) {
        if (x <= 0)
            return curve->table[0];
        if (x >= 1)
            return curve->table[curve->samples - 1];
        double position = x * (curve->samples - 1);
        uint32_t index = (uint32_t)position;
        double fraction = position - index;
        return curve->table[index] + fraction * (curve->table[index + 1] - curve->table[index]);
    }
    revenant_curve_description description;
    memset(&description, 0, sizeof description);
    description.kind = curve->kind;
    description.para = curve->para;
    memcpy(description.p, curve->p, sizeof description.p);
    return evaluate(&description, x);
}

static float forward_exact(const revenant_curve *curve, float x)
{
    if (curve->samples == 0 && curve->kind == 0)
        return x;
    double y = curve_value(curve, x);
    return (float)(y < 0 ? 0 : y > 1 ? 1 : y);
}

static double curve_inverse(const revenant_curve *curve, double y)
{
    if (y < REVENANT_RESOLUTION)
        return 0;
    if (curve->kind == 0 && curve->samples == 0)
        return y;
    if (curve->samples == 0 && curve->kind == 1 && curve->para == 0 && curve->p[0] > 0)
        return pow(y, 1 / curve->p[0]);
    if (curve->samples == 0 && curve->kind == 1 && curve->para == 3 && curve->p[1] > 0 && curve->p[3] > 0) {
        if (y < curve->p[3] * curve->p[4])
            return y / curve->p[3];
        return (pow(y, 1 / curve->p[0]) - curve->p[2]) / curve->p[1];
    }
    double lo = 0, hi = 1;
    for (int k = 0; k < 60; k++) {
        double mid = (lo + hi) / 2;
        if (curve_value(curve, mid) < y)
            lo = mid;
        else
            hi = mid;
    }
    return (lo + hi) / 2;
}

static bool build_curve(const revenant_curve_description *description, revenant_curve *curve)
{
    curve->samples = 0;
    curve->kind = description->kind;
    curve->para = description->para;
    memcpy(curve->p, description->p, sizeof curve->p);
    if (description->kind == 2) {
        curve->samples = description->count <= REVENANT_TABLE ? description->count : REVENANT_TABLE;
        for (uint32_t i = 0; i < curve->samples; i++) {
            if (description->count <= REVENANT_TABLE)
                curve->table[i] = (float)(read_u16(description->table + 2 * i) / 65535.0);
            else
                curve->table[i] = (float)evaluate(description, (double)i / (curve->samples - 1));
        }
    }
    for (int i = 0; i < REVENANT_LUT; i++) {
        double x = (double)i / (REVENANT_LUT - 1);
        double y = evaluate(description, x);
        if (!finite_value(y))
            return false;
        if (y < 0)
            y = 0;
        if (y > 1)
            y = 1;
        if (i > 0 && y + 1e-6 < curve->forward[i - 1])
            return false;
        curve->forward[i] = (float)y;
    }
    if (curve->samples > 0 || curve->kind != 2) {
        for (int j = 0; j < REVENANT_LUT; j++) {
            double root = (double)j / (REVENANT_LUT - 1);
            double x = curve_inverse(curve, root * root * root * root);
            curve->inverse[j] = (float)(x < 0 ? 0 : x > 1 ? 1 : x);
        }
        return true;
    }
    int index = 0;
    for (int j = 0; j < REVENANT_LUT; j++) {
        double root = (double)j / (REVENANT_LUT - 1);
        double target = root * root * root * root;
        while (index < REVENANT_LUT - 2 && curve->forward[index + 1] < target)
            index++;
        double low = curve->forward[index], high = curve->forward[index + 1];
        double x = index;
        if (high > low)
            x = index + (target - low) / (high - low);
        if (x < 0)
            x = 0;
        if (x > REVENANT_LUT - 1)
            x = REVENANT_LUT - 1;
        curve->inverse[j] = (float)(x / (REVENANT_LUT - 1));
    }
    return true;
}

static float forward_value(const revenant_curve *curve, float x)
{
    if (x <= 0)
        return curve->forward[0];
    if (x >= 1)
        return curve->forward[REVENANT_LUT - 1];
    float position = x * (REVENANT_LUT - 1);
    int index = (int)position;
    float fraction = position - index;
    return curve->forward[index] + fraction * (curve->forward[index + 1] - curve->forward[index]);
}

static float inverse_value(const revenant_curve *curve, float y)
{
    if (y <= 0)
        return curve->inverse[0];
    if (y >= 1)
        return curve->inverse[REVENANT_LUT - 1];
    float position = sqrtf(sqrtf(y)) * (REVENANT_LUT - 1);
    int index = (int)position;
    float fraction = position - index;
    return curve->inverse[index] + fraction * (curve->inverse[index + 1] - curve->inverse[index]);
}

static bool invert_matrix(const double m[3][3], double out[3][3])
{
    double determinant = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
        - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
        + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
    if (!finite_value(determinant) || fabs(determinant) < 1e-12)
        return false;
    double inverse = 1.0 / determinant;
    out[0][0] = (m[1][1] * m[2][2] - m[1][2] * m[2][1]) * inverse;
    out[0][1] = (m[0][2] * m[2][1] - m[0][1] * m[2][2]) * inverse;
    out[0][2] = (m[0][1] * m[1][2] - m[0][2] * m[1][1]) * inverse;
    out[1][0] = (m[1][2] * m[2][0] - m[1][0] * m[2][2]) * inverse;
    out[1][1] = (m[0][0] * m[2][2] - m[0][2] * m[2][0]) * inverse;
    out[1][2] = (m[0][2] * m[1][0] - m[0][0] * m[1][2]) * inverse;
    out[2][0] = (m[1][0] * m[2][1] - m[1][1] * m[2][0]) * inverse;
    out[2][1] = (m[0][1] * m[2][0] - m[0][0] * m[2][1]) * inverse;
    out[2][2] = (m[0][0] * m[1][1] - m[0][1] * m[1][0]) * inverse;
    return true;
}

static void multiply_matrix(const double a[3][3], const double b[3][3], double out[3][3])
{
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            out[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j];
}

revenant_profile *revenant_profile_parse(const uint8_t *bytes, size_t length)
{
    if (!bytes || length < 132)
        return NULL;
    size_t declared = read_u32(bytes);
    if (declared < 132 || declared > length)
        return NULL;
    length = declared;
    uint32_t colour = read_u32(bytes + 16);
    uint32_t connection = read_u32(bytes + 20);
    uint32_t profileClass = read_u32(bytes + 12);
    if (connection != SPACE_XYZ || profileClass == 0x6C696E6Bu || profileClass == 0x61627374u)
        return NULL;
    size_t offset, size;
    if (find_tag(bytes, length, TAG_A2B0, &offset, &size) || find_tag(bytes, length, TAG_B2A0, &offset, &size))
        return NULL;
    revenant_profile *profile = calloc(1, sizeof *profile);
    if (!profile)
        return NULL;
    profile->curves = calloc(3, sizeof(revenant_curve));
    if (!profile->curves) {
        free(profile);
        return NULL;
    }
    revenant_curve_description description;
    if (colour == SPACE_RGB) {
        profile->channels = 3;
        uint32_t colorantTags[3] = {TAG_RXYZ, TAG_GXYZ, TAG_BXYZ};
        uint32_t curveTags[3] = {TAG_RTRC, TAG_GTRC, TAG_BTRC};
        for (int c = 0; c < 3; c++) {
            double xyz[3];
            if (!read_xyz(bytes, length, colorantTags[c], xyz))
                goto fail;
            for (int i = 0; i < 3; i++)
                profile->colorants[i][c] = xyz[i];
            if (!read_curve(bytes, length, curveTags[c], &description) || !build_curve(&description, &profile->curves[c]))
                goto fail;
        }
    } else if (colour == SPACE_GRAY) {
        profile->channels = 1;
        if (!read_curve(bytes, length, TAG_KTRC, &description) || !build_curve(&description, &profile->curves[0]))
            goto fail;
        profile->white[0] = 0.9642;
        profile->white[1] = 1.0;
        profile->white[2] = 0.8249;
    } else {
        goto fail;
    }
    return profile;
fail:
    revenant_profile_free(profile);
    return NULL;
}

void revenant_profile_free(revenant_profile *profile)
{
    if (!profile)
        return;
    free(profile->curves);
    free(profile);
}

int revenant_profile_channels(const revenant_profile *profile)
{
    return profile ? profile->channels : 0;
}

static void source_matrix(const revenant_profile *profile, double out[3][3])
{
    if (profile->channels == 3) {
        memcpy(out, profile->colorants, sizeof(double) * 9);
        return;
    }
    memset(out, 0, sizeof(double) * 9);
    for (int i = 0; i < 3; i++)
        out[i][0] = profile->white[i];
}

static void destination_matrix_inverse(const revenant_profile *profile, double out[3][3], bool *ok)
{
    if (profile->channels == 3) {
        *ok = invert_matrix(profile->colorants, out);
        return;
    }
    memset(out, 0, sizeof(double) * 9);
    out[0][1] = 1;
    *ok = true;
}

revenant_transform *revenant_transform_create(const revenant_profile *source, const revenant_profile *destination)
{
    if (!source || !destination)
        return NULL;
    revenant_transform *transform = calloc(1, sizeof *transform);
    if (!transform)
        return NULL;
    bool ok = true;
    double src[3][3], dst[3][3];
    source_matrix(source, src);
    destination_matrix_inverse(destination, dst, &ok);
    if (!ok) {
        free(transform);
        return NULL;
    }
    multiply_matrix(dst, src, transform->matrix);
    transform->source_channels = source->channels;
    transform->destination_channels = destination->channels;
    for (int c = 0; c < source->channels; c++)
        transform->source[c] = source->curves[c];
    for (int c = 0; c < destination->channels; c++)
        transform->destination[c] = destination->curves[c];
    for (int c = 0; c < transform->source_channels; c++)
        for (int i = 0; i < 256; i++)
            transform->source8[c][i] = forward_exact(&transform->source[c], (float)i / 255.0f);
    for (int i = 0; i < 3; i++)
        for (int c = 0; c < 3; c++)
            transform->matrix32[i][c] = (float)transform->matrix[i][c];
    if (transform->source_channels == 3 && transform->destination_channels == 3)
        for (int c = 0; c < 3; c++)
            for (int i = 0; i <= REVENANT_ENCODE; i++) {
                double linear = i == REVENANT_ENCODE ? 1.0 : ldexp(1 + (i % REVENANT_STEPS) / (double)REVENANT_STEPS, i / REVENANT_STEPS - REVENANT_OCTAVES);
                float encoded = inverse_value(&transform->destination[c], (float)linear);
                transform->encode[c][i] = (uint16_t)(encoded * 65535.0f + 0.5f);
                transform->forward[c][i] = forward_exact(&transform->source[c], (float)linear);
            }
    return transform;
}

void revenant_transform_free(revenant_transform *transform)
{
    free(transform);
}

int revenant_transform_channels(const revenant_transform *transform, bool destination)
{
    if (!transform)
        return 0;
    return destination ? transform->destination_channels : transform->source_channels;
}

bool revenant_pixels_describe(unsigned bits_per_component, unsigned bits_per_pixel, size_t bytes_per_row, uint32_t bitmap_info,
                              size_t width, revenant_pixels *layout)
{
    uint32_t alpha = bitmap_info & CG_ALPHA_MASK;
    if (alpha == CG_ALPHA_ONLY || alpha > CG_ALPHA_NONE_SKIP_FIRST)
        return false;
    bool floating = (bitmap_info & CG_FLOAT_COMPONENTS) != 0;
    if (bits_per_component == 8 && !floating) {
    } else if (bits_per_component == 16 && !floating) {
    } else if (bits_per_component == 16 && floating) {
    } else if (bits_per_component == 32 && floating) {
    } else {
        return false;
    }
    if (bits_per_pixel == 0 || bits_per_pixel % 8 != 0 || bits_per_pixel % bits_per_component != 0)
        return false;
    size_t pixel_bytes = bits_per_pixel / 8;
    size_t components = bits_per_pixel / bits_per_component;
    if (width > SIZE_MAX / pixel_bytes || bytes_per_row < width * pixel_bytes)
        return false;
    bool has_alpha = alpha == CG_ALPHA_PREMULTIPLIED_LAST || alpha == CG_ALPHA_PREMULTIPLIED_FIRST || alpha == CG_ALPHA_LAST || alpha == CG_ALPHA_FIRST;
    bool skip = alpha == CG_ALPHA_NONE_SKIP_LAST || alpha == CG_ALPHA_NONE_SKIP_FIRST;
    size_t extra = (has_alpha || skip) ? 1 : 0;
    if (components <= extra)
        return false;
    uint32_t order = bitmap_info & CG_BYTE_ORDER_MASK;
    if ((order == CG_BYTE_ORDER_16_LITTLE || order == CG_BYTE_ORDER_16_BIG) && bits_per_component != 16)
        return false;
    if ((order == CG_BYTE_ORDER_32_LITTLE || order == CG_BYTE_ORDER_32_BIG) && bits_per_component == 16)
        return false;
    if (order == 0 && bits_per_component != 8)
        return false;
    size_t group = order == CG_BYTE_ORDER_16_LITTLE ? 2 : order == CG_BYTE_ORDER_32_LITTLE ? 4 : 1;
    if (pixel_bytes % group != 0)
        group = pixel_bytes;
    size_t unit = bits_per_component / 8;
    layout->components = components;
    layout->colour = components - extra;
    layout->has_alpha = has_alpha;
    layout->alpha_first = alpha == CG_ALPHA_FIRST || alpha == CG_ALPHA_PREMULTIPLIED_FIRST || alpha == CG_ALPHA_NONE_SKIP_FIRST;
    layout->premultiplied = alpha == CG_ALPHA_PREMULTIPLIED_LAST || alpha == CG_ALPHA_PREMULTIPLIED_FIRST;
    layout->skip = skip;
    layout->floating = floating;
    layout->bits = bits_per_component;
    for (size_t k = 0; k < components; k++)
        for (size_t b = 0; b < unit; b++) {
            size_t logical = k * unit + b;
            layout->offset[k][b] = group == 1 ? logical : (logical / group) * group + (group - 1 - logical % group);
        }
    layout->pixel_bytes = pixel_bytes;
    layout->bytes_per_row = bytes_per_row;
    return true;
}

static float half_to_float(uint16_t value)
{
    uint32_t sign = (uint32_t)(value & 0x8000u) << 16;
    uint32_t exponent = (value >> 10) & 0x1Fu;
    uint32_t mantissa = value & 0x3FFu;
    uint32_t bits;
    if (exponent == 0) {
        if (mantissa == 0) {
            bits = sign;
        } else {
            float f = (float)mantissa / 16384.0f / 1024.0f;
            return sign ? -f : f;
        }
    } else if (exponent == 31) {
        bits = sign | 0x7F800000u | (mantissa << 13);
    } else {
        bits = sign | ((exponent + 112u) << 23) | (mantissa << 13);
    }
    float out;
    memcpy(&out, &bits, sizeof out);
    return out;
}

static uint16_t float_to_half(float value)
{
    uint32_t bits;
    memcpy(&bits, &value, sizeof bits);
    uint16_t sign = (uint16_t)((bits >> 16) & 0x8000u);
    uint32_t absolute = bits & 0x7FFFFFFFu;
    if (absolute >= 0x7F800000u)
        return (uint16_t)(sign | (absolute > 0x7F800000u ? 0x7E00u : 0x7C00u));
    if (absolute < 0x38800000u)
        return (uint16_t)(sign | (uint32_t)lrintf(fabsf(value) * 16777216.0f));
    uint32_t exponent = (absolute >> 23) - 127 + 15;
    uint32_t half = (exponent << 10) | ((absolute & 0x7FFFFFu) >> 13);
    uint32_t remainder = absolute & 0x1FFFu;
    if (remainder > 0x1000u || (remainder == 0x1000u && (half & 1)))
        half++;
    return (uint16_t)(sign | half);
}

static uint32_t component_bits(const uint8_t *p, const revenant_pixels *layout, size_t k)
{
    uint32_t word = 0;
    size_t unit = layout->bits / 8;
    for (size_t b = 0; b < unit; b++)
        word = word << 8 | p[layout->offset[k][b]];
    return word;
}

static void set_component_bits(uint8_t *p, const revenant_pixels *layout, size_t k, uint32_t word)
{
    size_t unit = layout->bits / 8;
    for (size_t b = 0; b < unit; b++)
        p[layout->offset[k][b]] = (uint8_t)(word >> (8 * (unit - 1 - b)));
}

static float read_sample(const uint8_t *p, const revenant_pixels *layout, size_t k)
{
    uint32_t word = component_bits(p, layout, k);
    if (layout->bits == 8)
        return word / 255.0f;
    if (layout->bits == 16 && !layout->floating)
        return word / 65535.0f;
    if (layout->bits == 16)
        return half_to_float((uint16_t)word);
    float out;
    memcpy(&out, &word, sizeof out);
    return out;
}

static void write_sample(uint8_t *p, const revenant_pixels *layout, size_t k, float value)
{
    if (value < 0)
        value = 0;
    if (value > 1)
        value = 1;
    uint32_t word;
    if (layout->bits == 8)
        word = (uint32_t)(value * 255.0f + 0.5f);
    else if (layout->bits == 16 && !layout->floating)
        word = (uint32_t)(value * 65535.0f + 0.5f);
    else if (layout->bits == 16)
        word = float_to_half(value);
    else
        memcpy(&word, &value, sizeof word);
    set_component_bits(p, layout, k, word);
}

static inline __attribute__((always_inline)) uint32_t encode_sixteen(const uint16_t *table, float value)
{
    const float floor = 1.0f / 1048576.0f;
    if (value < floor)
        return (uint32_t)(table[0] * (value / floor) + 0.5f);
    uint32_t bits;
    memcpy(&bits, &value, sizeof bits);
    uint32_t index = ((bits >> 23) - (127 - REVENANT_OCTAVES)) * REVENANT_STEPS + ((bits & 0x7FFFFFu) >> 16);
    if (index >= REVENANT_ENCODE)
        return table[REVENANT_ENCODE];
    uint32_t low = table[index], high = table[index + 1];
    return low + (((high - low) * (bits & 0xFFFFu)) >> 16);
}

static float forward_lookup(const float *table, float value)
{
    const float floor = 1.0f / 1048576.0f;
    if (value < floor)
        return table[0] * (value / floor);
    uint32_t bits;
    memcpy(&bits, &value, sizeof bits);
    uint32_t index = ((bits >> 23) - (127 - REVENANT_OCTAVES)) * REVENANT_STEPS + ((bits & 0x7FFFFFu) >> 16);
    if (index >= REVENANT_ENCODE)
        return table[REVENANT_ENCODE];
    float fraction = (bits & 0xFFFFu) * (1.0f / 65536.0f);
    return table[index] + fraction * (table[index + 1] - table[index]);
}

static void rows_eight_bit(const revenant_transform *transform, size_t width, size_t height, void *destination,
                           const revenant_pixels *destination_layout, const void *source, const revenant_pixels *source_layout)
{
    const uint8_t *from = source;
    uint8_t *to = destination;
    size_t sourceLead = source_layout->alpha_first ? 1 : 0;
    size_t destinationLead = destination_layout->alpha_first ? 1 : 0;
    size_t sourceAlpha = source_layout->alpha_first ? 0 : source_layout->components - 1;
    size_t destinationAlpha = destination_layout->alpha_first ? 0 : destination_layout->components - 1;
    size_t in0 = source_layout->offset[sourceLead][0], in1 = source_layout->offset[sourceLead + 1][0], in2 = source_layout->offset[sourceLead + 2][0];
    size_t out0 = destination_layout->offset[destinationLead][0], out1 = destination_layout->offset[destinationLead + 1][0],
           out2 = destination_layout->offset[destinationLead + 2][0];
    size_t alphaIn = source_layout->has_alpha ? source_layout->offset[sourceAlpha][0] : 0;
    size_t alphaOut = destination_layout->offset[destinationAlpha][0];
    bool alphaCopied = source_layout->has_alpha;
    bool premultipliedInput = source_layout->premultiplied;
    bool premultiplied = destination_layout->premultiplied;
    bool keepAlpha = destination_layout->has_alpha;
    bool zeroAlpha = !keepAlpha && destination_layout->skip;
    const float *s0 = transform->source8[0], *s1 = transform->source8[1], *s2 = transform->source8[2];
    const float *m0 = transform->matrix32[0], *m1 = transform->matrix32[1], *m2 = transform->matrix32[2];
    const uint16_t *e0 = transform->encode[0], *e1 = transform->encode[1], *e2 = transform->encode[2];
    const float *f0 = transform->forward[0], *f1 = transform->forward[1], *f2 = transform->forward[2];
    for (size_t y = 0; y < height; y++) {
        const uint8_t *row = from + y * source_layout->bytes_per_row;
        uint8_t *outRow = to + y * destination_layout->bytes_per_row;
        for (size_t x = 0; x < width; x++) {
            const uint8_t *pixel = row + x * source_layout->pixel_bytes;
            uint8_t *target = outRow + x * destination_layout->pixel_bytes;
            uint8_t alphaByte = alphaCopied ? pixel[alphaIn] : 255;
            float alpha = alphaByte * (1.0f / 255.0f);
            float l0, l1, l2;
            if (premultipliedInput) {
                float inverse = alpha > 0 ? 1.0f / alpha : 0.0f;
                float v0 = pixel[in0] * (1.0f / 255.0f) * inverse, v1 = pixel[in1] * (1.0f / 255.0f) * inverse,
                      v2 = pixel[in2] * (1.0f / 255.0f) * inverse;
                v0 = v0 < 0 ? 0 : v0 > 1 ? 1 : v0;
                v1 = v1 < 0 ? 0 : v1 > 1 ? 1 : v1;
                v2 = v2 < 0 ? 0 : v2 > 1 ? 1 : v2;
                l0 = forward_lookup(f0, v0);
                l1 = forward_lookup(f1, v1);
                l2 = forward_lookup(f2, v2);
            } else {
                l0 = s0[pixel[in0]];
                l1 = s1[pixel[in1]];
                l2 = s2[pixel[in2]];
            }
            float v0 = m0[0] * l0 + m0[1] * l1 + m0[2] * l2;
            float v1 = m1[0] * l0 + m1[1] * l1 + m1[2] * l2;
            float v2 = m2[0] * l0 + m2[1] * l1 + m2[2] * l2;
            v0 = v0 < 0 ? 0 : v0 > 1 ? 1 : v0;
            v1 = v1 < 0 ? 0 : v1 > 1 ? 1 : v1;
            v2 = v2 < 0 ? 0 : v2 > 1 ? 1 : v2;
            uint32_t c0 = encode_sixteen(e0, v0), c1 = encode_sixteen(e1, v1), c2 = encode_sixteen(e2, v2);
            if (premultiplied) {
                c0 = (uint32_t)(c0 * alpha + 0.5f);
                c1 = (uint32_t)(c1 * alpha + 0.5f);
                c2 = (uint32_t)(c2 * alpha + 0.5f);
            }
            target[out0] = (uint8_t)((c0 * 255u + 32767u) / 65535u);
            target[out1] = (uint8_t)((c1 * 255u + 32767u) / 65535u);
            target[out2] = (uint8_t)((c2 * 255u + 32767u) / 65535u);
            if (keepAlpha)
                target[alphaOut] = alphaByte;
            else if (zeroAlpha)
                target[alphaOut] = 0;
        }
    }
}

static bool rows_general(const revenant_transform *transform, size_t width, size_t height, void *destination,
                         const revenant_pixels *destination_layout, const void *source, const revenant_pixels *source_layout)
{
    const uint8_t *from = source;
    uint8_t *to = destination;
    size_t sourceLead = source_layout->alpha_first ? 1 : 0;
    size_t destinationLead = destination_layout->alpha_first ? 1 : 0;
    size_t sourceAlpha = source_layout->alpha_first ? 0 : source_layout->components - 1;
    size_t destinationAlpha = destination_layout->alpha_first ? 0 : destination_layout->components - 1;
    int channels = transform->source_channels;
    int outputs = transform->destination_channels;
    bool eight = source_layout->bits == 8 && !source_layout->premultiplied;
    for (size_t y = 0; y < height; y++) {
        const uint8_t *row = from + y * source_layout->bytes_per_row;
        uint8_t *outRow = to + y * destination_layout->bytes_per_row;
        for (size_t x = 0; x < width; x++) {
            const uint8_t *pixel = row + x * source_layout->pixel_bytes;
            uint8_t *target = outRow + x * destination_layout->pixel_bytes;
            float alpha = 1.0f;
            if (source_layout->has_alpha)
                alpha = read_sample(pixel, source_layout, sourceAlpha);
            float linear[3] = {0, 0, 0};
            if (eight) {
                for (int c = 0; c < channels; c++)
                    linear[c] = transform->source8[c][pixel[source_layout->offset[sourceLead + c][0]]];
            } else {
                float values[3] = {0, 0, 0};
                for (int c = 0; c < channels; c++)
                    values[c] = read_sample(pixel, source_layout, sourceLead + c);
                if (source_layout->premultiplied) {
                    for (int c = 0; c < channels; c++)
                        values[c] = alpha > 0 ? values[c] / alpha : 0;
                }
                for (int c = 0; c < channels; c++)
                    linear[c] = forward_exact(&transform->source[c], values[c] < 0 ? 0 : values[c] > 1 ? 1 : values[c]);
            }
            if (channels == 1)
                linear[1] = linear[2] = 0;
            float out[3] = {0, 0, 0};
            for (int i = 0; i < outputs; i++) {
                double sum = 0;
                for (int c = 0; c < 3; c++)
                    sum += transform->matrix[i][c] * linear[c];
                out[i] = (float)sum;
            }
            float encoded[3];
            for (int i = 0; i < outputs; i++) {
                float v = out[i] < 0 ? 0 : out[i] > 1 ? 1 : out[i];
                encoded[i] = inverse_value(&transform->destination[i], v);
            }
            if (destination_layout->premultiplied)
                for (int i = 0; i < outputs; i++)
                    encoded[i] *= alpha;
            for (int i = 0; i < outputs; i++)
                write_sample(target, destination_layout, destinationLead + i, encoded[i]);
            if (destination_layout->has_alpha)
                write_sample(target, destination_layout, destinationAlpha, alpha);
            else if (destination_layout->skip)
                set_component_bits(target, destination_layout, destinationAlpha, 0);
        }
    }
    return true;
}

bool revenant_transform_rows(const revenant_transform *transform, size_t width, size_t height, void *destination,
                             const revenant_pixels *destination_layout, const void *source, const revenant_pixels *source_layout)
{
    if (!transform || !destination || !source || !destination_layout || !source_layout)
        return false;
    if (source_layout->colour != (size_t)transform->source_channels || destination_layout->colour != (size_t)transform->destination_channels)
        return false;
    if (height > 0 && width > 0) {
        if (source_layout->bytes_per_row == 0 || destination_layout->bytes_per_row == 0)
            return false;
        if (height > SIZE_MAX / source_layout->bytes_per_row || height > SIZE_MAX / destination_layout->bytes_per_row)
            return false;
    }
    if (transform->source_channels == 3 && transform->destination_channels == 3 && source_layout->bits == 8 && destination_layout->bits == 8) {
        rows_eight_bit(transform, width, height, destination, destination_layout, source, source_layout);
        return true;
    }
    return rows_general(transform, width, height, destination, destination_layout, source, source_layout);
}
