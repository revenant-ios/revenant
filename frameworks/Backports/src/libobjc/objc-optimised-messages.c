#include <objc/message.h>
#include <objc/runtime.h>
#include <stdbool.h>

#define EXPORTED __attribute__((visibility("default")))

static id send(id receiver, const char *name) {
    return ((id (*)(id, SEL))objc_msgSend)(receiver, sel_registerName(name));
}

EXPORTED id objc_alloc(Class cls) {
    return send((id)cls, "alloc");
}

EXPORTED id objc_alloc_init(Class cls) {
    return send(send((id)cls, "alloc"), "init");
}

EXPORTED id objc_opt_new(Class cls) {
    return send((id)cls, "new");
}

EXPORTED id objc_opt_self(id object) {
    return send(object, "self");
}

EXPORTED Class objc_opt_class(id object) {
    return (Class)send(object, "class");
}

EXPORTED BOOL objc_opt_isKindOfClass(id object, Class cls) {
    return ((BOOL (*)(id, SEL, Class))objc_msgSend)(object, sel_registerName("isKindOfClass:"), cls);
}

EXPORTED BOOL objc_opt_respondsToSelector(id object, SEL selector) {
    return ((BOOL (*)(id, SEL, SEL))objc_msgSend)(object, sel_registerName("respondsToSelector:"), selector);
}
