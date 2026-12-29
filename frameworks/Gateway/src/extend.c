#include "exports.h"
#include "format.h"
#include "support.h"

#include <mach-o/fat.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <arpa/inet.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { TEXT, DATA, LINKEDIT, ADDED_TEXT, MAPPINGS };
enum { SLIDE_WORDS = PAGE_BYTES / 4, SLIDE_ENTRY = SLIDE_WORDS / 8 };
static const uint64_t READ_ONLY_END = 0x3E000000;

struct library {
    struct file file;
    const uint8_t *bytes;
    const char *name;
    const struct segment_command *text, *data, *linkedit;
    uint32_t text_address, data_address, linkedit_address;
};

struct reexport {
    const char *system;
    const char *library;
    uint8_t *exports;
    size_t exports_size;
    uint32_t exports_address;
};

struct cache {
    struct file file;
    struct cache_header header;
    struct cache_mapping mappings[MAPPINGS];
    const struct cache_image *images;
    uint8_t *slides;
};

static const struct load_command *first_command(const uint8_t *header) {
    return (const struct load_command *)(header + sizeof(struct mach_header));
}

static const struct load_command *next_command(const struct load_command *command) {
    return (const struct load_command *)((const uint8_t *)command + command->cmdsize);
}

#define EACH_COMMAND(command, header)                                                                               \
    (const struct load_command *command = first_command(header),                                                    \
                               *command##_end = (const struct load_command *)((const uint8_t *)command +            \
                                                 ((const struct mach_header *)(header))->sizeofcmds);               \
     command < command##_end; command = next_command(command))

static void check_commands(const char *path, const uint8_t *header, size_t room) {
    const struct mach_header *mach = (const struct mach_header *)header;
    if (room < sizeof *mach || mach->magic != MH_MAGIC || mach->cputype != CPU_TYPE_ARM || mach->filetype != MH_DYLIB)
        fail("%s: not a 32-bit ARM dynamic library", path);
    size_t used = 0;
    const uint8_t *commands = header + sizeof *mach;
    if (mach->sizeofcmds > room - sizeof *mach) fail("%s: the load commands are cut off", path);
    for (uint32_t i = 0; i < mach->ncmds; i++) {
        const struct load_command *command = (const struct load_command *)(commands + used);
        if (mach->sizeofcmds - used < sizeof *command || command->cmdsize < sizeof *command || command->cmdsize % 4 ||
            command->cmdsize > mach->sizeofcmds - used)
            fail("%s: a load command is broken", path);
        used += command->cmdsize;
    }
    if (used != mach->sizeofcmds) fail("%s: the load commands do not add up", path);
}

static const void *find_command(const uint8_t *header, uint32_t kind) {
    for EACH_COMMAND (command, header)
        if (command->cmd == kind) return command;
    return NULL;
}

static const struct dyld_info_command *dyld_info(const uint8_t *header) {
    const void *info = find_command(header, LC_DYLD_INFO_ONLY);
    return info ? info : find_command(header, LC_DYLD_INFO);
}

static const struct segment_command *find_segment(const uint8_t *header, const char *name) {
    for EACH_COMMAND (command, header) {
        const struct segment_command *segment = (const struct segment_command *)command;
        if (command->cmd == LC_SEGMENT && !strncmp(segment->segname, name, sizeof segment->segname)) return segment;
    }
    return NULL;
}

static const char *dylib_name(const struct load_command *command) {
    return (const char *)command + ((const struct dylib_command *)command)->dylib.name.offset;
}

static bool is_dependency(uint32_t kind) {
    return kind == LC_LOAD_DYLIB || kind == LC_LOAD_WEAK_DYLIB || kind == LC_REEXPORT_DYLIB || kind == LC_LOAD_UPWARD_DYLIB;
}

static const struct load_command *dependency(const uint8_t *header, uint64_t ordinal) {
    for EACH_COMMAND (command, header)
        if (is_dependency(command->cmd) && --ordinal == 0) return command;
    return NULL;
}

static const uint8_t *armv7_slice(struct file file, size_t *size) {
    const struct fat_header *fat = (const struct fat_header *)file.bytes;
    *size = file.size;
    if (file.size < sizeof *fat || ntohl(fat->magic) != FAT_MAGIC) return file.bytes;
    const struct fat_arch *slices = (const struct fat_arch *)(fat + 1);
    for (uint32_t i = 0; i < ntohl(fat->nfat_arch) && (const uint8_t *)(slices + i + 1) <= file.bytes + file.size; i++) {
        if (ntohl((uint32_t)slices[i].cputype) != CPU_TYPE_ARM || ntohl((uint32_t)slices[i].cpusubtype) != CPU_SUBTYPE_ARM_V7)
            continue;
        uint32_t offset = ntohl(slices[i].offset), length = ntohl(slices[i].size);
        if (offset > file.size || length > file.size - offset) fail("%s: the armv7 part is cut off", file.path);
        *size = length;
        return file.bytes + offset;
    }
    fail("%s: there is no armv7 part", file.path);
}

