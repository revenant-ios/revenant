#include "exports.h"

#include "support.h"

#include <mach-o/loader.h>
#include <stdlib.h>
#include <string.h>

struct node {
    const struct export *entry;
    size_t first_child;
    size_t child_count;
    const char *edge;
    size_t edge_length;
    size_t offset;
};

struct tree {
    struct node *nodes;
    size_t count;
};

static struct export read_terminal(const uint8_t *cursor, const uint8_t *end) {
    struct export entry = {0};
    entry.flags = read_uleb(&cursor, end);
    if (entry.flags & EXPORT_SYMBOL_FLAGS_REEXPORT) {
        entry.other = read_uleb(&cursor, end);
        entry.imported = read_name(&cursor, end);
        return entry;
    }
    entry.address = read_uleb(&cursor, end);
    if (entry.flags & EXPORT_SYMBOL_FLAGS_STUB_AND_RESOLVER) entry.other = read_uleb(&cursor, end);
    return entry;
}

static const uint8_t *node_at(const uint8_t *trie, size_t size, uint64_t offset) {
    if (offset >= size) fail("an export list points outside itself");
    return trie + offset;
}

bool find_export(const uint8_t *trie, size_t size, const char *name, struct export *found) {
    if (size == 0) return false;
    const uint8_t *end = trie + size, *cursor = trie;
    for (;;) {
        uint64_t terminal = read_uleb(&cursor, end);
        if (terminal > (uint64_t)(end - cursor)) fail("an export list is cut off");
        if (*name == 0 && terminal) {
            *found = read_terminal(cursor, end);
            return true;
        }
        cursor += terminal;
        if (cursor >= end) fail("an export list is cut off");
        unsigned children = *cursor++;
        const uint8_t *next = NULL;
        while (children-- && !next) {
            const char *edge = read_name(&cursor, end);
            uint64_t offset = read_uleb(&cursor, end);
            size_t length = strlen(edge);
            if (strncmp(edge, name, length)) continue;
            name += length;
            next = node_at(trie, size, offset);
        }
        if (!next) return false;
        cursor = next;
    }
}

static void collect(const uint8_t *trie, size_t size, uint64_t offset, char *prefix, size_t length, size_t depth,
                    struct exports *exports) {
    if (depth > size) fail("an export list has a loop");
    const uint8_t *end = trie + size, *cursor = node_at(trie, size, offset);
    uint64_t terminal = read_uleb(&cursor, end);
    if (terminal >= (uint64_t)(end - cursor)) fail("an export list is cut off");
    if (terminal) {
        struct export entry = read_terminal(cursor, end);
        entry.name = allocate(length + 1);
        memcpy(entry.name, prefix, length);
        exports->entries = grow(exports->entries, exports->count, sizeof entry);
        exports->entries[exports->count++] = entry;
    }
    cursor += terminal;
    unsigned children = *cursor++;
    while (children--) {
        const char *edge = read_name(&cursor, end);
        uint64_t child = read_uleb(&cursor, end);
        size_t added = strlen(edge);
        char *name = allocate(length + added + 1);
        memcpy(name, prefix, length);
        memcpy(name + length, edge, added);
        collect(trie, size, child, name, length + added, depth + 1, exports);
        free(name);
    }
}

static int by_name(const void *left, const void *right) {
    return strcmp(((const struct export *)left)->name, ((const struct export *)right)->name);
}

void sort_exports(struct exports exports) {
    if (exports.count) qsort(exports.entries, exports.count, sizeof *exports.entries, by_name);
}

struct exports read_exports(const uint8_t *trie, size_t size) {
    struct exports exports = {0};
    if (size) collect(trie, size, 0, "", 0, 0, &exports);
    sort_exports(exports);
    return exports;
}

