#ifndef REVENANT_COLOUR_H
#define REVENANT_COLOUR_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct revenant_profile revenant_profile;
typedef struct revenant_transform revenant_transform;

typedef struct {
    size_t components;
    size_t colour;
    bool has_alpha;
    bool alpha_first;
    bool premultiplied;
    bool skip;
    bool floating;
    unsigned bits;
    size_t pixel_bytes;
    size_t bytes_per_row;
    size_t offset[4][4];
} revenant_pixels;

enum {
    REVENANT_SPACE_SRGB,
    REVENANT_SPACE_DISPLAY_P3,
    REVENANT_SPACE_ADOBE_RGB,
    REVENANT_SPACE_ROMM_RGB,
    REVENANT_SPACE_GRAY_GAMMA_2_2,
    REVENANT_SPACE_LINEAR_SRGB,
    REVENANT_SPACE_LINEAR_GRAY,
    REVENANT_SPACE_ITU_R_709,
    REVENANT_SPACE_ITU_R_2020,
    REVENANT_SPACE_COUNT
};

revenant_profile *revenant_profile_parse(const uint8_t *bytes, size_t length);
void revenant_profile_free(revenant_profile *profile);
int revenant_profile_channels(const revenant_profile *profile);

size_t revenant_space_profile(int space, uint8_t *buffer, size_t capacity);

bool revenant_pixels_describe(unsigned bits_per_component, unsigned bits_per_pixel, size_t bytes_per_row, uint32_t bitmap_info,
                              size_t width, revenant_pixels *layout);

revenant_transform *revenant_transform_create(const revenant_profile *source, const revenant_profile *destination);
void revenant_transform_free(revenant_transform *transform);
int revenant_transform_channels(const revenant_transform *transform, bool destination);
bool revenant_transform_rows(const revenant_transform *transform, size_t width, size_t height, void *destination,
                             const revenant_pixels *destination_layout, const void *source, const revenant_pixels *source_layout);

#endif
