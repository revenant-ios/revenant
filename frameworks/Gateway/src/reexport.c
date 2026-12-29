#include "format.h"
#include "support.h"

#include <arpa/inet.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

enum {
    MACHO_MAGIC = 0xfeedface,
    LC_SEGMENT = 0x1,
    LC_LOAD_DYLIB = 0xc,
    LC_LOAD_WEAK_DYLIB = 0x80000018,
    LC_REEXPORT_DYLIB = 0x8000001f,
    LC_LOAD_UPWARD_DYLIB = 0x80000023,
    FAT_MAGIC = 0xcafebabe,
    CPU_ARM = 12,
};

struct macho_header {
    uint32_t magic, cpu_type, cpu_subtype, file_type, command_count, command_bytes, flags;
};

struct load_command {
    uint32_t command, command_bytes;
};

struct segment_command {
    uint32_t command, command_bytes;
    char name[16];
    uint32_t address, address_size, file_offset, file_size;
    uint32_t max_protection, protection, section_count, flags;
};

struct section {
    char name[16], segment[16];
    uint32_t address, size, offset, align, relocations_offset, relocations_count, flags, reserved1, reserved2;
};

static uint64_t image_offset(struct file file, uint64_t address) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_mapping *mappings = (const struct cache_mapping *)(file.bytes + header->mapping_offset);
    for (uint32_t i = 0; i < header->mapping_count; i++)
        if (address >= mappings[i].address && address < mappings[i].address + mappings[i].size)
            return mappings[i].file_offset + (address - mappings[i].address);
    fail("%s: the image address 0x%llx is in no mapping", file.path, (unsigned long long)address);
}

static uint32_t find_image(struct file file, const char *image_path) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_image *images = (const struct cache_image *)(file.bytes + header->images_offset);
    for (uint32_t i = 0; i < header->images_count; i++)
        if (!strcmp((const char *)(file.bytes + images[i].path_offset), image_path)) return i;
    return header->images_count;
}

static uint64_t header_offset(struct file file, uint32_t image) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_image *images = (const struct cache_image *)(file.bytes + header->images_offset);
    return image_offset(file, images[image].address);
}

static void mark_dependencies(struct file cache, struct file owner, uint64_t offset, bool *early) {
    const struct macho_header *macho = (const struct macho_header *)(owner.bytes + offset);
    const uint8_t *cursor = owner.bytes + offset + sizeof *macho;
    uint32_t count = ((const struct cache_header *)cache.bytes)->images_count;
    for (uint32_t i = 0; i < macho->command_count; i++) {
        const struct load_command *command = (const struct load_command *)cursor;
        if (command->command == LC_LOAD_DYLIB || command->command == LC_LOAD_WEAK_DYLIB ||
            command->command == LC_REEXPORT_DYLIB || command->command == LC_LOAD_UPWARD_DYLIB) {
            const char *path = (const char *)cursor + ((const uint32_t *)cursor)[2];
            uint32_t image = find_image(cache, path);
            if (image == count) {
                if (command->command != LC_LOAD_WEAK_DYLIB)
                    fail("%s: %s needs %s, which is not in the cache", cache.path, owner.path, path);
            } else if (!early[image]) {
                early[image] = true;
                mark_dependencies(cache, cache, header_offset(cache, image), early);
            }
        }
        cursor += command->command_bytes;
    }
}

static uint64_t arm_slice(struct file program) {
    const uint32_t *words = (const uint32_t *)program.bytes;
    if (program.size >= 8 && ntohl(words[0]) == FAT_MAGIC) {
        for (uint32_t i = 0; i < ntohl(words[1]) && 8 + 20 * (i + 1) <= program.size; i++)
            if (ntohl(words[2 + 5 * i]) == CPU_ARM) return ntohl(words[4 + 5 * i]);
        fail("%s: no ARM program inside", program.path);
    }
    return 0;
}

