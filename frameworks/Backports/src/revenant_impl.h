#ifndef REVENANT_IMPL_H
#define REVENANT_IMPL_H

#ifdef REVENANT_GATEWAY
#define BACKPORT_IMPL(name) name
#else
#define BACKPORT_IMPL(name) __revenant_fb_##name
#endif

#define BACKPORT_RETAINED __attribute__((ns_returns_retained))

#define BACKPORT_OVERRIDES(name) \
    __attribute__((used, visibility("default"))) const char __revenant_override_##name = 0

#endif