static void build(struct tree *tree, size_t index, const struct export *entries, size_t count, size_t depth) {
    if (count && entries[0].name[depth] == 0) {
        tree->nodes[index].entry = entries++;
        count--;
    }
    size_t children = 0, first = tree->count;
    for (size_t i = 0; i < count; children++) {
        char letter = entries[i].name[depth];
        while (i < count && entries[i].name[depth] == letter) i++;
    }
    for (size_t i = 0; i < children; i++) {
        tree->nodes = grow(tree->nodes, tree->count, sizeof *tree->nodes);
        tree->nodes[tree->count++] = (struct node){0};
    }
    tree->nodes[index].first_child = first;
    tree->nodes[index].child_count = children;
    for (size_t i = 0, child = first; i < count; child++) {
        size_t start = i;
        char letter = entries[i].name[depth];
        while (i < count && entries[i].name[depth] == letter) i++;
        const char *low = entries[start].name + depth, *high = entries[i - 1].name + depth;
        size_t length = 0;
        while (low[length] && low[length] == high[length]) length++;
        tree->nodes[child].edge = low;
        tree->nodes[child].edge_length = length;
        build(tree, child, entries + start, i - start, depth + length);
    }
}

static size_t terminal_size(const struct export *entry) {
    if (!entry) return 0;
    size_t size = uleb_size(entry->flags);
    if (entry->flags & EXPORT_SYMBOL_FLAGS_REEXPORT) return size + uleb_size(entry->other) + strlen(entry->imported) + 1;
    size += uleb_size(entry->address);
    return entry->flags & EXPORT_SYMBOL_FLAGS_STUB_AND_RESOLVER ? size + uleb_size(entry->other) : size;
}

static size_t node_size(const struct tree *tree, const struct node *node) {
    size_t terminal = terminal_size(node->entry), size = uleb_size(terminal) + terminal + 1;
    for (size_t i = 0; i < node->child_count; i++) {
        const struct node *child = &tree->nodes[node->first_child + i];
        size += child->edge_length + 1 + uleb_size(child->offset);
    }
    return size;
}

static uint8_t *write_node(const struct tree *tree, const struct node *node, uint8_t *out) {
    const struct export *entry = node->entry;
    out = write_uleb(out, terminal_size(entry));
    if (entry) {
        out = write_uleb(out, entry->flags);
        if (entry->flags & EXPORT_SYMBOL_FLAGS_REEXPORT) {
            out = write_uleb(out, entry->other);
            size_t length = strlen(entry->imported) + 1;
            memcpy(out, entry->imported, length);
            out += length;
        } else {
            out = write_uleb(out, entry->address);
            if (entry->flags & EXPORT_SYMBOL_FLAGS_STUB_AND_RESOLVER) out = write_uleb(out, entry->other);
        }
    }
    *out++ = (uint8_t)node->child_count;
    for (size_t i = 0; i < node->child_count; i++) {
        const struct node *child = &tree->nodes[node->first_child + i];
        memcpy(out, child->edge, child->edge_length);
        out += child->edge_length;
        *out++ = 0;
        out = write_uleb(out, child->offset);
    }
    return out;
}

uint8_t *write_exports(struct exports exports, size_t *size) {
    struct tree tree = {grow(NULL, 0, sizeof(struct node)), 1};
    tree.nodes[0] = (struct node){0};
    build(&tree, 0, exports.entries, exports.count, 0);
    size_t total = 0, previous;
    do {
        previous = total;
        total = 0;
        for (size_t i = 0; i < tree.count; i++) {
            tree.nodes[i].offset = total;
            total += node_size(&tree, &tree.nodes[i]);
        }
    } while (total != previous);
    uint8_t *bytes = allocate(total), *out = bytes;
    for (size_t i = 0; i < tree.count; i++) out = write_node(&tree, &tree.nodes[i], out);
    if ((size_t)(out - bytes) != total) fail("an export list did not settle");
    free(tree.nodes);
    *size = total;
    return bytes;
}

void free_exports(struct exports exports) {
    for (size_t i = 0; i < exports.count; i++) free(exports.entries[i].name);
    free(exports.entries);
}
