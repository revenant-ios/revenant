#ifndef REVENANT_IMPL_H
#define REVENANT_IMPL_H

#ifdef REVENANT_GATEWAY
#define BACKPORT_IMPL(name) name
#define BACKPORT_EXTENDS(name) name
#else
#define BACKPORT_IMPL(name) __revenant_fb_##name
#define BACKPORT_EXTENDS(name) __revenant_ext_##name
#endif

#define BACKPORT_SYSTEM(name) revenant_backports_system_target(#name)
void *revenant_backports_system_target(const char *name) __attribute__((visibility("hidden")));

#define BACKPORT_RETAINED __attribute__((ns_returns_retained))

#define BACKPORT_OVERRIDES(name) \
    __attribute__((used, visibility("default"))) const char __revenant_override_##name = 0

#endif
