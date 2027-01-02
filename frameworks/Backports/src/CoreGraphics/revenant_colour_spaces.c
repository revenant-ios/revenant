#include "revenant_colour.h"

#include <math.h>
#include <string.h>

typedef struct {
    double white[2];
    double primaries[3][2];
    int curve;
    double gamma;
} revenant_space_definition;

static const revenant_space_definition definitions[REVENANT_SPACE_COUNT] = {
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

static const double bradford[3][3] = {
    {0.8951, 0.2664, -0.1614},
    {-0.7502, 1.7135, 0.0367},
    {0.0389, -0.0685, 1.0296},
};

static const double bradford_inverse[3][3] = {
    {0.9869929, -0.1470543, 0.1599627},
    {0.4323053, 0.5183603, 0.0492912},
    {-0.0085287, 0.0400428, 0.9684867},
};

static const double d50[3] = {0.9642, 1.0, 0.8249};

typedef struct {
    uint32_t signature;
    size_t offset, size;
} revenant_tag;

static void chromaticity_to_xyz(const double xy[2], double out[3])
{
    out[0] = xy[0] / xy[1];
    out[1] = 1;
    out[2] = (1 - xy[0] - xy[1]) / xy[1];
}

static void multiply_vector(const double m[3][3], const double v[3], double out[3])
{
    for (int i = 0; i < 3; i++)
        out[i] = m[i][0] * v[0] + m[i][1] * v[1] + m[i][2] * v[2];
}

static void multiply_matrix(const double a[3][3], const double b[3][3], double out[3][3])
{
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++)
            out[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j];
}

static void invert(const double m[3][3], double out[3][3])
{
    double determinant = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
        - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
        + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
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
}

static void colorants_for(const revenant_space_definition *definition, double colorants[3][3])
{
    double primaries[3][3];
    for (int c = 0; c < 3; c++) {
        double xyz[3];
        chromaticity_to_xyz(definition->primaries[c], xyz);
        for (int i = 0; i < 3; i++)
            primaries[i][c] = xyz[i];
    }
    double white[3];
    chromaticity_to_xyz(definition->white, white);
    double inverse[3][3], scale[3];
    invert(primaries, inverse);
    multiply_vector(inverse, white, scale);
    double adapted[3][3];
    double coneWhite[3], coneD50[3];
    multiply_vector(bradford, white, coneWhite);
    multiply_vector(bradford, d50, coneD50);
    double ratio[3][3] = {{0, 0, 0}, {0, 0, 0}, {0, 0, 0}};
    for (int i = 0; i < 3; i++)
        ratio[i][i] = coneD50[i] / coneWhite[i];
    double scaledBradford[3][3], adaptation[3][3];
    multiply_matrix(ratio, bradford, scaledBradford);
    multiply_matrix(bradford_inverse, scaledBradford, adaptation);
    for (int c = 0; c < 3; c++)
        for (int i = 0; i < 3; i++)
            adapted[i][c] = primaries[i][c] * scale[c];
    multiply_matrix(adaptation, adapted, colorants);
}

static void write_u32(uint8_t *p, uint32_t value)
{
    p[0] = value >> 24, p[1] = value >> 16, p[2] = value >> 8, p[3] = value;
}

static void write_s15(uint8_t *p, double value)
{
    write_u32(p, (uint32_t)(int32_t)lround(value * 65536.0));
}

static size_t write_xyz_tag(uint8_t *out, const double xyz[3])
{
    write_u32(out, 0x58595A20u);
    write_u32(out + 4, 0);
    for (int i = 0; i < 3; i++)
        write_s15(out + 8 + 4 * i, xyz[i]);
    return 20;
}

static size_t write_curve_tag(uint8_t *out, const revenant_space_definition *definition)
{
    write_u32(out, 0x70617261u);
    write_u32(out + 4, 0);
    if (definition->curve == 1) {
        out[8] = 0, out[9] = 3, out[10] = 0, out[11] = 0;
        double parameters[5] = {2.4, 1.0 / 1.055, 0.055 / 1.055, 1.0 / 12.92, 0.04045};
        for (int i = 0; i < 5; i++)
            write_s15(out + 12 + 4 * i, parameters[i]);
        return 32;
    }
    write_u32(out, 0x63757276u);
    write_u32(out + 4, 0);
    write_u32(out + 8, 256);
    for (int i = 0; i < 256; i++) {
        long encoded = lround(pow(i / 255.0, definition->gamma) * 65535.0);
        out[12 + 2 * i] = encoded >> 8, out[13 + 2 * i] = encoded & 0xFF;
    }
    return 12 + 512;
}

