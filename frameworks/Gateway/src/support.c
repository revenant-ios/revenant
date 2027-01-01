#include "support.h"

#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

void fail(const char *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    fprintf(stderr, "%s: ", getprogname());
    vfprintf(stderr, format, arguments);
    fputc('\n', stderr);
    va_end(arguments);
    exit(1);
}

void *allocate(size_t size) {
    void *memory = calloc(1, size ? size : 1);
    if (!memory) fail("out of memory for %zu bytes", size);
    return memory;
}

void *grow(void *memory, size_t count, size_t size) {
    if (count & (count - 1)) return memory;
    void *larger = realloc(memory, (count ? count * 2 : 1) * size);
    if (!larger) fail("out of memory for %zu elements", count);
    return larger;
}

static struct file map(const char *path, int descriptor, size_t size, int protection) {
    void *bytes = mmap(NULL, size, protection, MAP_SHARED, descriptor, 0);
    if (bytes == MAP_FAILED) fail("%s: %s", path, strerror(errno));
    close(descriptor);
    return (struct file){path, bytes, size};
}

struct file open_file(const char *path) {
    struct stat status;
    int descriptor = open(path, O_RDONLY);
    if (descriptor < 0 || fstat(descriptor, &status) < 0) fail("%s: %s", path, strerror(errno));
    if (status.st_size == 0) fail("%s: the file is empty", path);
    return map(path, descriptor, (size_t)status.st_size, PROT_READ);
}

struct file create_file(const char *path, size_t size) {
    int descriptor = open(path, O_RDWR | O_CREAT | O_EXCL, 0644);
    if (descriptor < 0 || ftruncate(descriptor, (off_t)size) < 0) fail("%s: %s", path, strerror(errno));
    return map(path, descriptor, size, PROT_READ | PROT_WRITE);
}

void close_file(struct file file) {
    if (msync(file.bytes, file.size, MS_SYNC) < 0 && errno != EINVAL) fail("%s: %s", file.path, strerror(errno));
    if (munmap(file.bytes, file.size) < 0) fail("%s: %s", file.path, strerror(errno));
}

uint64_t round_up(uint64_t value, uint64_t unit) { return (value + unit - 1) / unit * unit; }

uint64_t read_uleb(const uint8_t **cursor, const uint8_t *end) {
    uint64_t value = 0;
    for (unsigned shift = 0; shift < 64; shift += 7) {
        if (*cursor >= end) break;
        uint8_t byte = *(*cursor)++;
        value |= (uint64_t)(byte & 0x7f) << shift;
        if (!(byte & 0x80)) return value;
    }
    fail("a number in the link-edit data is cut off");
}

int64_t read_sleb(const uint8_t **cursor, const uint8_t *end) {
    uint64_t value = 0;
    for (unsigned shift = 0; shift < 64;) {
        if (*cursor >= end) break;
        uint8_t byte = *(*cursor)++;
        value |= (uint64_t)(byte & 0x7f) << shift;
        shift += 7;
        if (byte & 0x80) continue;
        if ((byte & 0x40) && shift < 64) value |= ~(uint64_t)0 << shift;
        return (int64_t)value;
    }
    fail("a number in the link-edit data is cut off");
}

const char *read_name(const uint8_t **cursor, const uint8_t *end) {
    const char *name = (const char *)*cursor;
    const uint8_t *stop = *cursor < end ? memchr(*cursor, 0, (size_t)(end - *cursor)) : NULL;
    if (!stop) fail("a name in the link-edit data is cut off");
    *cursor = stop + 1;
    return name;
}

size_t uleb_size(uint64_t value) {
    size_t size = 1;
    while (value >>= 7) size++;
    return size;
}

uint8_t *write_uleb(uint8_t *out, uint64_t value) {
    do {
        uint8_t byte = value & 0x7f;
        value >>= 7;
        *out++ = byte | (value ? 0x80 : 0);
    } while (value);
    return out;
}
