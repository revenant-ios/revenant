#include "support.h"
#include "watch.h"

#include <CommonCrypto/CommonDigest.h>
#include <CoreFoundation/CoreFoundation.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <fts.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

enum {
    MACHO_MAGIC = 0xfeedface,
    FAT_MAGIC = 0xcafebabe,
    CPU_ARM = 12,
    LC_LOAD_DYLIB = 0xc,
    LC_CODE_SIGNATURE = 0x1d,
    LC_LOAD_WEAK_DYLIB = 0x80000018,
    LC_REEXPORT_DYLIB = 0x8000001f,
    LC_LAZY_LOAD_DYLIB = 0x20,
    LC_ENCRYPTION_INFO = 0x21,
    LC_VERSION_MIN_IPHONEOS = 0x25,
    LC_BUILD_VERSION = 0x32,
    LC_LOAD_UPWARD_DYLIB = 0x80000023,
    SIGNATURE_MAGIC = 0xfade0cc0,
    DIRECTORY_MAGIC = 0xfade0c02,
    HASH_SHA1 = 1,
    HASH_SHA256 = 2,
};

struct macho_header {
    uint32_t magic, cpu_type, cpu_subtype, file_type, command_count, command_bytes, flags;
};

struct code_directory {
    uint32_t magic, length, version, flags, hash_offset, identifier_offset, special_slots, code_slots, code_limit;
    uint8_t hash_size, hash_type, platform, page_shift;
};

struct slice {
    uint8_t *bytes;
    size_t size;
};

struct change {
    const char *from, *to;
};

struct plan {
    struct change *changes;
    const char *except;
    int count;
    uint32_t release;
};

static bool names_library(uint32_t command) {
    return command == LC_LOAD_DYLIB || command == LC_LOAD_WEAK_DYLIB || command == LC_REEXPORT_DYLIB ||
           command == LC_LAZY_LOAD_DYLIB || command == LC_LOAD_UPWARD_DYLIB;
}

static uint32_t word_at(const uint8_t *bytes, size_t offset) {
    uint32_t word;
    memcpy(&word, bytes + offset, sizeof word);
    return word;
}

static void hash_directory(const char *path, struct slice slice, uint8_t *bytes, size_t room, size_t changed_end) {
    struct code_directory directory;
    if (room < sizeof directory) fail("%s: the code directory is cut off", path);
    memcpy(&directory, bytes, sizeof directory);
    uint32_t slots = ntohl(directory.code_slots), limit = ntohl(directory.code_limit), hashes = ntohl(directory.hash_offset);
    if (directory.page_shift < 12 || directory.page_shift > 16 || limit > slice.size ||
        (uint64_t)hashes + (uint64_t)slots * directory.hash_size > room)
        fail("%s: the code directory does not describe this file", path);
    size_t page = (size_t)1 << directory.page_shift;
    for (uint32_t slot = 0; slot < slots && slot * page < changed_end; slot++) {
        size_t start = slot * page;
        size_t size = limit - start < page ? limit - start : page;
        uint8_t digest[CC_SHA256_DIGEST_LENGTH];
        if (directory.hash_type == HASH_SHA1 && directory.hash_size == CC_SHA1_DIGEST_LENGTH)
            CC_SHA1(slice.bytes + start, (CC_LONG)size, digest);
        else if (directory.hash_type == HASH_SHA256 && directory.hash_size == CC_SHA256_DIGEST_LENGTH)
            CC_SHA256(slice.bytes + start, (CC_LONG)size, digest);
        else
            fail("%s: the code directory uses the unknown hash %u", path, directory.hash_type);
        memcpy(bytes + hashes + slot * directory.hash_size, digest, directory.hash_size);
    }
}

static void hash_signature(const char *path, struct slice slice, uint32_t offset, uint32_t size, size_t changed_end) {
    if ((uint64_t)offset + size > slice.size || size < 12) fail("%s: the signature is cut off", path);
    uint8_t *signature = slice.bytes + offset;
    if (ntohl(word_at(signature, 0)) != SIGNATURE_MAGIC) fail("%s: the signature has an unknown form", path);
    uint32_t count = ntohl(word_at(signature, 8));
    if (count > (size - 12) / 8) fail("%s: the signature is cut off", path);
    for (uint32_t i = 0; i < count; i++) {
        uint32_t at = ntohl(word_at(signature, 12 + 8 * i + 4));
        if ((uint64_t)at + 8 > size) fail("%s: the signature is cut off", path);
        if (ntohl(word_at(signature, at)) == DIRECTORY_MAGIC) hash_directory(path, slice, signature + at, size - at, changed_end);
    }
}

static uint32_t built_with(const uint8_t *commands, uint32_t count, size_t size) {
    size_t at = 0;
    for (uint32_t i = 0; i < count && at + 8 <= size; i++) {
        uint32_t command = word_at(commands, at), bytes = word_at(commands, at + 4);
        if (bytes < 8 || bytes > size - at) break;
        if (command == LC_VERSION_MIN_IPHONEOS && bytes >= 16) return word_at(commands, at + 12);
        if (command == LC_BUILD_VERSION && bytes >= 24) return word_at(commands, at + 16);
        at += bytes;
    }
    return 0;
}