static struct library open_library(const char *path) {
    struct library library = {.file = open_file(path)};
    size_t size;
    library.bytes = armv7_slice(library.file, &size);
    check_commands(path, library.bytes, size);
    const struct load_command *identity = find_command(library.bytes, LC_ID_DYLIB);
    if (!identity) fail("%s: the library has no install name", path);
    library.name = dylib_name(identity);
    for EACH_COMMAND (command, library.bytes) {
        const struct segment_command *segment = (const struct segment_command *)command;
        if (command->cmd != LC_SEGMENT) continue;
        const struct segment_command **role = !strcmp(segment->segname, SEG_LINKEDIT)   ? &library.linkedit
                                              : segment->initprot & VM_PROT_WRITE ? &library.data
                                                                                  : &library.text;
        if (*role) fail("%s: %s is one segment more than a cache takes", path, segment->segname);
        if (segment->fileoff > size || segment->filesize > size - segment->fileoff || segment->filesize > segment->vmsize ||
            segment->vmaddr % PAGE_BYTES)
            fail("%s: the segment %s is broken", path, segment->segname);
        *role = segment;
    }
    if (!library.text || !library.data || !library.linkedit) fail("%s: a segment is missing", path);
    if (!dyld_info(library.bytes)) fail("%s: the library has no compressed link-edit data", path);
    if (!find_command(library.bytes, LC_SEGMENT_SPLIT_INFO))
        fail("%s: the library was not linked for a shared cache; %s is not a system path", path, library.name);
    return library;
}

static uint8_t *at(struct cache *cache, uint64_t address) {
    for (int i = 0; i < MAPPINGS; i++) {
        struct cache_mapping *mapping = &cache->mappings[i];
        if (address >= mapping->address && address - mapping->address < mapping->size)
            return cache->file.bytes + mapping->file_offset + (address - mapping->address);
    }
    fail("the address 0x%llx is not in the cache", (unsigned long long)address);
}

static void set_slide(struct cache *cache, uint32_t address, bool slides) {
    uint64_t offset = address - cache->mappings[DATA].address;
    if (address < cache->mappings[DATA].address || offset >= cache->mappings[DATA].size || offset % 4)
        fail("the pointer at 0x%x is not in the cache's data", address);
    uint8_t *byte = &cache->slides[offset / 32], bit = (uint8_t)(1u << (offset / 4 % 8));
    *byte = slides ? *byte | bit : *byte & (uint8_t)~bit;
}

static const uint8_t *find_image(struct cache *cache, const char *name) {
    for (uint32_t i = 0; i < cache->header.images_count; i++)
        if (!strcmp((const char *)cache->file.bytes + cache->images[i].path_offset, name)) return at(cache, cache->images[i].address);
    return NULL;
}

static void match_dependencies(struct cache *cache, uint8_t *image) {
    for EACH_COMMAND (command, image) {
        if (!is_dependency(command->cmd)) continue;
        const uint8_t *source = find_image(cache, dylib_name(command));
        const struct dylib_command *identity = source ? find_command(source, LC_ID_DYLIB) : NULL;
        if (identity) ((struct dylib_command *)command)->dylib.timestamp = identity->dylib.timestamp;
    }
}

static uint32_t image_address(const uint8_t *image) { return find_segment(image, SEG_TEXT)->vmaddr; }

static bool resolve(struct cache *cache, const uint8_t *image, const char *name, unsigned depth, uint32_t *address) {
    struct export found;
    const struct dyld_info_command *info = dyld_info(image);
    if (depth > 32) fail("the re-exports that lead to %s have a loop", name);
    if (info && find_export(cache->file.bytes + info->export_off, info->export_size, name, &found)) {
        if (found.flags & EXPORT_SYMBOL_FLAGS_REEXPORT) {
            const struct load_command *from = dependency(image, found.other);
            const uint8_t *source = from ? find_image(cache, dylib_name(from)) : NULL;
            return source && resolve(cache, source, *found.imported ? found.imported : name, depth + 1, address);
        }
        if ((found.flags & EXPORT_SYMBOL_FLAGS_KIND_MASK) != EXPORT_SYMBOL_FLAGS_KIND_REGULAR)
            fail("%s is thread-local, which iOS 6 has not", name);
        *address = image_address(image) + (uint32_t)found.address;
        return true;
    }
    for EACH_COMMAND (command, image) {
        if (command->cmd != LC_REEXPORT_DYLIB) continue;
        const uint8_t *source = find_image(cache, dylib_name(command));
        if (source && resolve(cache, source, name, depth + 1, address)) return true;
    }
    return false;
}

static uint32_t moved(const struct library *library, uint32_t address) {
    const struct segment_command *segments[] = {library->text, library->data, library->linkedit};
    const uint32_t targets[] = {library->text_address, library->data_address, library->linkedit_address};
    for (int i = 0; i < 3; i++)
        if (address >= segments[i]->vmaddr && address - segments[i]->vmaddr <= segments[i]->vmsize)
            if (address - segments[i]->vmaddr < segments[i]->vmsize || i == 2 || address != segments[i + 1]->vmaddr)
                return targets[i] + (address - segments[i]->vmaddr);
    fail("%s: the address 0x%x is outside the library", library->file.path, address);
}

static const struct segment_command *segment_at(const struct library *library, uint64_t index) {
    for EACH_COMMAND (command, library->bytes)
        if (command->cmd == LC_SEGMENT && index-- == 0) return (const struct segment_command *)command;
    fail("%s: a pointer is in a segment that does not exist", library->file.path);
}

