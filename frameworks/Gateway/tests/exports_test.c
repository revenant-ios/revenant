#include "exports.h"
#include "support.h"

#include <mach-o/loader.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures;

static void check(bool holds, const char *what) {
    if (holds) return;
    printf("failed: %s\n", what);
    failures++;
}

static void add(struct exports *exports, struct export entry, const char *name) {
    entry.name = strdup(name);
    exports->entries = grow(exports->entries, exports->count, sizeof entry);
    exports->entries[exports->count++] = entry;
}

static bool same(const struct export *left, const struct export *right) {
    return left->flags == right->flags && left->address == right->address && left->other == right->other &&
           !strcmp(left->imported ? left->imported : "", right->imported ? right->imported : "");
}

static void written_lists_answer_for_every_name(void) {
    struct exports exports = {0};
    for (unsigned i = 0; i < 5000; i++) {
        char name[32];
        snprintf(name, sizeof name, "_name%u", i * 7919u % 100003u);
        add(&exports, (struct export){.address = (uint64_t)i * 4099}, name);
    }
    add(&exports, (struct export){.address = 1}, "_name");
    add(&exports, (struct export){.flags = EXPORT_SYMBOL_FLAGS_REEXPORT, .other = 300, .imported = ""}, "_added");
    add(&exports, (struct export){.flags = EXPORT_SYMBOL_FLAGS_REEXPORT, .other = 2, .imported = "_other"}, "_renamed");
    add(&exports, (struct export){.flags = EXPORT_SYMBOL_FLAGS_STUB_AND_RESOLVER, .address = 5, .other = 600}, "_resolved");
    sort_exports(exports);
    size_t size;
    uint8_t *trie = write_exports(exports, &size);
    for (size_t i = 0; i < exports.count; i++) {
        struct export found;
        if (!find_export(trie, size, exports.entries[i].name, &found) || !same(&found, &exports.entries[i]))
            check(false, exports.entries[i].name);
    }
    struct export found;
    check(!find_export(trie, size, "_nam", &found), "the start of a name is not a name");
    check(!find_export(trie, size, "_name1x", &found), "a longer name is not a name");
    struct exports again = read_exports(trie, size);
    check(again.count == exports.count, "reading a written list gives as many names");
    free_exports(again);
    free_exports(exports);
    free(trie);
}

static void lookup_follows_the_first_edge_that_fits(void) {
    static const uint8_t trie[] = {
        0, 2, '_', 'a', 0, 11, '_', 'a', 'b', 0, 15,
        2, 0, 1, 0,
        2, 0, 2, 0,
    };
    struct export found;
    check(find_export(trie, sizeof trie, "_a", &found) && found.address == 1, "the first edge answers");
    check(!find_export(trie, sizeof trie, "_ab", &found), "iOS 6 does not come back for the second edge");
}

static void an_empty_edge_is_an_edge(void) {
    static const uint8_t trie[] = {
        0, 1, '_', 'a', 0, 6,
        0, 1, 0, 10,
        2, 0, 7, 0,
    };
    struct export found;
    check(find_export(trie, sizeof trie, "_a", &found) && found.address == 7, "a name ends behind an empty edge");
}

int main(void) {
    written_lists_answer_for_every_name();
    lookup_follows_the_first_edge_that_fits();
    an_empty_edge_is_an_edge();
    return failures != 0;
}
