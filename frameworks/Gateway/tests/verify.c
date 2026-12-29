#include "exports.h"
#include "format.h"
#include "support.h"

#include <mach-o/loader.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

struct cache {
    const uint8_t *bytes;
    const struct cache_header *header;
    const struct cache_mapping *mappings;
    const struct cache_image *images;
    uint8_t *slides;
};

static struct cache open_cache(const char *path) {
    struct cache cache = {.bytes = open_file(path).bytes};
    cache.header = (const struct cache_header *)cache.bytes;
    cache.mappings = (const struct cache_mapping *)(cache.bytes + cache.header->mapping_offset);
    cache.images = (const struct cache_image *)(cache.bytes + cache.header->images_offset);
    const struct cache_slide *slide = (const struct cache_slide *)(cache.bytes + cache.header->slide_offset);
    const uint16_t *pages = (const uint16_t *)((const uint8_t *)slide + slide->pages_offset);
    if (slide->pages_count * (uint64_t)PAGE_BYTES != cache.mappings[1].size) fail("%s: the slide does not cover the data", path);
    cache.slides = allocate(slide->pages_count * (size_t)slide->entries_size);
    for (uint32_t i = 0; i < slide->pages_count; i++)
        memcpy(cache.slides + i * slide->entries_size,
               (const uint8_t *)slide + slide->entries_offset + pages[i] * slide->entries_size, slide->entries_size);
    return cache;
}

static const char *path_of(const struct cache *cache, uint32_t image) {
    return (const char *)cache->bytes + cache->images[image].path_offset;
}

static const uint8_t *at(const struct cache *cache, uint64_t address) {
    for (uint32_t i = 0; i < cache->header->mapping_count; i++) {
        const struct cache_mapping *mapping = &cache->mappings[i];
        if (address >= mapping->address && address - mapping->address < mapping->size)
            return cache->bytes + mapping->file_offset + (address - mapping->address);
    }
    fail("0x%llx is in no mapping", (unsigned long long)address);
}

static const uint8_t *image_named(const struct cache *cache, const char *name) {
    for (uint32_t i = 0; i < cache->header->images_count; i++)
        if (!strcmp(path_of(cache, i), name)) return at(cache, cache->images[i].address);
    fail("%s is not in the cache", name);
}

static const struct load_command *command_after(const struct load_command *command) {
    return (const struct load_command *)((const uint8_t *)command + command->cmdsize);
}

static const struct load_command *commands_of(const uint8_t *image) {
    return (const struct load_command *)(image + sizeof(struct mach_header));
}

static const struct dyld_info_command *info_of(const uint8_t *image) {
    const struct load_command *command = commands_of(image);
    for (uint32_t i = 0; i < ((const struct mach_header *)image)->ncmds; i++, command = command_after(command))
        if (command->cmd == LC_DYLD_INFO_ONLY || command->cmd == LC_DYLD_INFO) return (const struct dyld_info_command *)command;
    return NULL;
}

static bool is_dependency(uint32_t kind) {
    return kind == LC_LOAD_DYLIB || kind == LC_LOAD_WEAK_DYLIB || kind == LC_REEXPORT_DYLIB || kind == LC_LOAD_UPWARD_DYLIB;
}

static const char *upward_library(const uint8_t *image, uint64_t ordinal) {
    const struct load_command *command = commands_of(image);
    for (uint32_t i = 0; i < ((const struct mach_header *)image)->ncmds; i++, command = command_after(command)) {
        if (!is_dependency(command->cmd) || --ordinal) continue;
        return command->cmd == LC_LOAD_UPWARD_DYLIB ? (const char *)command + ((const struct dylib_command *)command)->dylib.name.offset : NULL;
    }
    return NULL;
}

static void mappings_do_not_overlap(const struct cache *cache) {
    for (uint32_t i = 1; i < cache->header->mapping_count; i++)
        if (cache->mappings[i].address < cache->mappings[i - 1].address + cache->mappings[i - 1].size)
            fail("the mapping %u overlaps the one before it", i);
}

static void images_stay(const struct cache *old, const struct cache *new) {
    for (uint32_t i = 0; i < old->header->images_count; i++)
        if (old->images[i].address != new->images[i].address || strcmp(path_of(old, i), path_of(new, i)))
            fail("%s moved", path_of(old, i));
}

static void slides_stay(const struct cache *old, const struct cache *new) {
    size_t bits = (size_t)(old->mappings[1].size / PAGE_BYTES) * (PAGE_BYTES / 32);
    for (size_t i = 0; i < bits; i++)
        if (old->slides[i] & ~new->slides[i]) fail("a system pointer near data byte 0x%zx no longer slides", i * 32);
}

