#include <dlfcn.h>
#include <mach-o/dyld_images.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

typedef void (*setup_t)(void);
typedef const char *(*image_handler_t)(uint32_t state, uint32_t count, const struct dyld_image_info images[]);
typedef void (*register_handler_t)(uint32_t state, bool batch, image_handler_t handler);

enum { IMAGE_INITIALIZED = 50 };

extern const setup_t attach_first[] __asm("section$start$__DATA$__rv_attach");
extern const setup_t attach_last[] __asm("section$end$__DATA$__rv_attach");
extern const setup_t define_first[] __asm("section$start$__DATA$__rv_define");
extern const setup_t define_last[] __asm("section$end$__DATA$__rv_define");
extern const setup_t load_first[] __asm("section$start$__DATA$__rv_load");
extern const setup_t load_last[] __asm("section$end$__DATA$__rv_load");
extern const setup_t start_first[] __asm("section$start$__DATA$__rv_start");
extern const setup_t start_last[] __asm("section$end$__DATA$__rv_start");

static void run(const setup_t *first, const setup_t *last) {
    for (const setup_t *entry = first; entry < last; entry++) (*entry)();
}

static void set_up(void) {
    run(load_first, load_last);
    run(attach_first, attach_last);
    run(start_first, start_last);
}

#ifdef REVENANT_SYSTEM_IMAGE
static const char *framework_started(uint32_t state, uint32_t count, const struct dyld_image_info images[]) {
    static bool done;
    for (uint32_t i = 0; i < count && !done; i++)
        if (!strcmp(images[i].imageFilePath, REVENANT_SYSTEM_IMAGE)) {
            done = true;
            set_up();
        }
    return NULL;
}

__attribute__((constructor)) static void revenant_backports_setup(void) {
    run(define_first, define_last);
    register_handler_t add = (register_handler_t)dlsym(RTLD_DEFAULT, "dyld_register_image_state_change_handler");
    add(IMAGE_INITIALIZED, false, framework_started);
}
#else
__attribute__((constructor)) static void revenant_backports_setup(void) {
    run(define_first, define_last);
    set_up();
}
#endif
