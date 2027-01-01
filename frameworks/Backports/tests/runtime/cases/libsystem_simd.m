#import "../app/revenant_check.h"
#import <Foundation/Foundation.h>
#import <math.h>
#import <simd/simd.h>

typedef struct {
    double sinval;
    double cosval;
} revenant_case_double_pair;

typedef struct {
    float sinval;
    float cosval;
} revenant_case_float_pair;

extern revenant_case_double_pair __sincos_stret(double);
extern revenant_case_float_pair __sincosf_stret(float);
extern revenant_case_double_pair __sincospi_stret(double);
extern double __exp10(double);
extern float __exp10f(float);
extern double __sinpi(double);
extern double __cospi(double);
extern double __tanpi(double);
extern simd_float4x4 __invert_f4(simd_float4x4);
extern simd_double2x2 __invert_d2(simd_double2x2);
extern simd_float4 _simd_sin_f4(simd_float4);
extern simd_double2 _simd_exp10_d2(simd_double2);
extern simd_float4 _simd_sinpi_f4(simd_float4);
extern void _simd_sincos_d2(simd_double2, simd_double2 *, simd_double2 *);
extern float _simd_orient_vf2(simd_float2, simd_float2);
extern double _simd_orient_pd2(simd_double2, simd_double2, simd_double2);
extern double _simd_insphere_pd3(const double *);
extern _Float16 __fabsf16(_Float16);
extern _Float16 _simd_orient_vh2(simd_half2, simd_half2);