static void mark_early_images(struct file cache, const char *path, bool *early) {
    struct file program = open_file(path);
    uint64_t offset = arm_slice(program);
    if (offset + sizeof(struct macho_header) > program.size ||
        ((const struct macho_header *)(program.bytes + offset))->magic != MACHO_MAGIC)
        fail("%s: not a 32-bit program", path);
    mark_dependencies(cache, program, offset, early);
    close_file(program);
}

static void insert_reexport(struct file file, const char *image_path, const char *dylib_path, const bool *early) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    uint32_t image = find_image(file, image_path);
    if (image == header->images_count) fail("%s: no image %s in the cache", file.path, image_path);
    if (early[image])
        fail("%s: %s is loaded before the jailbreak, a changed page of it stops the boot", file.path, image_path);
    uint64_t offset = header_offset(file, image);

    struct macho_header *macho = (struct macho_header *)(file.bytes + offset);
    if (macho->magic != MACHO_MAGIC) fail("%s: %s is not a 32-bit image", file.path, image_path);

    uint64_t commands_end = offset + sizeof *macho + macho->command_bytes;
    uint64_t name_bytes = strlen(dylib_path) + 1;
    uint64_t command_bytes = round_up(sizeof(struct load_command) + 2 * sizeof(uint32_t) + 2 * sizeof(uint32_t) + name_bytes, 4);

    if (commands_end + command_bytes > file.size) fail("%s: %s header runs past the cache", file.path, image_path);
    for (uint64_t i = 0; i < command_bytes; i++)
        if (file.bytes[commands_end + i]) fail("%s: %s lacks %llu zero bytes after its commands", file.path, image_path, (unsigned long long)command_bytes);

    uint8_t *out = file.bytes + commands_end;
    uint32_t *word = (uint32_t *)out;
    word[0] = LC_REEXPORT_DYLIB;
    word[1] = (uint32_t)command_bytes;
    word[2] = sizeof(struct load_command) + 4 * sizeof(uint32_t);
    word[3] = 2;
    word[4] = 0x10000;
    word[5] = 0;
    memcpy(out + sizeof(struct load_command) + 4 * sizeof(uint32_t), dylib_path, name_bytes);

    macho->command_count += 1;
    macho->command_bytes += (uint32_t)command_bytes;
}


static void verify(struct file source, struct file out, const bool *early) {
    const struct cache_header *header = (const struct cache_header *)source.bytes;
    for (uint32_t i = 0; i < header->images_count; i++) {
        if (!early[i]) continue;
        uint64_t offset = header_offset(source, i) / PAGE_BYTES * PAGE_BYTES;
        const struct macho_header *macho = (const struct macho_header *)(source.bytes + header_offset(source, i));
        uint64_t end = round_up(header_offset(source, i) + sizeof *macho + macho->command_bytes, PAGE_BYTES);
        if (memcmp(source.bytes + offset, out.bytes + offset, end - offset))
            fail("%s: a page loaded before the jailbreak changed", out.path);
    }
}

int main(int count, char **arguments) {
    if (count < 5) fail("usage: %s CACHE NEW_CACHE IMAGE=DYLIB... PROGRAM_BEFORE_JAILBREAK...", arguments[0]);
    struct file source = open_file(arguments[1]);
    uint32_t images = ((const struct cache_header *)source.bytes)->images_count;
    bool *early = allocate(images * sizeof *early);
    memset(early, 0, images * sizeof *early);
    int programs = 0;
    for (int i = 3; i < count; i++)
        if (!strchr(arguments[i], '=')) {
            mark_early_images(source, arguments[i], early);
            programs++;
        }
    if (!programs) fail("name the programs that run before the jailbreak");

    struct file out = create_file(arguments[2], source.size);
    memcpy(out.bytes, source.bytes, source.size);
    for (int i = 3; i < count; i++) {
        char *separator = strchr(arguments[i], '=');
        if (!separator) continue;
        *separator = 0;
        insert_reexport(out, arguments[i], separator + 1, early);
    }
    verify(source, out, early);
    close_file(source);
    close_file(out);
    free(early);
    return 0;
}