static void contents_stay(const struct cache *old, const struct cache *new) {
    size_t size = (size_t)(old->mappings[2].file_offset + old->mappings[2].size);
    uint8_t *changed = allocate(size / 4);
    for (size_t i = 0; i < size / 4; i++) changed[i] = memcmp(old->bytes + i * 4, new->bytes + i * 4, 4) != 0;
    memset(changed, 0, (sizeof(struct cache_header) + 4 * sizeof(struct cache_mapping)) / 4);
    for (uint32_t i = 0; i < old->header->images_count; i++) {
        const uint8_t *image = at(new, new->images[i].address);
        size_t length = sizeof(struct mach_header) + ((const struct mach_header *)image)->sizeofcmds;
        memset(changed + (image - new->bytes) / 4, 0, length / 4);
    }
    for (size_t i = 0; i < size / 4; i++)
        if (changed[i]) fail("the system's bytes at 0x%zx changed", i * 4);
    free(changed);
}

static void names_stay(const struct cache *old, const struct cache *new) {
    for (uint32_t i = 0; i < old->header->images_count; i++) {
        const struct dyld_info_command *was = info_of(at(old, old->images[i].address)), *is = info_of(at(new, new->images[i].address));
        if (!was || (was->export_off == is->export_off && was->export_size == is->export_size)) continue;
        struct exports exports = read_exports(old->bytes + was->export_off, was->export_size);
        for (size_t j = 0; j < exports.count; j++) {
            struct export before, after;
            const char *name = exports.entries[j].name;
            if (!find_export(old->bytes + was->export_off, was->export_size, name, &before)) continue;
            if (!find_export(new->bytes + is->export_off, is->export_size, name, &after) || before.flags != after.flags ||
                before.address != after.address || before.other != after.other)
                fail("%s answers differently for %s", path_of(old, i), name);
        }
        free_exports(exports);
    }
}

static uint32_t identity_timestamp(const uint8_t *image) {
    const struct load_command *command = commands_of(image);
    for (uint32_t i = 0; i < ((const struct mach_header *)image)->ncmds; i++, command = command_after(command))
        if (command->cmd == LC_ID_DYLIB) return ((const struct dylib_command *)command)->dylib.timestamp;
    fail("an image has no install name");
}

static void added_images_are_ready(const struct cache *old, const struct cache *new) {
    for (uint32_t i = old->header->images_count; i < new->header->images_count; i++) {
        const uint8_t *image = at(new, new->images[i].address);
        if (info_of(image)->rebase_size) fail("%s would slide twice", path_of(new, i));
        const struct load_command *command = commands_of(image);
        for (uint32_t j = 0; j < ((const struct mach_header *)image)->ncmds; j++, command = command_after(command)) {
            if (!is_dependency(command->cmd)) continue;
            const struct dylib *dylib = &((const struct dylib_command *)command)->dylib;
            const char *name = (const char *)command + dylib->name.offset;
            if (dylib->timestamp != identity_timestamp(image_named(new, name)))
                fail("%s would be bound again in every program: it expects another %s", path_of(new, i), name);
        }
    }
}

static void library_answers(const struct cache *cache, const char *system, const char *library) {
    const uint8_t *image = image_named(cache, system), *added = image_named(cache, library);
    const struct dyld_info_command *info = info_of(image), *added_info = info_of(added);
    struct exports exports = read_exports(cache->bytes + info->export_off, info->export_size);
    size_t count = 0;
    for (size_t i = 0; i < exports.count; i++) {
        const struct export *entry = &exports.entries[i];
        const char *from = entry->flags & EXPORT_SYMBOL_FLAGS_REEXPORT ? upward_library(image, entry->other) : NULL;
        struct export found;
        if (!from || strcmp(from, library)) continue;
        if (!find_export(cache->bytes + added_info->export_off, added_info->export_size, entry->name, &found))
            fail("%s sends %s to %s, which does not have it", system, entry->name, library);
        count++;
    }
    if (!count) fail("%s sends no name to %s", system, library);
    free_exports(exports);
}

int main(int count, char **arguments) {
    if (count < 4) fail("usage: gateway_verify CACHE NEW_CACHE SYSTEM_LIBRARY=LIBRARY_NAME...");
    struct cache old = open_cache(arguments[1]), new = open_cache(arguments[2]);
    mappings_do_not_overlap(&new);
    images_stay(&old, &new);
    slides_stay(&old, &new);
    contents_stay(&old, &new);
    names_stay(&old, &new);
    added_images_are_ready(&old, &new);
    for (int i = 3; i < count; i++) {
        char *separator = strchr(arguments[i], '=');
        if (!separator) fail("%s names no library", arguments[i]);
        *separator = 0;
        library_answers(&new, arguments[i], separator + 1);
    }
    return 0;
}