REVENANT_CASE(libsystem_simd)
{
    simd_float4 sines = _simd_sin_f4((simd_float4){0.5f, -1.0f, 0.0f, 2.0f});
    revenant_expect_true(@"_simd_sin_f4 matches sinf on four lanes",
                         (fabsf(sines.x - sinf(0.5f)) < 1e-6f && fabsf(sines.y - sinf(-1.0f)) < 1e-6f
                          && sines.z == 0.0f && fabsf(sines.w - sinf(2.0f)) < 1e-6f) != (BOOL)negative,
                         [NSString stringWithFormat:@"lanes %g %g %g %g", sines.x, sines.y, sines.z, sines.w]);

    simd_double2 powers = _simd_exp10_d2((simd_double2){2.0, -1.0});
    revenant_expect_true(@"_simd_exp10_d2 gives 100 and 0.1",
                         (powers.x == 100.0 && fabs(powers.y - 0.1) < 1e-15) != (BOOL)negative,
                         [NSString stringWithFormat:@"lanes %.17g %.17g", powers.x, powers.y]);

    revenant_expect_true(@"__exp10 and __exp10f agree with 10^x",
                         (__exp10(3.0) == 1000.0 && __exp10f(2.0f) == 100.0f) != (BOOL)negative,
                         [NSString stringWithFormat:@"%.17g %g", __exp10(3.0), __exp10f(2.0f)]);

    revenant_expect_true(@"__sinpi, __cospi and __tanpi hit the exact points",
                         (__sinpi(0.5) == 1.0 && __cospi(1.0) == -1.0 && __cospi(0.5) == 0.0 && fabs(__tanpi(0.25) - 1.0) < 1e-15)
                             != (BOOL)negative,
                         [NSString stringWithFormat:@"%g %g %g %.17g", __sinpi(0.5), __cospi(1.0), __cospi(0.5), __tanpi(0.25)]);

    revenant_case_double_pair both = __sincos_stret(0.5);
    revenant_expect_true(@"__sincos_stret returns sin and cos of the argument",
                         (both.sinval == sin(0.5) && both.cosval == cos(0.5)) != (BOOL)negative,
                         [NSString stringWithFormat:@"%.17g %.17g", both.sinval, both.cosval]);

    revenant_case_float_pair float_both = __sincosf_stret(0.5f);
    revenant_case_double_pair pi_both = __sincospi_stret(0.25);
    revenant_expect_true(@"__sincosf_stret and __sincospi_stret return their pairs",
                         (float_both.sinval == sinf(0.5f) && float_both.cosval == cosf(0.5f)
                          && fabs(pi_both.sinval - sqrt(0.5)) < 1e-15 && fabs(pi_both.cosval - sqrt(0.5)) < 1e-15) != (BOOL)negative,
                         [NSString stringWithFormat:@"%g %g %.17g %.17g", float_both.sinval, float_both.cosval, pi_both.sinval, pi_both.cosval]);

    simd_float4x4 scale = {{{2, 0, 0, 0}, {0, 4, 0, 0}, {0, 0, 8, 0}, {0, 0, 0, 16}}};
    simd_float4x4 inverse = __invert_f4(scale);
    revenant_expect_true(@"__invert_f4 inverts a diagonal matrix exactly",
                         (inverse.columns[0][0] == 0.5f && inverse.columns[1][1] == 0.25f && inverse.columns[2][2] == 0.125f
                          && inverse.columns[3][3] == 0.0625f && inverse.columns[1][0] == 0.0f) != (BOOL)negative,
                         [NSString stringWithFormat:@"%g %g %g %g", inverse.columns[0][0], inverse.columns[1][1], inverse.columns[2][2], inverse.columns[3][3]]);

    simd_double2x2 half = {{{2, 0}, {1, 4}}};
    simd_double2x2 half_inverse = __invert_d2(half);
    revenant_expect_true(@"__invert_d2 inverts a 2x2 matrix",
                         (fabs(half_inverse.columns[0][0] - 0.5) < 1e-15 && fabs(half_inverse.columns[1][1] - 0.25) < 1e-15
                          && fabs(half_inverse.columns[0][1] - 0.0) < 1e-15 && fabs(half_inverse.columns[1][0] + 0.125) < 1e-15) != (BOOL)negative,
                         [NSString stringWithFormat:@"%.17g %.17g", half_inverse.columns[1][0], half_inverse.columns[0][0]]);

    simd_float4 pi_sines = _simd_sinpi_f4((simd_float4){0.5f, 1.0f, 0.25f, -0.5f});
    revenant_expect_true(@"_simd_sinpi_f4 hits 1, 0, sqrt(0.5) and -1",
                         (pi_sines.x == 1.0f && pi_sines.y == 0.0f && fabsf(pi_sines.z - sqrtf(0.5f)) < 1e-6f && pi_sines.w == -1.0f)
                             != (BOOL)negative,
                         [NSString stringWithFormat:@"%g %g %g %g", pi_sines.x, pi_sines.y, pi_sines.z, pi_sines.w]);

    simd_double2 sin_d, cos_d;
    _simd_sincos_d2((simd_double2){0.5, 1.0}, &sin_d, &cos_d);
    revenant_expect_true(@"_simd_sincos_d2 writes both lanes",
                         (sin_d.x == sin(0.5) && cos_d.y == cos(1.0)) != (BOOL)negative,
                         [NSString stringWithFormat:@"%.17g %.17g", sin_d.x, cos_d.y]);

    revenant_expect_true(@"matrix_identity_float4x4 is the identity",
                         (matrix_identity_float4x4.columns[0][0] == 1.0f && matrix_identity_float4x4.columns[1][1] == 1.0f
                          && matrix_identity_float4x4.columns[3][3] == 1.0f && matrix_identity_float4x4.columns[2][0] == 0.0f)
                             != (BOOL)negative,
                         [NSString stringWithFormat:@"%g %g", matrix_identity_float4x4.columns[0][0], matrix_identity_float4x4.columns[2][0]]);

    revenant_expect_true(@"_simd_orient_vf2 is positive for e1, e2 and negative for e2, e1",
                         (_simd_orient_vf2((simd_float2){1, 0}, (simd_float2){0, 1}) > 0
                          && _simd_orient_vf2((simd_float2){0, 1}, (simd_float2){1, 0}) < 0) != (BOOL)negative,
                         @"");

    double unit_simplex[20] = {0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.1, 0.1, 0.1, 0};
    revenant_expect_true(@"_simd_insphere_pd3 gives -0.27 for a point inside the simplex's sphere",
                         (fabs(_simd_insphere_pd3(unit_simplex) + 0.27) < 1e-15) != (BOOL)negative,
                         [NSString stringWithFormat:@"%.17g", _simd_insphere_pd3(unit_simplex)]);

    revenant_expect_true(@"__fabsf16 of -2 is 2, and the half orientation has the sign of the determinant",
                         (__fabsf16(-2.0f16) == 2.0f16 && _simd_orient_vh2((simd_half2){1, 0}, (simd_half2){0, 1}) > 0) != (BOOL)negative,
                         @"");
}
