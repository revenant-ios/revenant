#include "format.h"
#include "support.h"

#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

enum {
    MACHO_MAGIC = 0xfeedface,
    LC_SEGMENT = 0x1,
    LC_REEXPORT_DYLIB = 0x8000001f,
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

static const char *const BOOT_IMAGES[] = {
    "/usr/lib/libSystem.B.dylib",
    "/usr/lib/libSystem.B_debug.dylib",
    "/usr/lib/libobjc.A.dylib",
    "/usr/lib/liblaunch.dylib",
};

static bool boot_image(const char *path) {
    if (!strncmp(path, "/usr/lib/system/", 16)) return true;
    for (size_t i = 0; i < sizeof BOOT_IMAGES / sizeof *BOOT_IMAGES; i++)
        if (!strcmp(path, BOOT_IMAGES[i])) return true;
    return false;
}

static uint64_t image_offset(struct file file, uint64_t address) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_mapping *mappings = (const struct cache_mapping *)(file.bytes + header->mapping_offset);
    for (uint32_t i = 0; i < header->mapping_count; i++)
        if (address >= mappings[i].address && address < mappings[i].address + mappings[i].size)
            return mappings[i].file_offset + (address - mappings[i].address);
    fail("%s: the image address 0x%llx is in no mapping", file.path, (unsigned long long)address);
}

static void insert_reexport(struct file file, const char *image_path, const char *dylib_path) {
    if (boot_image(image_path)) fail("%s: refusing to touch the boot image %s", file.path, image_path);
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_image *images = (const struct cache_image *)(file.bytes + header->images_offset);
    uint64_t offset = 0;
    for (uint32_t i = 0; i < header->images_count; i++)
        if (!strcmp((const char *)(file.bytes + images[i].path_offset), image_path)) {
            offset = image_offset(file, images[i].address);
            break;
        }
    if (!offset) fail("%s: no image %s in the cache", file.path, image_path);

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
    word[5] = 0x10000;
    memcpy(out + sizeof(struct load_command) + 4 * sizeof(uint32_t), dylib_path, name_bytes);

    macho->command_count += 1;
    macho->command_bytes += (uint32_t)command_bytes;
}


static uint64_t find_image(struct file file, const char *image_path) {
    const struct cache_header *header = (const struct cache_header *)file.bytes;
    const struct cache_image *images = (const struct cache_image *)(file.bytes + header->images_offset);
    for (uint32_t i = 0; i < header->images_count; i++)
        if (!strcmp((const char *)(file.bytes + images[i].path_offset), image_path))
            return image_offset(file, images[i].address);
    return 0;
}

static bool has_reexport(struct file file, uint64_t offset, const char *dylib_path) {
    const struct macho_header *macho = (const struct macho_header *)(file.bytes + offset);
    const uint8_t *cursor = file.bytes + offset + sizeof *macho;
    for (uint32_t i = 0; i < macho->command_count; i++) {
        const struct load_command *command = (const struct load_command *)cursor;
        if (command->command == LC_REEXPORT_DYLIB) {
            uint32_t name_offset = ((const uint32_t *)cursor)[2];
            if (name_offset < command->command_bytes && !strcmp((const char *)cursor + name_offset, dylib_path)) return true;
        }
        cursor += command->command_bytes;
    }
    return false;
}

static void verify(struct file source, struct file out, int count, char **arguments) {
    const struct cache_header *header = (const struct cache_header *)source.bytes;
    const struct cache_image *images = (const struct cache_image *)(source.bytes + header->images_offset);
    for (uint32_t i = 0; i < header->images_count; i++) {
        const char *path = (const char *)(source.bytes + images[i].path_offset);
        if (!boot_image(path)) continue;
        uint64_t offset = image_offset(source, images[i].address);
        const struct macho_header *macho = (const struct macho_header *)(source.bytes + offset);
        uint64_t span = sizeof *macho + macho->command_bytes;
        if (memcmp(source.bytes + offset, out.bytes + offset, span))
            fail("%s: the boot image %s changed", out.path, path);
    }
    for (int i = 3; i < count; i += 2) {
        uint64_t offset = find_image(out, arguments[i]);
        if (!offset || !has_reexport(out, offset, arguments[i + 1]))
            fail("%s: %s does not reexport %s after the edit", out.path, arguments[i], arguments[i + 1]);
    }
}

int main(int count, char **arguments) {
    if (count < 5 || count % 2 == 0)
        fail("usage: %s CACHE OUT IMAGE DYLIB [IMAGE DYLIB]...", arguments[0]);
    struct file source = open_file(arguments[1]);
    struct file out = create_file(arguments[2], source.size);
    memcpy(out.bytes, source.bytes, source.size);

    for (int i = 3; i < count; i += 2)
        insert_reexport(out, arguments[i], arguments[i + 1]);

    verify(source, out, count, arguments);
    close_file(source);
    close_file(out);
    return 0;
}
