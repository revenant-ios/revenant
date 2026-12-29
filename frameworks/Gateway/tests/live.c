#include "slides.h"

#include <stdlib.h>
#include <string.h>

int main(int count, char **arguments) {
    if (count != 5) fail("usage: gateway_live CACHE COPY SLIDE DAMAGED_PAGE");
    struct file cache = open_file(arguments[1]), copy = create_file(arguments[2], cache.size);
    memcpy(copy.bytes, cache.bytes, cache.size);
    uint32_t slide = (uint32_t)strtoul(arguments[3], NULL, 0);
    const struct cache_header *header = (const struct cache_header *)cache.bytes;
    const struct cache_mapping *data = (const struct cache_mapping *)(cache.bytes + header->mapping_offset) + 1;
    uint64_t pages = data->size / PAGE_BYTES;
    uint8_t *slides = read_slides((const struct cache_slide *)(cache.bytes + header->slide_offset), header->slide_size, pages);
    static const uint8_t zeros[PAGE_BYTES];
    size_t slid = 0, filled = 0;
    for (uint64_t i = 0; i < pages; i++) {
        uint8_t *page = copy.bytes + data->file_offset + i * PAGE_BYTES;
        const uint8_t *entry = slides + i * SLIDE_ENTRY;
        if (!memcmp(page, zeros, PAGE_BYTES)) {
            memset(page, (int)(i % 255 + 1), PAGE_BYTES);
            filled++;
        } else if (i % 3 == 0 && memcmp(entry, zeros, SLIDE_ENTRY)) {
            for (uint32_t j = 0; j < SLIDE_WORDS; j++)
                if (entry[j / 8] & (1u << (j % 8))) ((uint32_t *)page)[j] += slide;
            slid++;
        }
    }
    if (!slid || !filled) fail("the copy differs in too little to prove anything");
    long damaged = strtol(arguments[4], NULL, 0);
    if (damaged >= 0) copy.bytes[(size_t)damaged * PAGE_BYTES + 1] ^= 1;
    free(slides);
    close_file(copy);
    return 0;
}