static bool names_library_under(const char *prefix, const uint8_t *commands, uint32_t count, size_t size) {
    size_t at = 0, length = strlen(prefix);
    for (uint32_t i = 0; i < count && at + 8 <= size; i++) {
        uint32_t command = word_at(commands, at), bytes = word_at(commands, at + 4);
        if (bytes < 8 || bytes > size - at) break;
        if (names_library(command) && bytes >= 24) {
            uint32_t name_at = word_at(commands, at + 8);
            if (name_at < bytes && bytes - name_at > length && !memcmp(commands + at + name_at, prefix, length)) return true;
        }
        at += bytes;
    }
    return false;
}

static bool retarget_slice(const char *path, struct slice slice, const struct plan *plan) {
    struct macho_header macho;
    if (slice.size < sizeof macho) return false;
    memcpy(&macho, slice.bytes, sizeof macho);
    if (macho.magic != MACHO_MAGIC || macho.cpu_type != CPU_ARM) return false;
    size_t end = sizeof macho + (size_t)macho.command_bytes;
    if (end > slice.size) fail("%s: the load commands are cut off", path);
    if (built_with(slice.bytes + sizeof macho, macho.command_count, macho.command_bytes) <= plan->release) return false;
    if (plan->except && names_library_under(plan->except, slice.bytes + sizeof macho, macho.command_count, macho.command_bytes)) return false;
    uint32_t signature_offset = 0, signature_size = 0;
    bool changed = false, encrypted = false;
    size_t at = sizeof macho;
    for (uint32_t i = 0; i < macho.command_count; i++) {
        if (at + 8 > end) fail("%s: the load commands are cut off", path);
        uint32_t command = word_at(slice.bytes, at), bytes = word_at(slice.bytes, at + 4);
        if (bytes < 8 || bytes > end - at) fail("%s: the load commands are cut off", path);
        if (command == LC_CODE_SIGNATURE && bytes >= 16) {
            signature_offset = word_at(slice.bytes, at + 8);
            signature_size = word_at(slice.bytes, at + 12);
        }
        if (command == LC_ENCRYPTION_INFO && bytes >= 20 && word_at(slice.bytes, at + 16)) encrypted = true;
        if (names_library(command) && bytes >= 24) {
            uint32_t name_at = word_at(slice.bytes, at + 8);
            if (name_at < 24 || name_at >= bytes) fail("%s: a library name is cut off", path);
            char *name = (char *)slice.bytes + at + name_at;
            size_t room = bytes - name_at;
            if (!memchr(name, 0, room)) fail("%s: a library name is cut off", path);
            for (int c = 0; c < plan->count; c++) {
                if (strcmp(name, plan->changes[c].from)) continue;
                size_t length = strlen(plan->changes[c].to);
                if (length >= room) fail("%s: %s does not fit in the place of %s", path, plan->changes[c].to, plan->changes[c].from);
                memset(name, 0, room);
                memcpy(name, plan->changes[c].to, length);
                changed = true;
                break;
            }
        }
        at += bytes;
    }
    if (changed && encrypted) fail("%s: the program is encrypted", path);
    if (changed && signature_size) hash_signature(path, slice, signature_offset, signature_size, end);
    return changed;
}

static bool retarget_bytes(const char *path, uint8_t *bytes, size_t size, const struct plan *plan) {
    if (size < 8 || ntohl(word_at(bytes, 0)) != FAT_MAGIC) return retarget_slice(path, (struct slice){bytes, size}, plan);
    uint32_t count = ntohl(word_at(bytes, 4));
    if (count > (size - 8) / 20) return false;
    bool changed = false;
    for (uint32_t i = 0; i < count; i++) {
        uint32_t offset = ntohl(word_at(bytes, 8 + 20 * i + 8)), length = ntohl(word_at(bytes, 8 + 20 * i + 12));
        if ((uint64_t)offset + length > size) fail("%s: a slice is cut off", path);
        if (retarget_slice(path, (struct slice){bytes + offset, length}, plan)) changed = true;
    }
    return changed;
}

static void write_beside(const char *path, const uint8_t *bytes, size_t size, const struct stat *status) {
    size_t length = strlen(path) + sizeof ".XXXXXX";
    char *beside = allocate(length);
    snprintf(beside, length, "%s.XXXXXX", path);
    int descriptor = mkstemp(beside);
    if (descriptor < 0) fail("%s: %s", beside, strerror(errno));
    bool ok = fchown(descriptor, status->st_uid, status->st_gid) == 0 && fchmod(descriptor, status->st_mode & 07777) == 0;
    for (size_t done = 0; ok && done < size;) {
        ssize_t wrote = write(descriptor, bytes + done, size - done);
        if (wrote > 0) done += (size_t)wrote;
        else if (errno != EINTR) ok = false;
    }
    ok = ok && fsync(descriptor) == 0;
    ok = close(descriptor) == 0 && ok;
    if (!ok || rename(beside, path) < 0) {
        int error = errno;
        unlink(beside);
        fail("%s: %s", path, strerror(error));
    }
    free(beside);
}

