#include "../revenant_impl.h"
#include <Availability.h>
#include <stddef.h>

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 70000

#include <revenant/memset_s.h>
#undef memset_s

__attribute__((visibility("default"))) int BACKPORT_IMPL(memset_s)(void *bytes, size_t capacity, int value, size_t count)
{
    return revenant_memset_s(bytes, capacity, value, count);
}

#else

extern int memset_s(void *bytes, size_t capacity, int value, size_t count);

__attribute__((visibility("default"))) int BACKPORT_IMPL(memset_s)(void *bytes, size_t capacity, int value, size_t count)
{
    return memset_s(bytes, capacity, value, count);
}

#endif
