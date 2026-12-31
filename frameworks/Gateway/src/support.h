#ifndef REVENANT_GATEWAY_SUPPORT_H
#define REVENANT_GATEWAY_SUPPORT_H

#include <stddef.h>
#include <stdint.h>

#define PAGE_BYTES 4096u

struct file {
    const char *path;
    uint8_t *bytes;
    size_t size;
};

void fail(const char *format, ...) __attribute__((noreturn, format(printf, 1, 2)));
void *allocate(size_t size);
void *grow(void *memory, size_t count, size_t size);
struct file open_file(const char *path);
struct file create_file(const char *path, size_t size);
void close_file(struct file file);
uint64_t round_up(uint64_t value, uint64_t unit);
uint64_t read_uleb(const uint8_t **cursor, const uint8_t *end);
int64_t read_sleb(const uint8_t **cursor, const uint8_t *end);
const char *read_name(const uint8_t **cursor, const uint8_t *end);
size_t uleb_size(uint64_t value);
uint8_t *write_uleb(uint8_t *out, uint64_t value);

#endif
