#ifndef REVENANT_GATEWAY_EXPORTS_H
#define REVENANT_GATEWAY_EXPORTS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

struct export {
    char *name;
    uint64_t flags;
    uint64_t address;
    uint64_t other;
    const char *imported;
};

struct exports {
    struct export *entries;
    size_t count;
};

bool find_export(const uint8_t *trie, size_t size, const char *name, struct export *found);
struct exports read_exports(const uint8_t *trie, size_t size);
void sort_exports(struct exports exports);
uint8_t *write_exports(struct exports exports, size_t *size);
void free_exports(struct exports exports);

#endif
