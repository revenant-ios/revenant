#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define HANDLES 256

static char *paths[HANDLES];
static void *handles[HANDLES];
static int handle_count;

static int readable(const void *address, size_t size)
{
    char buffer[16];
    vm_size_t count = 0;
    return size <= sizeof buffer
        && vm_read_overwrite(mach_task_self(), (vm_address_t)address, (vm_size_t)size, (vm_address_t)buffer, &count) == KERN_SUCCESS
        && count == size;
}

static void *handle_of(const char *path)
{
    for (int index = 0; index < handle_count; index++) {
        if (strcmp(paths[index], path) == 0)
            return handles[index];
    }
    void *handle = dlopen(path, RTLD_LAZY);
    if (handle_count < HANDLES) {
        paths[handle_count] = strdup(path);
        handles[handle_count] = handle;
        handle_count++;
    }
    return handle;
}

static void print_hex(const unsigned char *bytes, size_t count)
{
    for (size_t index = 0; index < count; index++)
        printf("%02x", bytes[index]);
}

int main(int argc, char **argv)
{
    if (argc != 2)
        return 2;
    FILE *input = fopen(argv[1], "r");
    if (input == NULL)
        return 1;
    char line[4096];
    while (fgets(line, sizeof line, input) != NULL) {
        char *tab = strchr(line, '\t');
        if (tab == NULL)
            continue;
        *tab = '\0';
        char *name = tab + 1;
        char *end = strchr(name, '\n');
        if (end != NULL)
            *end = '\0';
        void *handle = handle_of(line);
        void *address = handle != NULL ? dlsym(handle, name) : NULL;
        if (address == NULL) {
            printf("%s\tabsent\n", name);
            continue;
        }
        void *object = NULL;
        void *class_reference = dlsym(RTLD_DEFAULT, "__CFConstantStringClassReference");
        if (class_reference == NULL || !readable(address, sizeof object))
            return 3;
        memcpy(&object, address, sizeof object);
        if (object == NULL || !readable(object, sizeof(void *)) || *(void **)object != class_reference) {
            printf("%s\tother\n", name);
            continue;
        }
        CFStringRef text = (CFStringRef)object;
        CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(text), kCFStringEncodingUTF8) + 1;
        char *buffer = malloc((size_t)size);
        if (buffer == NULL || !CFStringGetCString(text, buffer, size, kCFStringEncodingUTF8)) {
            printf("%s\tother\n", name);
            free(buffer);
            continue;
        }
        printf("%s\tstring\t", name);
        print_hex((const unsigned char *)buffer, strlen(buffer));
        printf("\n");
        free(buffer);
    }
    fclose(input);
    return 0;
}