static void rebase_pointer(struct cache *cache, const struct library *library, uint32_t address) {
    uint32_t target = moved(library, address);
    uint32_t *pointer = (uint32_t *)at(cache, target);
    *pointer = moved(library, *pointer & ~1u) | (*pointer & 1u);
    set_slide(cache, target, true);
}

static void rebase_all(struct cache *cache, const struct library *library) {
    const struct dyld_info_command *info = dyld_info(library->bytes);
    const uint8_t *cursor = library->bytes + info->rebase_off, *end = cursor + info->rebase_size;
    uint32_t address = 0;
    while (cursor < end) {
        uint8_t opcode = *cursor & REBASE_OPCODE_MASK, immediate = *cursor & REBASE_IMMEDIATE_MASK;
        uint64_t count = 0, skip = 0;
        cursor++;
        switch (opcode) {
        case REBASE_OPCODE_DONE: return;
        case REBASE_OPCODE_SET_TYPE_IMM:
            if (immediate != REBASE_TYPE_POINTER) fail("%s: the library has pointers in its code", library->file.path);
            break;
        case REBASE_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB:
            address = segment_at(library, immediate)->vmaddr + (uint32_t)read_uleb(&cursor, end);
            break;
        case REBASE_OPCODE_ADD_ADDR_ULEB: address += (uint32_t)read_uleb(&cursor, end); break;
        case REBASE_OPCODE_ADD_ADDR_IMM_SCALED: address += immediate * 4u; break;
        case REBASE_OPCODE_DO_REBASE_IMM_TIMES: count = immediate; break;
        case REBASE_OPCODE_DO_REBASE_ULEB_TIMES: count = read_uleb(&cursor, end); break;
        case REBASE_OPCODE_DO_REBASE_ADD_ADDR_ULEB:
            count = 1;
            skip = read_uleb(&cursor, end);
            break;
        case REBASE_OPCODE_DO_REBASE_ULEB_TIMES_SKIPPING_ULEB:
            count = read_uleb(&cursor, end);
            skip = read_uleb(&cursor, end);
            break;
        default: fail("%s: unknown rebase opcode 0x%x", library->file.path, opcode);
        }
        for (; count; count--, address += 4 + (uint32_t)skip) rebase_pointer(cache, library, address);
    }
}

struct binding {
    uint32_t address;
    int64_t ordinal;
    int64_t addend;
    const char *name;
    bool optional;
};

static const uint8_t *binding_source(struct cache *cache, const struct library *library, const uint8_t *image,
                                     const struct binding *binding) {
    if (binding->ordinal == BIND_SPECIAL_DYLIB_SELF) return image;
    if (binding->ordinal < 0) fail("%s: %s names no library", library->file.path, binding->name);
    const struct load_command *from = dependency(image, (uint64_t)binding->ordinal);
    if (!from) fail("%s: %s names a library that is not listed", library->file.path, binding->name);
    const uint8_t *source = find_image(cache, dylib_name(from));
    if (!source && from->cmd != LC_LOAD_WEAK_DYLIB)
        fail("%s: %s is not in the cache, and a library in the cache cannot need one outside it", library->file.path, dylib_name(from));
    return source;
}

static void bind_pointer(struct cache *cache, const struct library *library, const uint8_t *image, const struct binding *binding) {
    uint32_t target = moved(library, binding->address), address = 0;
    const uint8_t *source = binding_source(cache, library, image, binding);
    bool found = source && resolve(cache, source, binding->name, 0, &address);
    if (!found && !binding->optional) fail("%s: %s is not in the cache", library->file.path, binding->name);
    *(uint32_t *)at(cache, target) = found ? address + (uint32_t)binding->addend : 0;
    set_slide(cache, target, found);
}

static void bind_all(struct cache *cache, const struct library *library, const uint8_t *image, uint32_t offset, uint32_t size, bool lazy) {
    const uint8_t *cursor = library->bytes + offset, *end = cursor + size;
    struct binding binding = {0};
    while (cursor < end) {
        uint8_t opcode = *cursor & BIND_OPCODE_MASK, immediate = *cursor & BIND_IMMEDIATE_MASK;
        uint64_t count = 0, skip = 0;
        cursor++;
        switch (opcode) {
        case BIND_OPCODE_DONE:
            if (!lazy) return;
            break;
        case BIND_OPCODE_SET_DYLIB_ORDINAL_IMM: binding.ordinal = immediate; break;
        case BIND_OPCODE_SET_DYLIB_ORDINAL_ULEB: binding.ordinal = (int64_t)read_uleb(&cursor, end); break;
        case BIND_OPCODE_SET_DYLIB_SPECIAL_IMM: binding.ordinal = immediate ? (int8_t)(BIND_OPCODE_MASK | immediate) : 0; break;
        case BIND_OPCODE_SET_SYMBOL_TRAILING_FLAGS_IMM:
            binding.optional = immediate & BIND_SYMBOL_FLAGS_WEAK_IMPORT;
            binding.name = read_name(&cursor, end);
            break;
        case BIND_OPCODE_SET_TYPE_IMM:
            if (immediate != BIND_TYPE_POINTER) fail("%s: the library binds its code", library->file.path);
            break;
        case BIND_OPCODE_SET_ADDEND_SLEB: binding.addend = read_sleb(&cursor, end); break;
        case BIND_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB:
            binding.address = segment_at(library, immediate)->vmaddr + (uint32_t)read_uleb(&cursor, end);
            break;
        case BIND_OPCODE_ADD_ADDR_ULEB: binding.address += (uint32_t)read_uleb(&cursor, end); break;
        case BIND_OPCODE_DO_BIND: count = 1; break;
        case BIND_OPCODE_DO_BIND_ADD_ADDR_ULEB:
            count = 1;
            skip = read_uleb(&cursor, end);
            break;
        case BIND_OPCODE_DO_BIND_ADD_ADDR_IMM_SCALED:
            count = 1;
            skip = immediate * 4u;
            break;
        case BIND_OPCODE_DO_BIND_ULEB_TIMES_SKIPPING_ULEB:
            count = read_uleb(&cursor, end);
            skip = read_uleb(&cursor, end);
            break;
        default: fail("%s: unknown bind opcode 0x%x", library->file.path, opcode);
        }
        for (; count; count--, binding.address += 4 + (uint32_t)skip) bind_pointer(cache, library, image, &binding);
    }
}

