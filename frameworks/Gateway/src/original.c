#include "original.h"

#include "format.h"
#include "slides.h"

#include <CommonCrypto/CommonDigest.h>
#include <arpa/inet.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

enum { SIGNATURE_MAGIC = 0xfade0cc0, DIRECTORY_MAGIC = 0xfade0c02, HASH_SHA1 = 1, PAGE_SHIFT_4096 = 12 };
static const uint32_t REGION_BYTES = 0x10000000;

struct signature {
    uint32_t magic, length, count;
    struct {
        uint32_t type, offset;
    } blobs[];
};

struct directory {
    uint32_t magic, length, version, flags, hashes_offset, identifier_offset, special_count, count, limit;
    uint8_t hash_size, hash_type, platform, page_shift;
};

static const uint8_t *page_hashes(struct file file, uint64_t offset) {
    const struct signature *signature = (const struct signature *)(file.bytes + offset);
    uint64_t room = file.size - offset;
    if (room < sizeof *signature || ntohl(signature->magic) != SIGNATURE_MAGIC || !ntohl(signature->count) ||
        room < sizeof *signature + sizeof signature->blobs[0] || signature->blobs[0].type)
        fail("%s: the cache is not signed", file.path);
    uint64_t start = ntohl(signature->blobs[0].offset);
    const struct directory *directory = (const struct directory *)((const uint8_t *)signature + start);
    if (start > room || room - start < sizeof *directory || ntohl(directory->magic) != DIRECTORY_MAGIC ||
        directory->hash_size != CC_SHA1_DIGEST_LENGTH || directory->hash_type != HASH_SHA1 || directory->page_shift != PAGE_SHIFT_4096 ||
        ntohl(directory->limit) != offset || ntohl(directory->count) != offset / PAGE_BYTES ||
        ntohl(directory->hashes_offset) + (uint64_t)ntohl(directory->count) * CC_SHA1_DIGEST_LENGTH > room - start)
        fail("%s: the signature of the cache is of another kind", file.path);
    return (const uint8_t *)directory + ntohl(directory->hashes_offset);
}

static bool is_signed(const uint8_t *page, const uint8_t *hash) {
    uint8_t digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(page, PAGE_BYTES, digest);
    return !memcmp(digest, hash, sizeof digest);
}

static bool slid_back(const uint8_t *page, const uint8_t *hash, const uint8_t *slides, uint32_t slide, uint8_t *out) {
    memcpy(out, page, PAGE_BYTES);
    uint32_t *words = (uint32_t *)out;
    for (uint32_t i = 0; i < SLIDE_WORDS; i++)
        if (slides[i / 8] & (1u << (i % 8))) words[i] -= slide;
    return is_signed(out, hash);
}

static bool restore_page(uint8_t *page, const uint8_t *hash, const uint8_t *slides, uint32_t *slide) {
    static const uint8_t zeros[PAGE_BYTES];
    uint32_t restored[SLIDE_WORDS];
    if (is_signed(zeros, hash)) {
        memset(page, 0, PAGE_BYTES);
        return true;
    }
    if (!memcmp(slides, zeros, SLIDE_ENTRY)) return false;
    bool found = *slide && slid_back(page, hash, slides, *slide, (uint8_t *)restored);
    for (uint32_t guess = PAGE_BYTES; !found && guess < REGION_BYTES; guess += PAGE_BYTES) {
        found = slid_back(page, hash, slides, guess, (uint8_t *)restored);
        if (found) *slide = guess;
    }
    if (found) memcpy(page, restored, PAGE_BYTES);
    return found;
}

static const struct cache_mapping *data_mapping(struct file file) {
    return (const struct cache_mapping *)(file.bytes + ((const struct cache_header *)file.bytes)->mapping_offset) + 1;
}

struct file open_original(const char *path) {
    struct file file = open_file(path);
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    if (file.size < PAGE_BYTES || header->mapping_offset > PAGE_BYTES - 2 * sizeof(struct cache_mapping) || header->mapping_count < 2 ||
        header->signature_offset % PAGE_BYTES || header->signature_offset >= file.size)
        fail("%s: this is not a shared cache", path);
    const uint8_t *hashes = page_hashes(file, header->signature_offset);
    const struct cache_mapping *data = data_mapping(file);
    uint64_t count = header->signature_offset / PAGE_BYTES, first = data->file_offset / PAGE_BYTES, end = first + data->size / PAGE_BYTES;
    for (uint64_t i = 0; i < count; i++)
        if ((i < first || i >= end) && !is_signed(file.bytes + i * PAGE_BYTES, hashes + i * CC_SHA1_DIGEST_LENGTH))
            fail("%s: the page 0x%llx is not the one that is signed", path, (unsigned long long)i);
    if (end > count || header->slide_offset > header->signature_offset || header->slide_size > header->signature_offset - header->slide_offset ||
        header->slide_size < sizeof(struct cache_slide))
        fail("%s: the layout of the cache is broken", path);
    return file;
}

void restore_data(struct file original, uint8_t *copy) {
    const struct cache_header *header = (const struct cache_header *)original.bytes;
    const uint8_t *hashes = page_hashes(original, header->signature_offset);
    const struct cache_mapping *data = data_mapping(original);
    uint64_t first = data->file_offset / PAGE_BYTES, count = data->size / PAGE_BYTES;
    uint8_t *slides = read_slides((const struct cache_slide *)(original.bytes + header->slide_offset), header->slide_size, count);
    uint32_t slide = 0;
    for (uint64_t i = 0; i < count; i++) {
        uint8_t *page = copy + (first + i) * PAGE_BYTES;
        const uint8_t *hash = hashes + (first + i) * CC_SHA1_DIGEST_LENGTH;
        if (!is_signed(page, hash) && !restore_page(page, hash, slides + i * SLIDE_ENTRY, &slide))
            fail("%s: the page 0x%llx is not the one that is signed", original.path, (unsigned long long)(first + i));
    }
    free(slides);
}
