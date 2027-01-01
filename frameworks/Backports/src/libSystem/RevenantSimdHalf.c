#include "../revenant_impl.h"
#include <math.h>
#include <string.h>
#include <stdint.h>

static uint16_t revenant_half_bits(_Float16 value)
{
    uint16_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits;
}

static _Float16 revenant_half_from_bits(uint16_t bits)
{
    _Float16 value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__fabsf16)(_Float16 x)
{
    return (_Float16)fabs((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__hypotf16)(_Float16 x, _Float16 y)
{
    return (_Float16)hypot((double)x, (double)y);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__sqrtf16)(_Float16 x)
{
    return (_Float16)sqrt((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__ceilf16)(_Float16 x)
{
    return (_Float16)ceil((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__floorf16)(_Float16 x)
{
    return (_Float16)floor((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__rintf16)(_Float16 x)
{
    return (_Float16)rint((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__roundf16)(_Float16 x)
{
    return (_Float16)round((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__truncf16)(_Float16 x)
{
    return (_Float16)trunc((double)x);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__copysignf16)(_Float16 x, _Float16 y)
{
    return (_Float16)copysign((double)x, (double)y);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__nextafterf16)(_Float16 x, _Float16 y)
{
    if (x != x || y != y) {
        return x + y;
    }
    if (x == y) {
        return y;
    }
    if (x == 0) {
        const uint16_t smallest = 0x0001;
        return revenant_half_from_bits(y > 0 ? smallest : (uint16_t)(smallest | 0x8000));
    }
    uint16_t bits = revenant_half_bits(x);
    if ((x < y) == (x > 0)) {
        bits++;
    } else {
        bits--;
    }
    return revenant_half_from_bits(bits);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__fmaxf16)(_Float16 x, _Float16 y)
{
    return (_Float16)fmax((double)x, (double)y);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__fminf16)(_Float16 x, _Float16 y)
{
    return (_Float16)fmin((double)x, (double)y);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(__fmaf16)(_Float16 x, _Float16 y, _Float16 z)
{
    return (_Float16)fma((double)x, (double)y, (double)z);
}