static uint32_t thumb_immediate(const uint16_t *code) {
    return (code[0] & 0xfu) << 12 | (code[0] >> 10 & 1u) << 11 | (code[1] >> 12 & 7u) << 8 | (code[1] & 0xffu);
}

static void set_thumb_immediate(uint16_t *code, uint32_t value) {
    code[0] = (uint16_t)((code[0] & 0xfbf0) | (value >> 12 & 0xf) | (value >> 11 & 1) << 10);
    code[1] = (uint16_t)((code[1] & 0x8f00) | (value >> 8 & 7) << 12 | (value & 0xff));
}

static uint32_t arm_immediate(uint32_t code) { return (code >> 4 & 0xf000) | (code & 0xfff); }

static uint32_t with_arm_immediate(uint32_t code, uint32_t value) {
    return (code & 0xfff0f000) | (value & 0xf000) << 4 | (value & 0xfff);
}

static void move_reference(const struct library *library, uint8_t *place, uint8_t kind, uint32_t distance) {
    uint32_t low = (kind & 0xfu) << 12, word;
    memcpy(&word, place, sizeof word);
    uint16_t halves[2];
    memcpy(halves, place, sizeof halves);
    if (kind == 1) {
        word += distance;
    } else if (kind == 5) {
        set_thumb_immediate(halves, (thumb_immediate(halves) + distance) & 0xffff);
        memcpy(&word, halves, sizeof word);
    } else if (kind == 6) {
        word = with_arm_immediate(word, (arm_immediate(word) + distance) & 0xffff);
    } else if (kind >> 4 == 1) {
        set_thumb_immediate(halves, ((thumb_immediate(halves) << 16 | low) + distance) >> 16);
        memcpy(&word, halves, sizeof word);
    } else if (kind >> 4 == 2) {
        word = with_arm_immediate(word, ((arm_immediate(word) << 16 | low) + distance) >> 16);
    } else {
        fail("%s: unknown kind %u of reference between code and data", library->file.path, kind);
    }
    memcpy(place, &word, sizeof word);
}

static void move_references(struct cache *cache, const struct library *library) {
    const struct linkedit_data_command *split = find_command(library->bytes, LC_SEGMENT_SPLIT_INFO);
    const uint8_t *cursor = library->bytes + split->dataoff, *end = cursor + split->datasize;
    uint32_t distance = (library->data_address - library->data->vmaddr) - (library->text_address - library->text->vmaddr);
    while (cursor < end && *cursor) {
        uint8_t kind = *cursor++;
        uint32_t offset = 0;
        for (uint64_t step; (step = read_uleb(&cursor, end));) {
            offset += (uint32_t)step;
            if (offset > library->text->filesize - 4) fail("%s: a reference to data is outside the code", library->file.path);
            move_reference(library, at(cache, library->text_address + offset), kind, distance);
        }
    }
}

static void move_exports(const struct library *library, struct dyld_info_command *info, uint8_t *linkedit) {
    struct exports exports = read_exports(library->bytes + info->export_off, info->export_size);
    for (size_t i = 0; i < exports.count; i++) {
        struct export *entry = &exports.entries[i];
        if (entry->flags & EXPORT_SYMBOL_FLAGS_REEXPORT) continue;
        entry->address = moved(library, library->text->vmaddr + (uint32_t)entry->address) - library->text_address;
    }
    size_t size;
    uint8_t *bytes = write_exports(exports, &size);
    memcpy(linkedit + library->linkedit->filesize, bytes, size);
    info->export_off = library->linkedit->fileoff + library->linkedit->filesize;
    info->export_size = (uint32_t)size;
    free(bytes);
    free_exports(exports);
}

static size_t moved_exports_limit(const struct library *library) {
    const struct dyld_info_command *info = dyld_info(library->bytes);
    struct exports exports = read_exports(library->bytes + info->export_off, info->export_size);
    size_t limit = info->export_size + exports.count * 64;
    free_exports(exports);
    return limit;
}

