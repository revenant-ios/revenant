#ifndef REVENANT_SETUP_H
#define REVENANT_SETUP_H

#ifdef __OBJC__
#define REVENANT_SETUP_POOLED(body) @autoreleasepool { body(); }
#else
#define REVENANT_SETUP_POOLED(body) body();
#endif

#ifdef REVENANT_SETUP_PHASES
#define REVENANT_SETUP_ENTRY(phase, name) \
    __attribute__((used, section("__DATA,__rv_" #phase))) static void (*const name##_entry)(void) = name;
#else
#define REVENANT_SETUP_ENTRY(phase, name) __attribute__((constructor)) static void name##_entry(void) { name(); }
#endif

#define REVENANT_SETUP(phase, name)                                          \
    static void name##_body(void);                                           \
    static void name(void) { REVENANT_SETUP_POOLED(name##_body) }            \
    REVENANT_SETUP_ENTRY(phase, name)                                        \
    static void name##_body(void)

#endif
