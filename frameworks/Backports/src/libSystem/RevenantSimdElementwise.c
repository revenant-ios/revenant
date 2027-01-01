#include "../revenant_impl.h"
#include "RevenantMath.h"
#include <math.h>
#include <simd/simd.h>

static inline __attribute__((always_inline)) simd_float4 revenant_lanes4_1(simd_float4 x, float (*f)(float))
{
    return (simd_float4){f(x.x), f(x.y), f(x.z), f(x.w)};
}

static inline __attribute__((always_inline)) simd_float4 revenant_lanes4_2(simd_float4 x, simd_float4 y, float (*f)(float, float))
{
    return (simd_float4){f(x.x, y.x), f(x.y, y.y), f(x.z, y.z), f(x.w, y.w)};
}

static inline __attribute__((always_inline)) simd_float4 revenant_lanes4_3(simd_float4 x, simd_float4 y, simd_float4 z, float (*f)(float, float, float))
{
    return (simd_float4){f(x.x, y.x, z.x), f(x.y, y.y, z.y), f(x.z, y.z, z.z), f(x.w, y.w, z.w)};
}

static inline __attribute__((always_inline)) simd_double2 revenant_lanes2_1(simd_double2 x, double (*f)(double))
{
    return (simd_double2){f(x.x), f(x.y)};
}

static inline __attribute__((always_inline)) simd_double2 revenant_lanes2_2(simd_double2 x, simd_double2 y, double (*f)(double, double))
{
    return (simd_double2){f(x.x, y.x), f(x.y, y.y)};
}

static inline __attribute__((always_inline)) simd_double2 revenant_lanes2_3(simd_double2 x, simd_double2 y, simd_double2 z, double (*f)(double, double, double))
{
    return (simd_double2){f(x.x, y.x, z.x), f(x.y, y.y, z.y)};
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_acos_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, acosf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_acos_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, acos);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_acosh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, acoshf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_acosh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, acosh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_asin_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, asinf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_asin_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, asin);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_asinh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, asinhf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_asinh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, asinh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_atan_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, atanf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_atan_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, atan);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_atanh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, atanhf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_atanh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, atanh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_cbrt_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, cbrtf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_cbrt_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, cbrt);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_cos_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, cosf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_cos_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, cos);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_cosh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, coshf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_cosh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, cosh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_cospi_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, revenant_cospif);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_cospi_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, revenant_cospi);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_erf_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, erff);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_erf_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, erf);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_erfc_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, erfcf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_erfc_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, erfc);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_exp10_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, revenant_exp10f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_exp10_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, revenant_exp10);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_exp2_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, exp2f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_exp2_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, exp2);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_exp_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, expf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_exp_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, exp);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_expm1_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, expm1f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_expm1_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, expm1);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_lgamma_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, lgammaf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_lgamma_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, lgamma);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_log10_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, log10f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_log10_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, log10);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_log1p_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, log1pf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_log1p_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, log1p);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_log2_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, log2f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_log2_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, log2);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_log_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, logf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_log_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, log);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_round_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, roundf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_round_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, round);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_sin_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, sinf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_sin_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, sin);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_sinh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, sinhf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_sinh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, sinh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_sinpi_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, revenant_sinpif);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_sinpi_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, revenant_sinpi);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_tan_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, tanf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_tan_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, tan);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_tanh_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, tanhf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_tanh_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, tanh);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_tanpi_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, revenant_tanpif);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_tanpi_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, revenant_tanpi);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_tgamma_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, tgammaf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_tgamma_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, tgamma);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_atan2_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, atan2f);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_atan2_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, atan2);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_fmod_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, fmodf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_fmod_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, fmod);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_hypot_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, hypotf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_hypot_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, hypot);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_nextafter_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, nextafterf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_nextafter_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, nextafter);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_pow_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, powf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_pow_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, pow);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_remainder_f4)(simd_float4 x, simd_float4 y)
{
    return revenant_lanes4_2(x, y, remainderf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_remainder_d2)(simd_double2 x, simd_double2 y)
{
    return revenant_lanes2_2(x, y, remainder);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(_simd_fma_f4)(simd_float4 x, simd_float4 y, simd_float4 z)
{
    return revenant_lanes4_3(x, y, z, fmaf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(_simd_fma_d2)(simd_double2 x, simd_double2 y, simd_double2 z)
{
    return revenant_lanes2_3(x, y, z, fma);
}

__attribute__((visibility("default"))) void BACKPORT_IMPL(_simd_sincos_f4)(simd_float4 x, simd_float4 *sinp, simd_float4 *cosp)
{
    *sinp = revenant_lanes4_1(x, sinf);
    *cosp = revenant_lanes4_1(x, cosf);
}

__attribute__((visibility("default"))) void BACKPORT_IMPL(_simd_sincos_d2)(simd_double2 x, simd_double2 *sinp, simd_double2 *cosp)
{
    *sinp = revenant_lanes2_1(x, sin);
    *cosp = revenant_lanes2_1(x, cos);
}

__attribute__((visibility("default"))) void BACKPORT_IMPL(_simd_sincospi_f4)(simd_float4 x, simd_float4 *sinp, simd_float4 *cosp)
{
    *sinp = revenant_lanes4_1(x, revenant_sinpif);
    *cosp = revenant_lanes4_1(x, revenant_cospif);
}

__attribute__((visibility("default"))) void BACKPORT_IMPL(_simd_sincospi_d2)(simd_double2 x, simd_double2 *sinp, simd_double2 *cosp)
{
    *sinp = revenant_lanes2_1(x, revenant_sinpi);
    *cosp = revenant_lanes2_1(x, revenant_cospi);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(__sin_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, sinf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(__sin_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, sin);
}

__attribute__((visibility("default"))) simd_float4 BACKPORT_IMPL(__cos_f4)(simd_float4 x)
{
    return revenant_lanes4_1(x, cosf);
}

__attribute__((visibility("default"))) simd_double2 BACKPORT_IMPL(__cos_d2)(simd_double2 x)
{
    return revenant_lanes2_1(x, cos);
}