static void move_symbols(const struct library *library, const struct symtab_command *symtab, uint8_t *linkedit) {
    struct nlist *symbols = (struct nlist *)(linkedit + (symtab->symoff - library->linkedit->fileoff));
    for (uint32_t i = 0; i < symtab->nsyms; i++)
        if (!(symbols[i].n_type & N_STAB) && (symbols[i].n_type & N_TYPE) == N_SECT)
            symbols[i].n_value = moved(library, symbols[i].n_value);
}

static void shift(uint32_t *offset, uint32_t distance) {
    if (*offset) *offset += distance;
}

static void shift_linkedit(uint8_t *header, uint32_t distance) {
    for EACH_COMMAND (command, header) {
        if (command->cmd == LC_SYMTAB) {
            struct symtab_command *symtab = (struct symtab_command *)command;
            shift(&symtab->symoff, distance);
            shift(&symtab->stroff, distance);
        } else if (command->cmd == LC_DYSYMTAB) {
            struct dysymtab_command *symtab = (struct dysymtab_command *)command;
            shift(&symtab->tocoff, distance);
            shift(&symtab->modtaboff, distance);
            shift(&symtab->extrefsymoff, distance);
            shift(&symtab->indirectsymoff, distance);
            shift(&symtab->extreloff, distance);
            shift(&symtab->locreloff, distance);
        } else if (command->cmd == LC_DYLD_INFO || command->cmd == LC_DYLD_INFO_ONLY) {
            struct dyld_info_command *info = (struct dyld_info_command *)command;
            info->rebase_off = info->rebase_size = 0;
            shift(&info->bind_off, distance);
            shift(&info->weak_bind_off, distance);
            shift(&info->lazy_bind_off, distance);
            shift(&info->export_off, distance);
        } else if (command->cmd == LC_CODE_SIGNATURE || command->cmd == LC_SEGMENT_SPLIT_INFO || command->cmd == LC_FUNCTION_STARTS ||
                   command->cmd == LC_DATA_IN_CODE || command->cmd == LC_DYLIB_CODE_SIGN_DRS) {
            shift(&((struct linkedit_data_command *)command)->dataoff, distance);
        }
    }
}

static uint32_t file_offset(const struct cache *cache, const struct library *library, uint32_t address, int mapping) {
    if (mapping == ADDED_TEXT) return address - library->text_address;
    return (uint32_t)(cache->mappings[mapping].file_offset + (address - cache->mappings[mapping].address));
}

static void move_segments(struct cache *cache, const struct library *library, uint8_t *image) {
    for EACH_COMMAND (command, image) {
        struct segment_command *segment = (struct segment_command *)command;
        if (command->cmd != LC_SEGMENT) continue;
        int mapping = !strcmp(segment->segname, SEG_LINKEDIT) ? LINKEDIT : segment->initprot & VM_PROT_WRITE ? DATA : ADDED_TEXT;
        struct section *sections = (struct section *)(segment + 1);
        for (uint32_t i = 0; i < segment->nsects; i++) {
            uint32_t address = segment->vmaddr == library->data->vmaddr
                                   ? library->data_address + (sections[i].addr - library->data->vmaddr)
                                   : library->text_address + (sections[i].addr - library->text->vmaddr);
            sections[i].addr = address;
            if (sections[i].offset) sections[i].offset = file_offset(cache, library, address, mapping);
        }
        segment->vmaddr = moved(library, segment->vmaddr);
        segment->fileoff = file_offset(cache, library, segment->vmaddr, mapping);
        if (mapping != LINKEDIT) segment->filesize = segment->vmsize;
    }
}

static void place_library(struct cache *cache, const struct library *library) {
    uint8_t *text = at(cache, library->text_address), *linkedit = at(cache, library->linkedit_address);
    memcpy(text, library->bytes + library->text->fileoff, library->text->filesize);
    memcpy(at(cache, library->data_address), library->bytes + library->data->fileoff, library->data->filesize);
    memcpy(linkedit, library->bytes + library->linkedit->fileoff, library->linkedit->filesize);
    struct dyld_info_command *info = (struct dyld_info_command *)dyld_info(text);
    const struct symtab_command *symtab = find_command(text, LC_SYMTAB);
    move_exports(library, info, linkedit);
    if (symtab) move_symbols(library, symtab, linkedit);
    move_references(cache, library);
    shift_linkedit(text, file_offset(cache, library, library->linkedit_address, LINKEDIT) - library->linkedit->fileoff);
    struct segment_command *segment = (struct segment_command *)find_segment(text, SEG_LINKEDIT);
    segment->filesize = library->linkedit->filesize + info->export_size;
    segment->vmsize = (uint32_t)round_up(segment->filesize, PAGE_BYTES);
    move_segments(cache, library, text);
    ((struct mach_header *)text)->flags |= MH_DYLIB_IN_CACHE;
}

static const struct library *library_named(const struct library *libraries, size_t count, const char *name) {
    for (size_t i = 0; i < count; i++)
        if (!strcmp(libraries[i].name, name)) return &libraries[i];
    fail("%s is not among the added libraries", name);
}

static uint64_t dependency_count(const uint8_t *header) {
    uint64_t count = 0;
    for EACH_COMMAND (command, header) count += is_dependency(command->cmd);
    return count;
}

