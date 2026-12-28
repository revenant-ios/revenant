#ifndef REVENANT_GATEWAY_FORMAT_H
#define REVENANT_GATEWAY_FORMAT_H

#include <stdint.h>

struct cache_header {
    char magic[16];
    uint32_t mapping_offset;
    uint32_t mapping_count;
    uint32_t images_offset;
    uint32_t images_count;
    uint64_t dyld_base;
    uint64_t signature_offset;
    uint64_t signature_size;
    uint64_t slide_offset;
    uint64_t slide_size;
    uint64_t locals_offset;
    uint64_t locals_size;
};

struct cache_mapping {
    uint64_t address;
    uint64_t size;
    uint64_t file_offset;
    uint32_t max_protection;
    uint32_t protection;
};

struct cache_image {
    uint64_t address;
    uint64_t modified;
    uint64_t inode;
    uint32_t path_offset;
    uint32_t padding;
};

struct cache_slide {
    uint32_t version;
    uint32_t pages_offset;
    uint32_t pages_count;
    uint32_t entries_offset;
    uint32_t entries_count;
    uint32_t entries_size;
};

#endif