static size_t write_description(uint8_t *out, const char *text)
{
    size_t length = strlen(text) + 1;
    write_u32(out, 0x64657363u);
    write_u32(out + 4, 0);
    write_u32(out + 8, (uint32_t)length);
    memcpy(out + 12, text, length);
    size_t end = 12 + length;
    memset(out + end, 0, 4 + 4 + 2 + 1 + 67);
    return end + 4 + 4 + 2 + 1 + 67;
}

static size_t align4(size_t value)
{
    return (value + 3) & ~(size_t)3;
}

size_t revenant_space_profile(int space, uint8_t *buffer, size_t capacity)
{
    if (space < 0 || space >= REVENANT_SPACE_COUNT)
        return 0;
    const revenant_space_definition *definition = &definitions[space];
    bool gray = space == REVENANT_SPACE_GRAY_GAMMA_2_2 || space == REVENANT_SPACE_LINEAR_GRAY;
    double colorants[3][3];
    if (!gray)
        colorants_for(definition, colorants);
    uint8_t scratch[4096];
    memset(scratch, 0, sizeof scratch);
    size_t tagCount = gray ? 3 : 7;
    size_t tableBytes = 132 + 12 * tagCount;
    size_t position = align4(tableBytes);
    revenant_tag entries[8];
    size_t entryCount = 0;
    size_t descriptionOffset = position;
    size_t length = write_description(scratch + position, gray ? "Revenant gray" : "Revenant RGB space");
    entries[entryCount++] = (revenant_tag){0x64657363u, descriptionOffset, length};
    position = align4(position + length);
    size_t whiteOffset = position;
    length = write_xyz_tag(scratch + position, d50);
    entries[entryCount++] = (revenant_tag){0x77747074u, whiteOffset, length};
    position = align4(position + length);
    if (gray) {
        size_t curveOffset = position;
        length = write_curve_tag(scratch + position, definition);
        entries[entryCount++] = (revenant_tag){0x6B545243u, curveOffset, length};
        position = align4(position + length);
    } else {
        uint32_t xyzSignatures[3] = {0x7258595Au, 0x6758595Au, 0x6258595Au};
        uint32_t curveSignatures[3] = {0x72545243u, 0x67545243u, 0x62545243u};
        for (int c = 0; c < 3; c++) {
            double column[3] = {colorants[0][c], colorants[1][c], colorants[2][c]};
            size_t offset = position;
            length = write_xyz_tag(scratch + position, column);
            entries[entryCount++] = (revenant_tag){xyzSignatures[c], offset, length};
            position = align4(position + length);
        }
        for (int c = 0; c < 3; c++) {
            size_t offset = position;
            length = write_curve_tag(scratch + position, definition);
            entries[entryCount++] = (revenant_tag){curveSignatures[c], offset, length};
            position = align4(position + length);
        }
    }
    size_t total = position;
    if (total > sizeof scratch)
        return 0;
    if (!buffer || capacity < total)
        return total;
    memset(buffer, 0, total);
    write_u32(scratch, (uint32_t)total);
    write_u32(scratch + 8, 0x02100000u);
    write_u32(scratch + 12, 0x6D6E7472u);
    write_u32(scratch + 16, gray ? 0x47524159u : 0x52474220u);
    write_u32(scratch + 20, 0x58595A20u);
    write_u32(scratch + 36, 0x61637370u);
    write_u32(scratch + 40, 0x4150504Cu);
    write_s15(scratch + 68, d50[0]);
    write_s15(scratch + 72, d50[1]);
    write_s15(scratch + 76, d50[2]);
    write_u32(scratch + 80, 0x52455654u);
    write_u32(scratch + 128, (uint32_t)entryCount);
    for (size_t i = 0; i < entryCount; i++) {
        uint8_t *entry = scratch + 132 + 12 * i;
        write_u32(entry, entries[i].signature);
        write_u32(entry + 4, (uint32_t)entries[i].offset);
        write_u32(entry + 8, (uint32_t)entries[i].size);
    }
    memcpy(buffer, scratch, total);
    return total;
}