static struct exports reachable_exports(const uint8_t *trie, size_t size) {
    struct exports all = read_exports(trie, size), kept = {0};
    for (size_t i = 0; i < all.count; i++) {
        struct export entry;
        bool repeated = kept.count && !strcmp(kept.entries[kept.count - 1].name, all.entries[i].name);
        if (repeated || !find_export(trie, size, all.entries[i].name, &entry)) {
            free(all.entries[i].name);
            continue;
        }
        entry.name = all.entries[i].name;
        kept.entries = grow(kept.entries, kept.count, sizeof entry);
        kept.entries[kept.count++] = entry;
    }
    free(all.entries);
    return kept;
}

static void join_exports(struct cache *cache, struct reexport *reexport, const struct library *library) {
    const uint8_t *image = find_image(cache, reexport->system);
    if (!image) fail("%s is not in the cache", reexport->system);
    const struct dyld_info_command *info = dyld_info(image), *added_info = dyld_info(library->bytes);
    if (!info) fail("%s has no compressed link-edit data", reexport->system);
    struct exports exports = reachable_exports(cache->file.bytes + info->export_off, info->export_size);
    struct exports added = read_exports(library->bytes + added_info->export_off, added_info->export_size);
    uint64_t ordinal = dependency_count(image) + 1;
    for (size_t i = 0; i < added.count; i++) {
        uint32_t address;
        if (resolve(cache, image, added.entries[i].name, 0, &address)) continue;
        exports.entries = grow(exports.entries, exports.count, sizeof *exports.entries);
        exports.entries[exports.count++] =
            (struct export){added.entries[i].name, EXPORT_SYMBOL_FLAGS_REEXPORT, 0, ordinal, ""};
        added.entries[i].name = NULL;
    }
    sort_exports(exports);
    reexport->exports = write_exports(exports, &reexport->exports_size);
    free_exports(exports);
    free_exports(added);
}

static void add_reexport(struct cache *cache, const struct reexport *reexport) {
    uint8_t *image = (uint8_t *)find_image(cache, reexport->system);
    const uint8_t *library = find_image(cache, reexport->library);
    struct mach_header *mach = (struct mach_header *)image;
    uint32_t end = sizeof *mach + mach->sizeofcmds, size = (uint32_t)round_up(sizeof(struct dylib_command) + strlen(reexport->library) + 1, 4);
    uint32_t base = image_address(image), room = UINT32_MAX;
    for EACH_COMMAND (command, image) {
        const struct segment_command *segment = (const struct segment_command *)command;
        const struct section *sections = (const struct section *)(segment + 1);
        if (command->cmd != LC_SEGMENT || segment->vmaddr != base) continue;
        for (uint32_t i = 0; i < segment->nsects; i++)
            if (sections[i].size && sections[i].addr - base < room) room = sections[i].addr - base;
    }
    if (room == UINT32_MAX || room < end || room - end < size) fail("%s has no room for one more load command", reexport->system);
    struct dylib_command command = *(const struct dylib_command *)find_command(library, LC_ID_DYLIB);
    command.cmd = LC_LOAD_UPWARD_DYLIB;
    command.cmdsize = size;
    command.dylib.name.offset = sizeof command;
    memset(image + end, 0, size);
    memcpy(image + end, &command, sizeof command);
    strcpy((char *)image + end + sizeof command, reexport->library);
    mach->ncmds++;
    mach->sizeofcmds += size;
    memcpy(at(cache, reexport->exports_address), reexport->exports, reexport->exports_size);
    struct dyld_info_command *info = (struct dyld_info_command *)dyld_info(image);
    info->export_off = (uint32_t)(cache->mappings[LINKEDIT].file_offset + (reexport->exports_address - cache->mappings[LINKEDIT].address));
    info->export_size = (uint32_t)reexport->exports_size;
}

static void bound_linkedit(struct cache *cache, uint32_t end) {
    for (uint32_t i = 0; i < cache->header.images_count; i++) {
        struct segment_command *segment = (struct segment_command *)find_segment(at(cache, cache->images[i].address), SEG_LINKEDIT);
        if (!segment || segment->vmaddr >= end || segment->vmsize <= end - segment->vmaddr) continue;
        segment->vmsize = segment->filesize = end - segment->vmaddr;
    }
}

static void read_slides(struct cache *cache, const struct cache_slide *slide, uint64_t size) {
    const uint16_t *pages = (const uint16_t *)((const uint8_t *)slide + slide->pages_offset);
    const uint8_t *entries = (const uint8_t *)slide + slide->entries_offset;
    if (slide->version != 1 || slide->entries_size != SLIDE_ENTRY || slide->pages_offset + slide->pages_count * 2ull > size ||
        slide->entries_offset + slide->entries_count * (uint64_t)SLIDE_ENTRY > size)
        fail("the slide information of the cache is of another kind");
    for (uint32_t i = 0; i < slide->pages_count; i++) {
        if (pages[i] >= slide->entries_count) fail("the slide information of the cache is broken");
        memcpy(cache->slides + i * SLIDE_ENTRY, entries + pages[i] * SLIDE_ENTRY, SLIDE_ENTRY);
    }
}

