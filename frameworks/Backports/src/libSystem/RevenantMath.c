#pragma clang fp contract(off)

#include "../revenant_impl.h"
#include "RevenantMath.h"
#include <math.h>

#define REVENANT_PI_HI 0x1.921fb54442d18p+1
#define REVENANT_PI_LO 0x1.1a62633145c07p-53
#define REVENANT_SPLITTER 134217729.0

typedef struct {
    float sinval;
    float cosval;
} revenant_float2;

typedef struct {
    double sinval;
    double cosval;
} revenant_double2;

static inline void revenant_split(double value, double *high, double *low)
{
    const double scaled = REVENANT_SPLITTER * value;
    *high = scaled - (scaled - value);
    *low = value - *high;
}

static inline void revenant_two_product(double a, double b, double *product, double *error)
{
    double ah, al, bh, bl;
    *product = a * b;
    revenant_split(a, &ah, &al);
    revenant_split(b, &bh, &bl);
    *error = ((ah * bh - *product) + ah * bl + al * bh) + al * bl;
}

static double revenant_sinpi_core(double r)
{
    double p, e;
    revenant_two_product(r, REVENANT_PI_HI, &p, &e);
    const double z = e + r * REVENANT_PI_LO;
    return sin(p) + z * cos(p);
}

static double revenant_cospi_core(double r)
{
    double p, e;
    revenant_two_product(r, REVENANT_PI_HI, &p, &e);
    const double z = e + r * REVENANT_PI_LO;
    return cos(p) - z * sin(p);
}

double revenant_sinpi(double x)
{
    if (isnan(x)) {
        return x;
    }
    if (isinf(x)) {
        return NAN;
    }
    double r = fmod(fabs(x), 2.0);
    double sign = signbit(x) ? -1.0 : 1.0;
    if (r > 1.0) {
        r = 2.0 - r;
        sign = -sign;
    }
    if (r > 0.5) {
        r = 1.0 - r;
    }
    if (r == 0.0) {
        return sign * 0.0;
    }
    if (r == 0.5) {
        return sign;
    }
    return sign * revenant_sinpi_core(r);
}

double revenant_cospi(double x)
{
    if (isnan(x)) {
        return x;
    }
    if (isinf(x)) {
        return NAN;
    }
    double r = fmod(fabs(x), 2.0);
    double sign = 1.0;
    if (r > 1.0) {
        r = 2.0 - r;
    }
    if (r > 0.5) {
        r = 1.0 - r;
        sign = -1.0;
    }
    if (r == 0.5) {
        return 0.0;
    }
    if (r == 0.0) {
        return sign;
    }
    return sign * revenant_cospi_core(r);
}

double revenant_tanpi(double x)
{
    if (isnan(x)) {
        return x;
    }
    if (isinf(x)) {
        return NAN;
    }
    return revenant_sinpi(x) / revenant_cospi(x);
}

double revenant_exp10(double x)
{
    return pow(10.0, x);
}

float revenant_sinpif(float x)
{
    return (float)revenant_sinpi((double)x);
}

float revenant_cospif(float x)
{
    return (float)revenant_cospi((double)x);
}

float revenant_tanpif(float x)
{
    return (float)revenant_tanpi((double)x);
}

float revenant_exp10f(float x)
{
    return (float)revenant_exp10((double)x);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(__exp10)(double x)
{
    return revenant_exp10(x);
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(__exp10f)(float x)
{
    return revenant_exp10f(x);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(__sinpi)(double x)
{
    return revenant_sinpi(x);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(__cospi)(double x)
{
    return revenant_cospi(x);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(__tanpi)(double x)
{
    return revenant_tanpi(x);
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(__sinpif)(float x)
{
    return revenant_sinpif(x);
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(__cospif)(float x)
{
    return revenant_cospif(x);
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(__tanpif)(float x)
{
    return revenant_tanpif(x);
}

__attribute__((visibility("default"))) revenant_float2 BACKPORT_IMPL(__sincosf_stret)(float x)
{
    revenant_float2 result = {sinf(x), cosf(x)};
    return result;
}

__attribute__((visibility("default"))) revenant_double2 BACKPORT_IMPL(__sincos_stret)(double x)
{
    revenant_double2 result = {sin(x), cos(x)};
    return result;
}

__attribute__((visibility("default"))) revenant_float2 BACKPORT_IMPL(__sincospif_stret)(float x)
{
    revenant_float2 result = {revenant_sinpif(x), revenant_cospif(x)};
    return result;
}

__attribute__((visibility("default"))) revenant_double2 BACKPORT_IMPL(__sincospi_stret)(double x)
{
    revenant_double2 result = {revenant_sinpi(x), revenant_cospi(x)};
    return result;
}
