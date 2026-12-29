#include "slides.h"

#include <string.h>

uint8_t *read_slides(const struct cache_slide *slide, uint64_t size, uint64_t pages) {
    const uint16_t *index = (const uint16_t *)((const uint8_t *)slide + slide->pages_offset);
    const uint8_t *entries = (const uint8_t *)slide + slide->entries_offset;
    if (slide->version != 1 || slide->entries_size != SLIDE_ENTRY || slide->pages_offset + slide->pages_count * 2ull > size ||
        slide->entries_offset + slide->entries_count * (uint64_t)SLIDE_ENTRY > size || slide->pages_count > pages)
        fail("the slide information of the cache is of another kind");
    uint8_t *slides = allocate((size_t)pages * SLIDE_ENTRY);
    for (uint32_t i = 0; i < slide->pages_count; i++) {
        if (index[i] >= slide->entries_count) fail("the slide information of the cache is broken");
        memcpy(slides + i * (size_t)SLIDE_ENTRY, entries + index[i] * SLIDE_ENTRY, SLIDE_ENTRY);
    }
    return slides;
}