static uint32_t hash_entry(const uint8_t *entry) {
    uint32_t hash = 2166136261u;
    for (int i = 0; i < SLIDE_ENTRY; i++) hash = (hash ^ entry[i]) * 16777619u;
    return hash;
}

static uint64_t slide_limit(uint32_t pages) { return round_up(sizeof(struct cache_slide) + pages * 2ull, 4) + pages * (uint64_t)SLIDE_ENTRY; }

static uint64_t write_slides(const struct cache *cache, uint32_t pages, uint8_t *out) {
    struct cache_slide *slide = (struct cache_slide *)out;
    *slide = (struct cache_slide){1, sizeof *slide, pages, (uint32_t)round_up(sizeof *slide + pages * 2ull, 4), 0, SLIDE_ENTRY};
    uint16_t *index = (uint16_t *)(out + slide->pages_offset);
    uint8_t *entries = out + slide->entries_offset;
    uint32_t slots = 1;
    while (slots < pages * 2) slots *= 2;
    uint32_t *table = allocate(slots * sizeof *table);
    for (uint32_t i = 0; i < pages; i++) {
        const uint8_t *entry = cache->slides + i * SLIDE_ENTRY;
        uint32_t slot = hash_entry(entry) & (slots - 1);
        while (table[slot] && memcmp(entries + (table[slot] - 1) * SLIDE_ENTRY, entry, SLIDE_ENTRY)) slot = (slot + 1) & (slots - 1);
        if (!table[slot]) {
            if (slide->entries_count > UINT16_MAX) fail("the cache has too much data to slide");
            memcpy(entries + slide->entries_count * SLIDE_ENTRY, entry, SLIDE_ENTRY);
            table[slot] = ++slide->entries_count;
        }
        index[i] = (uint16_t)(table[slot] - 1);
    }
    free(table);
    return slide->entries_offset + slide->entries_count * (uint64_t)SLIDE_ENTRY;
}

static void check_cache(struct file file, const struct cache_header *header, const struct cache_mapping *mappings) {
    if (file.size < 8192 || memcmp(header->magic, "dyld_v1   armv7", 16)) fail("%s: not a shared cache of armv7", file.path);
    if (header->mapping_offset != sizeof *header || header->mapping_count != 3 || !header->slide_size)
        fail("%s: the cache has another layout", file.path);
    static const uint32_t protections[] = {VM_PROT_READ | VM_PROT_EXECUTE, VM_PROT_READ | VM_PROT_WRITE, VM_PROT_READ};
    for (int i = 0; i < 3; i++) {
        if (mappings[i].protection != protections[i] || mappings[i].address % PAGE_BYTES || mappings[i].size % PAGE_BYTES ||
            mappings[i].file_offset + mappings[i].size > file.size || mappings[i].address - mappings[0].address != mappings[i].file_offset ||
            (i && mappings[i].address != mappings[i - 1].address + mappings[i - 1].size))
            fail("%s: the mapping %d has another layout", file.path, i);
    }
}

