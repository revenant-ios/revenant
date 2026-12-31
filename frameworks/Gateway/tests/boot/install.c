#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { ATTEMPTS = 300, PAUSE = 100000 };

struct content {
    char *bytes;
    size_t size;
};

static int failed(const char *what)
{
    fprintf(stderr, "%s: %s\n", what, strerror(errno));
    return 1;
}

static bool read_content(const char *path, struct content *content)
{
    struct stat status;
    int descriptor = open(path, O_RDONLY);
    if (descriptor < 0) return false;
    bool ok = fstat(descriptor, &status) == 0;
    content->size = ok ? (size_t)status.st_size : 0;
    content->bytes = ok ? malloc(content->size) : NULL;
    ok = content->bytes && read(descriptor, content->bytes, content->size) == (ssize_t)content->size;
    close(descriptor);
    if (!ok) free(content->bytes);
    return ok;
}

int main(int count, char **arguments)
{
    if (count != 4) return 2;
    const char *staged = arguments[1], *installed = arguments[2];
    char source[PATH_MAX], program[PATH_MAX];
    snprintf(source, sizeof source, "%s/%s", staged, arguments[3]);
    snprintf(program, sizeof program, "%s/%s", installed, arguments[3]);
    struct content before, now;
    if (!read_content(source, &before)) return failed(source);
    if (rename(staged, installed) < 0) return failed(installed);
    for (int i = 0; i < ATTEMPTS; i++) {
        if (!read_content(program, &now)) return failed(program);
        bool same = now.size == before.size && !memcmp(now.bytes, before.bytes, now.size);
        free(now.bytes);
        if (!same) {
            printf("the installed program was replaced\n");
            fflush(stdout);
            execl(program, program, (char *)NULL);
            return failed(program);
        }
        usleep(PAUSE);
    }
    printf("FAIL the installed program stayed as it was\n");
    return 1;
}
