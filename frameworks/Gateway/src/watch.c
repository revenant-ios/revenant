#include "watch.h"
#include "support.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <unistd.h>

struct folder {
    char *path;
    int descriptor;
    ino_t inode;
};

struct folders {
    struct folder *items;
    size_t count;
};

static void allow_descriptors(void) {
    struct rlimit limit;
    if (getrlimit(RLIMIT_NOFILE, &limit) < 0) fail("the descriptor limit: %s", strerror(errno));
    limit.rlim_cur = limit.rlim_max < OPEN_MAX ? limit.rlim_max : OPEN_MAX;
    if (setrlimit(RLIMIT_NOFILE, &limit) < 0) fail("the descriptor limit: %s", strerror(errno));
}

static bool watch(int queue, int descriptor) {
    struct kevent change;
    EV_SET(&change, descriptor, EVFILT_VNODE, EV_ADD | EV_CLEAR, NOTE_WRITE | NOTE_DELETE | NOTE_RENAME | NOTE_REVOKE, 0, NULL);
    return kevent(queue, &change, 1, NULL, 0, NULL) == 0;
}

static bool known(const struct folders *folders, const char *path, ino_t inode) {
    for (size_t i = 0; i < folders->count; i++)
        if (folders->items[i].inode == inode && !strcmp(folders->items[i].path, path)) return true;
    return false;
}

static void forget(struct folders *folders, size_t index) {
    close(folders->items[index].descriptor);
    free(folders->items[index].path);
    folders->items[index] = folders->items[--folders->count];
}

static void visit_new(int queue, const char *root, struct folders *folders,
                      void (*visit)(char *folder, const void *context), const void *context) {
    DIR *directory = opendir(root);
    if (!directory) fail("%s: %s", root, strerror(errno));
    for (struct dirent *entry; (entry = readdir(directory));) {
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..")) continue;
        size_t length = strlen(root) + strlen(entry->d_name) + 2;
        char *path = allocate(length);
        snprintf(path, length, "%s/%s", root, entry->d_name);
        struct stat status;
        int descriptor = open(path, O_EVTONLY | O_NOFOLLOW);
        if (descriptor < 0 && (errno == ENOENT || errno == ELOOP)) {
            free(path);
            continue;
        }
        if (descriptor < 0 || fstat(descriptor, &status) < 0) fail("%s: %s", path, strerror(errno));
        if (!S_ISDIR(status.st_mode) || known(folders, path, status.st_ino)) {
            close(descriptor);
            free(path);
            continue;
        }
        if (!watch(queue, descriptor)) fail("%s: %s", path, strerror(errno));
        folders->items = grow(folders->items, folders->count, sizeof *folders->items);
        folders->items[folders->count++] = (struct folder){path, descriptor, status.st_ino};
        visit(path, context);
    }
    closedir(directory);
}

void watch_folders(const char *root, void (*visit)(char *folder, const void *context), const void *context) {
    allow_descriptors();
    int queue = kqueue();
    int top = open(root, O_EVTONLY);
    if (queue < 0 || top < 0 || !watch(queue, top)) fail("%s: %s", root, strerror(errno));
    struct folders folders = {NULL, 0};
    visit_new(queue, root, &folders, visit, context);
    for (;;) {
        struct kevent event;
        int got = kevent(queue, NULL, 0, &event, 1, NULL);
        if (got < 0 && errno == EINTR) continue;
        if (got < 0) fail("%s: %s", root, strerror(errno));
        if (event.ident == (uintptr_t)top) {
            if (event.fflags & (NOTE_DELETE | NOTE_RENAME | NOTE_REVOKE)) fail("%s was removed", root);
            visit_new(queue, root, &folders, visit, context);
            continue;
        }
        for (size_t i = 0; i < folders.count; i++) {
            if ((uintptr_t)folders.items[i].descriptor != event.ident) continue;
            if (event.fflags & (NOTE_DELETE | NOTE_RENAME | NOTE_REVOKE)) forget(&folders, i);
            else visit(folders.items[i].path, context);
            break;
        }
    }
}