static void extend(const char *input, const char *output, struct library *libraries, size_t library_count,
                   struct reexport *reexports, size_t reexport_count) {
    struct file source = open_file(input);
    const struct cache_header *old = (const struct cache_header *)source.bytes;
    const struct cache_mapping *was = (const struct cache_mapping *)(source.bytes + sizeof *old);
    check_cache(source, old, was);
    uint64_t text = 0, data = 0, linkedit = 0;
    for (size_t i = 0; i < library_count; i++) {
        text += round_up(libraries[i].text->vmsize, PAGE_BYTES);
        data += round_up(libraries[i].data->vmsize, PAGE_BYTES);
    }
    struct cache cache = {.file = source, .header = *old, .images = (const struct cache_image *)(source.bytes + old->images_offset)};
    memcpy(cache.mappings, was, old->mapping_count * sizeof *was);
    for (size_t i = 0; i < reexport_count; i++) {
        for (size_t j = 0; j < i; j++)
            if (!strcmp(reexports[i].system, reexports[j].system)) fail("%s is given two libraries", reexports[i].system);
        join_exports(&cache, &reexports[i], library_named(libraries, library_count, reexports[i].library));
    }
    const struct cache_mapping *was_last = &was[LINKEDIT];
    uint64_t address = was_last->address + was_last->size, rest_was = was_last->file_offset + was_last->size;
    cache.mappings[DATA].size = address + data - was[DATA].address;
    cache.mappings[LINKEDIT] = (struct cache_mapping){address + data, 0, rest_was + data, VM_PROT_READ, VM_PROT_READ};
    uint32_t text_address = 0, data_address = (uint32_t)address;
    for (size_t i = 0; i < library_count; i++) {
        libraries[i].text_address = text_address;
        libraries[i].data_address = data_address;
        libraries[i].linkedit_address = (uint32_t)(cache.mappings[LINKEDIT].address + linkedit);
        text_address += (uint32_t)round_up(libraries[i].text->vmsize, PAGE_BYTES);
        data_address += (uint32_t)round_up(libraries[i].data->vmsize, PAGE_BYTES);
        linkedit += round_up(libraries[i].linkedit->filesize + moved_exports_limit(&libraries[i]), PAGE_BYTES);
    }
    for (size_t i = 0; i < reexport_count; i++) {
        reexports[i].exports_address = (uint32_t)(cache.mappings[LINKEDIT].address + linkedit);
        linkedit += round_up(reexports[i].exports_size, sizeof(uint64_t));
    }
    uint64_t images_at = linkedit;
    linkedit += (old->images_count + library_count) * sizeof(struct cache_image);
    uint64_t names_at = linkedit;
    for (size_t i = 0; i < library_count; i++) linkedit += strlen(libraries[i].name) + 1;
    uint32_t pages = (uint32_t)(cache.mappings[DATA].size / PAGE_BYTES);
    uint64_t slide_at = round_up(linkedit, PAGE_BYTES);
    cache.mappings[LINKEDIT].size = round_up(slide_at + slide_limit(pages), PAGE_BYTES);
    const struct cache_mapping *end = &cache.mappings[LINKEDIT];
    cache.mappings[ADDED_TEXT] = (struct cache_mapping){end->address + end->size, text, end->file_offset + end->size,
                                                        VM_PROT_READ | VM_PROT_EXECUTE, VM_PROT_READ | VM_PROT_EXECUTE};
    for (size_t i = 0; i < library_count; i++) libraries[i].text_address += (uint32_t)cache.mappings[ADDED_TEXT].address;
    uint64_t rest_at = cache.mappings[ADDED_TEXT].file_offset + text;
    uint64_t rest = source.size - rest_was, signature = source.size - old->signature_offset;
    uint64_t address_end = cache.mappings[ADDED_TEXT].address + text + round_up(signature, PAGE_BYTES);
    if (address_end >= READ_ONLY_END) fail("the libraries are %llu bytes too large for the cache", (unsigned long long)(address_end - READ_ONLY_END));

    cache.file = create_file(output, (size_t)(rest_at + rest));
    memcpy(cache.file.bytes, source.bytes, (size_t)rest_was);
    memcpy(cache.file.bytes + rest_at, source.bytes + rest_was, (size_t)rest);

    uint8_t *added = cache.file.bytes + cache.mappings[LINKEDIT].file_offset;
    struct cache_image *images = (struct cache_image *)(added + images_at);
    memcpy(images, source.bytes + old->images_offset, old->images_count * sizeof *images);
    for (size_t i = 0; i < library_count; i++) {
        strcpy((char *)added + names_at, libraries[i].name);
        images[old->images_count + i] = (struct cache_image){
            libraries[i].text_address, 0, 0, (uint32_t)(cache.mappings[LINKEDIT].file_offset + names_at), 0};
        names_at += strlen(libraries[i].name) + 1;
    }
    cache.images = images;
    cache.header.images_offset = (uint32_t)(cache.mappings[LINKEDIT].file_offset + images_at);
    cache.header.mapping_count = MAPPINGS;
    cache.header.signature_offset += rest_at - rest_was;
    if (cache.header.locals_offset) cache.header.locals_offset += rest_at - rest_was;
    cache.slides = allocate(pages * (size_t)SLIDE_ENTRY);
    read_slides(&cache, (const struct cache_slide *)(source.bytes + old->slide_offset), old->slide_size);

    bound_linkedit(&cache, (uint32_t)address);
    for (size_t i = 0; i < library_count; i++) place_library(&cache, &libraries[i]);
    cache.header.images_count += (uint32_t)library_count;
    for (size_t i = 0; i < reexport_count; i++) add_reexport(&cache, &reexports[i]);
    for (size_t i = 0; i < library_count; i++) {
        uint8_t *image = at(&cache, libraries[i].text_address);
        const struct dyld_info_command *info = dyld_info(libraries[i].bytes);
        match_dependencies(&cache, image);
        rebase_all(&cache, &libraries[i]);
        bind_all(&cache, &libraries[i], image, info->bind_off, info->bind_size, false);
        bind_all(&cache, &libraries[i], image, info->lazy_bind_off, info->lazy_bind_size, true);
    }
    cache.header.slide_offset = cache.mappings[LINKEDIT].file_offset + slide_at;
    cache.header.slide_size = write_slides(&cache, pages, added + slide_at);
    memcpy(cache.file.bytes, &cache.header, sizeof cache.header);
    memcpy(cache.file.bytes + sizeof cache.header, cache.mappings, sizeof cache.mappings);
    for (size_t i = 0; i < reexport_count; i++) free(reexports[i].exports);
    free(cache.slides);
    close_file(cache.file);
}

int main(int count, char **arguments) {
    if (count < 4) fail("usage: revenant-cache CACHE NEW_CACHE LIBRARY... [SYSTEM_LIBRARY=LIBRARY_NAME]...");
    struct library *libraries = allocate((size_t)count * sizeof *libraries);
    struct reexport *reexports = allocate((size_t)count * sizeof *reexports);
    size_t library_count = 0, reexport_count = 0;
    for (int i = 3; i < count; i++) {
        char *separator = strchr(arguments[i], '=');
        if (separator) {
            *separator = 0;
            reexports[reexport_count++] = (struct reexport){.system = arguments[i], .library = separator + 1};
        } else {
            libraries[library_count++] = open_library(arguments[i]);
        }
    }
    extend(arguments[1], arguments[2], libraries, library_count, reexports, reexport_count);
    return 0;
}