static bool report(const char *path) {
    fprintf(stderr, "%s: %s: %s\n", getprogname(), path, strerror(errno));
    return false;
}

static bool is_program(const char *path) {
    uint32_t magic = 0;
    int descriptor = open(path, O_RDONLY);
    if (descriptor < 0) return report(path);
    ssize_t got = read(descriptor, &magic, sizeof magic);
    close(descriptor);
    return got == (ssize_t)sizeof magic && (magic == MACHO_MAGIC || ntohl(magic) == FAT_MAGIC);
}

static void retarget_file(const char *path, const struct stat *status, const struct plan *plan) {
    struct file file = open_file(path);
    uint8_t *bytes = allocate(file.size);
    memcpy(bytes, file.bytes, file.size);
    size_t size = file.size;
    close_file(file);
    if (retarget_bytes(path, bytes, size, plan)) {
        write_beside(path, bytes, size, status);
        puts(path);
    }
    free(bytes);
}

static bool retarget_apart(const char *path, const struct stat *status, const struct plan *plan) {
    fflush(stdout);
    pid_t child = fork();
    if (child < 0) return report(path);
    if (child == 0) {
        retarget_file(path, status, plan);
        exit(0);
    }
    int result;
    while (waitpid(child, &result, 0) < 0)
        if (errno != EINTR) return report(path);
    return WIFEXITED(result) && WEXITSTATUS(result) == 0;
}

static bool retarget_tree(char *root, const struct plan *plan) {
    char *roots[] = {root, NULL};
    FTS *tree = fts_open(roots, FTS_PHYSICAL | FTS_COMFOLLOW | FTS_NOCHDIR, NULL);
    if (!tree) return report(root);
    bool ok = true;
    for (FTSENT *entry; (entry = fts_read(tree));) {
        if (entry->fts_info == FTS_F) {
            if (is_program(entry->fts_path) && !retarget_apart(entry->fts_path, entry->fts_statp, plan)) ok = false;
        } else if (entry->fts_info == FTS_NS || entry->fts_info == FTS_ERR || entry->fts_info == FTS_DNR) {
            errno = entry->fts_errno;
            ok = report(entry->fts_path);
        }
    }
    fts_close(tree);
    return ok;
}

static void visit(char *folder, const void *plan) { retarget_tree(folder, plan); }

static uint32_t release_number(const char *text) {
    unsigned major = 0, minor = 0, patch = 0;
    if (sscanf(text, "%u.%u.%u", &major, &minor, &patch) < 2 || major > 0xffff || minor > 0xff || patch > 0xff)
        fail("%s is not a release", text);
    return major << 16 | minor << 8 | patch;
}

static uint32_t system_release(const char *path) {
    struct file file = open_file(path);
    CFDataRef data = CFDataCreate(NULL, file.bytes, (CFIndex)file.size);
    CFPropertyListRef list = data ? CFPropertyListCreateWithData(NULL, data, kCFPropertyListImmutable, NULL, NULL) : NULL;
    CFTypeRef version = list && CFGetTypeID(list) == CFDictionaryGetTypeID() ? CFDictionaryGetValue(list, CFSTR("ProductVersion")) : NULL;
    char text[32];
    if (!version || CFGetTypeID(version) != CFStringGetTypeID() || !CFStringGetCString(version, text, sizeof text, kCFStringEncodingUTF8))
        fail("%s names no ProductVersion", path);
    CFRelease(list);
    CFRelease(data);
    close_file(file);
    return release_number(text);
}

int main(int count, char **arguments) {
    bool watching = false;
    const char *except = NULL;
    int first = 1;
    for (; first < count && !strncmp(arguments[first], "--", 2); first++) {
        if (!strcmp(arguments[first], "--watch")) watching = true;
        else if (!strcmp(arguments[first], "--except") && first + 1 < count) except = arguments[++first];
        else fail("%s is not an option", arguments[first]);
    }
    if (count < first + 3)
        fail("usage: %s [--watch] [--except PREFIX] SYSTEM_VERSION_PLIST LIBRARY=REPLACEMENT... FILE_OR_FOLDER...", arguments[0]);
    struct plan plan = {allocate((size_t)count * sizeof(struct change)), except, 0, system_release(arguments[first++])};
    for (; first < count && strchr(arguments[first], '='); first++) {
        char *separator = strchr(arguments[first], '=');
        *separator = 0;
        plan.changes[plan.count++] = (struct change){arguments[first], separator + 1};
    }
    if (!plan.count || first == count) fail("name the libraries to replace and the files to change");
    if (watching && first + 1 != count) fail("--watch takes one folder");
    if (watching) watch_folders(arguments[first], visit, &plan);
    bool ok = true;
    for (int i = first; i < count; i++) ok = retarget_tree(arguments[i], &plan) && ok;
    free(plan.changes);
    return ok ? 0 : 1;
}
