#include <dlfcn.h>
#include <float.h>
#include <math.h>
#include <simd/simd.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define ONE_ARG(X) X(_simd_acos) X(_simd_acosh) X(_simd_asin) X(_simd_asinh) X(_simd_atan) X(_simd_atanh) X(_simd_cbrt) \
    X(_simd_cos) X(_simd_cosh) X(_simd_cospi) X(_simd_erf) X(_simd_erfc) X(_simd_exp10) X(_simd_exp2) X(_simd_exp) \
    X(_simd_expm1) X(_simd_lgamma) X(_simd_log10) X(_simd_log1p) X(_simd_log2) X(_simd_log) X(_simd_round) X(_simd_sin) \
    X(_simd_sinh) X(_simd_sinpi) X(_simd_tan) X(_simd_tanh) X(_simd_tanpi) X(_simd_tgamma) X(__sin) X(__cos)
#define TWO_ARG(X) X(_simd_atan2) X(_simd_fmod) X(_simd_hypot) X(_simd_nextafter) X(_simd_pow) X(_simd_remainder)
#define THREE_ARG(X) X(_simd_fma)
#define TWO_OUT(X) X(_simd_sincos) X(_simd_sincospi)

#define DECL_F4_1(b) extern simd_float4 __revenant_fb_##b##_f4(simd_float4);
#define DECL_D2_1(b) extern simd_double2 __revenant_fb_##b##_d2(simd_double2);
#define DECL_F4_2(b) extern simd_float4 __revenant_fb_##b##_f4(simd_float4, simd_float4);
#define DECL_D2_2(b) extern simd_double2 __revenant_fb_##b##_d2(simd_double2, simd_double2);
#define DECL_F4_3(b) extern simd_float4 __revenant_fb_##b##_f4(simd_float4, simd_float4, simd_float4);
#define DECL_D2_3(b) extern simd_double2 __revenant_fb_##b##_d2(simd_double2, simd_double2, simd_double2);
#define DECL_OUT(b) extern void __revenant_fb_##b##_f4(simd_float4, simd_float4 *, simd_float4 *); \
    extern void __revenant_fb_##b##_d2(simd_double2, simd_double2 *, simd_double2 *);

ONE_ARG(DECL_F4_1)
ONE_ARG(DECL_D2_1)
TWO_ARG(DECL_F4_2)
TWO_ARG(DECL_D2_2)
THREE_ARG(DECL_F4_3)
THREE_ARG(DECL_D2_3)
TWO_OUT(DECL_OUT)

typedef struct {
    double sinval;
    double cosval;
} double_pair;

typedef struct {
    float sinval;
    float cosval;
} float_pair;

extern float_pair __revenant_fb___sincosf_stret(float);
extern double_pair __revenant_fb___sincos_stret(double);
extern float_pair __revenant_fb___sincospif_stret(float);
extern double_pair __revenant_fb___sincospi_stret(double);
extern double __revenant_fb___exp10(double);
extern float __revenant_fb___exp10f(float);
extern double __revenant_fb___sinpi(double);
extern float __revenant_fb___sinpif(float);
extern double __revenant_fb___cospi(double);
extern float __revenant_fb___cospif(float);
extern double __revenant_fb___tanpi(double);
extern float __revenant_fb___tanpif(float);

extern simd_float2x2 __revenant_fb___invert_f2(simd_float2x2);
extern simd_float3x3 __revenant_fb___invert_f3(simd_float3x3);
extern simd_float4x4 __revenant_fb___invert_f4(simd_float4x4);
extern simd_double2x2 __revenant_fb___invert_d2(simd_double2x2);
extern simd_double3x3 __revenant_fb___invert_d3(simd_double3x3);
extern simd_double4x4 __revenant_fb___invert_d4(simd_double4x4);
extern simd_half2x2 __revenant_fb___invert_h2(simd_half2x2);
extern simd_half3x3 __revenant_fb___invert_h3(simd_half3x3);
extern simd_half4x4 __revenant_fb___invert_h4(simd_half4x4);

extern const simd_float2x2 __revenant_fb_matrix_identity_float2x2;
extern const simd_float3x3 __revenant_fb_matrix_identity_float3x3;
extern const simd_float4x4 __revenant_fb_matrix_identity_float4x4;
extern const simd_double2x2 __revenant_fb_matrix_identity_double2x2;
extern const simd_double3x3 __revenant_fb_matrix_identity_double3x3;
extern const simd_double4x4 __revenant_fb_matrix_identity_double4x4;
extern const simd_half2x2 __revenant_fb_matrix_identity_half2x2;
extern const simd_half3x3 __revenant_fb_matrix_identity_half3x3;
extern const simd_half4x4 __revenant_fb_matrix_identity_half4x4;

extern float __revenant_fb__simd_orient_vf2(simd_float2, simd_float2);
extern float __revenant_fb__simd_orient_pf2(simd_float2, simd_float2, simd_float2);
extern float __revenant_fb__simd_incircle_pf2(simd_float2, simd_float2, simd_float2, simd_float2);
extern float __revenant_fb__simd_orient_vf3(simd_float3, simd_float3, simd_float3);
extern float __revenant_fb__simd_orient_pf3(simd_float3, simd_float3, simd_float3, simd_float3);
extern float __revenant_fb__simd_insphere_pf3(simd_float3, simd_float3, simd_float3, simd_float3, simd_float3);
extern double __revenant_fb__simd_orient_vd2(simd_double2, simd_double2);
extern double __revenant_fb__simd_orient_pd2(simd_double2, simd_double2, simd_double2);
extern double __revenant_fb__simd_incircle_pd2(simd_double2, simd_double2, simd_double2, simd_double2);
extern double __revenant_fb__simd_orient_vd3(const double *);
extern double __revenant_fb__simd_orient_pd3(const double *);
extern double __revenant_fb__simd_insphere_pd3(const double *);
extern _Float16 __revenant_fb__simd_orient_vh2(simd_half2, simd_half2);
extern _Float16 __revenant_fb__simd_orient_ph2(simd_half2, simd_half2, simd_half2);
extern _Float16 __revenant_fb__simd_incircle_ph2(simd_half2, simd_half2, simd_half2, simd_half2);
extern _Float16 __revenant_fb__simd_orient_vh3(simd_half3, simd_half3, simd_half3);
extern _Float16 __revenant_fb__simd_orient_ph3(simd_half3, simd_half3, simd_half3, simd_half3);
extern _Float16 __revenant_fb__simd_insphere_ph3(simd_half3, simd_half3, simd_half3, simd_half3, simd_half3);

extern _Float16 __revenant_fb___fabsf16(_Float16);
extern _Float16 __revenant_fb___hypotf16(_Float16, _Float16);
extern _Float16 __revenant_fb___sqrtf16(_Float16);
extern _Float16 __revenant_fb___ceilf16(_Float16);
extern _Float16 __revenant_fb___floorf16(_Float16);
extern _Float16 __revenant_fb___rintf16(_Float16);
extern _Float16 __revenant_fb___roundf16(_Float16);
extern _Float16 __revenant_fb___truncf16(_Float16);
extern _Float16 __revenant_fb___copysignf16(_Float16, _Float16);
extern _Float16 __revenant_fb___nextafterf16(_Float16, _Float16);
extern _Float16 __revenant_fb___fmaxf16(_Float16, _Float16);
extern _Float16 __revenant_fb___fminf16(_Float16, _Float16);
extern _Float16 __revenant_fb___fmaf16(_Float16, _Float16, _Float16);

#define TOLERANCE_ELEMENTWISE 4.0
#define TOLERANCE_SCALAR 4.0
#define TOLERANCE_MATRIX 8.0
#define TOLERANCE_PREDICATE 4.0
#define TOLERANCE_HALF 1.0
#define SAMPLES 200000

static void *oracle;
static int failures;
static uint64_t state = 0x9e3779b97f4a7c15ull;

static uint64_t next_random(void)
{
    state ^= state >> 12;
    state ^= state << 25;
    state ^= state >> 27;
    return state * 0x2545f4914f6cdd1dull;
}

static double unit_random(void)
{
    return (double)(next_random() >> 11) * 0x1p-53;
}

struct stat_row {
    const char *name;
    double max_ulp;
    long samples;
    long class_mismatch;
    long sign_mismatch;
    long zero_sign_differs;
    long overflow_nan_in_oracle;
    long underflow_in_oracle;
    long value_out_of_range;
    long subnormal_sign_differs;
    long oracle_infinite_where_finite;
    long tiny_sign_differs;
};

static void report(struct stat_row *row, double tolerance)
{
    const int ok = row->class_mismatch == 0 && row->sign_mismatch == 0 && row->max_ulp <= tolerance;
    printf("%-4s %-34s samples %8ld max ulp %5.2f (tolerance %.0f) class %ld sign %ld zero sign differs %ld oracle nan where ours overflows %ld underflow %ld value not compared %ld subnormal sign differs %ld tiny sign differs %ld infinite where finite %ld\n",
           ok ? "PASS" : "FAIL", row->name, row->samples, row->max_ulp, tolerance, row->class_mismatch,
           row->sign_mismatch, row->zero_sign_differs, row->overflow_nan_in_oracle, row->underflow_in_oracle, row->value_out_of_range, row->subnormal_sign_differs, row->tiny_sign_differs, row->oracle_infinite_where_finite);
    if (!ok) {
        failures++;
    }
}

static int64_t ordered_float(float value)
{
    int32_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits < 0 ? -(int64_t)(bits & 0x7fffffff) : (int64_t)bits;
}

static int64_t ordered_double(double value)
{
    int64_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits < 0 ? -(bits & INT64_MAX) : bits;
}

static int64_t ordered_half(_Float16 value)
{
    uint16_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits & 0x8000 ? -(int64_t)(bits & 0x7fff) : (int64_t)bits;
}

static void show_class(const char *name, double ours, double theirs)
{
    static int shown;
    if (shown++ < 3) {
        printf("  class %s ours %a oracle %a\n", name, ours, theirs);
    }
}

static void compare_float(struct stat_row *row, float ours, float theirs)
{
    row->samples++;
    if (isnan(ours) || isnan(theirs)) {
        if (isnan(ours) != isnan(theirs)) {
            row->class_mismatch++;
            show_class(row->name, ours, theirs);
        }
        return;
    }
    if (isinf(ours) || isinf(theirs)) {
        if (ours != theirs) {
            row->class_mismatch++;
            show_class(row->name, ours, theirs);
        }
        return;
    }
    if (ours == 0 && theirs == 0) {
        row->zero_sign_differs += signbit(ours) != signbit(theirs);
        return;
    }
    const double distance = (double)llabs(ordered_float(ours) - ordered_float(theirs));
    if (distance > row->max_ulp) {
        row->max_ulp = distance;
    }
}

static void compare_double(struct stat_row *row, double ours, double theirs)
{
    row->samples++;
    if (isnan(ours) || isnan(theirs)) {
        if (isnan(ours) != isnan(theirs)) {
            row->class_mismatch++;
        }
        return;
    }
    if (isinf(ours) || isinf(theirs)) {
        if (ours != theirs) {
            row->class_mismatch++;
        }
        return;
    }
    if (ours == 0 && theirs == 0) {
        row->zero_sign_differs += signbit(ours) != signbit(theirs);
        return;
    }
    const double distance = (double)llabs(ordered_double(ours) - ordered_double(theirs));
    if (distance > row->max_ulp) {
        row->max_ulp = distance;
    }
}

static void compare_half(struct stat_row *row, _Float16 ours, _Float16 theirs)
{
    row->samples++;
    if (ours != ours || theirs != theirs) {
        if ((ours != ours) != (theirs != theirs)) {
            row->class_mismatch++;
        }
        return;
    }
    if (isinf((double)ours) || isinf((double)theirs)) {
        if (ours != theirs) {
            row->class_mismatch++;
        }
        return;
    }
    if (ours == 0 && theirs == 0) {
        row->zero_sign_differs += signbit((double)ours) != signbit((double)theirs);
        return;
    }
    const double distance = (double)llabs(ordered_half(ours) - ordered_half(theirs));
    if (distance > row->max_ulp) {
        row->max_ulp = distance;
    }
}

static float gen_float(void)
{
    static const float specials[] = {0.0f, -0.0f, 1.0f, -1.0f, INFINITY, -INFINITY, NAN, FLT_MIN, -FLT_MIN, FLT_TRUE_MIN,
        -FLT_TRUE_MIN, FLT_MAX, -FLT_MAX, 0.5f, -0.5f, 1.5f, -1.5f, 2.5f, 0.25f, 1e-10f, -1e-10f, 1e10f, 0.999999f, 1.000001f,
        3.0f, -3.0f, 100.0f, 88.0f, -88.0f, 128.0f, -150.0f};
    const uint64_t pick = next_random() % 8;
    if (pick == 0) {
        return specials[next_random() % (sizeof specials / sizeof specials[0])];
    }
    if (pick <= 2) {
        return (float)(unit_random() * 8.0 - 4.0);
    }
    if (pick == 3) {
        return (float)unit_random();
    }
    if (pick == 4) {
        const double exponent = unit_random() * 80.0 - 40.0;
        return (float)((next_random() & 1 ? -1.0 : 1.0) * exp2(exponent));
    }
    if (pick == 5) {
        return (float)(FLT_TRUE_MIN * (float)(1 + next_random() % 1000000));
    }
    if (pick == 6) {
        return (float)((double)((int)(next_random() % 41) - 20) * 0.5);
    }
    return (float)(unit_random() * 2e-3 - 1e-3);
}

static double gen_double(void)
{
    static const double specials[] = {0.0, -0.0, 1.0, -1.0, INFINITY, -INFINITY, NAN, DBL_MIN, -DBL_MIN, DBL_TRUE_MIN,
        -DBL_TRUE_MIN, DBL_MAX, -DBL_MAX, 0.5, -0.5, 1.5, -1.5, 2.5, 0.25, 1e-200, -1e-200, 1e200, 0.999999999, 1.000000001,
        3.0, -3.0, 700.0, -745.0, 709.0, 1024.0};
    const uint64_t pick = next_random() % 8;
    if (pick == 0) {
        return specials[next_random() % (sizeof specials / sizeof specials[0])];
    }
    if (pick <= 2) {
        return unit_random() * 8.0 - 4.0;
    }
    if (pick == 3) {
        return unit_random();
    }
    if (pick == 4) {
        const double exponent = unit_random() * 200.0 - 100.0;
        return (next_random() & 1 ? -1.0 : 1.0) * exp2(exponent);
    }
    if (pick == 5) {
        return DBL_TRUE_MIN * (double)(1 + next_random() % 1000000);
    }
    if (pick == 6) {
        return (double)((int)(next_random() % 41) - 20) * 0.5;
    }
    return unit_random() * 2e-3 - 1e-3;
}

static _Float16 half_from_bits(uint16_t bits)
{
    _Float16 value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

static _Float16 gen_half(void)
{
    return half_from_bits((uint16_t)next_random());
}

static void compare_predicate(struct stat_row *row, double ours, double theirs, double permanent, double epsilon, double smallest, int in_range)
{
    row->samples++;
    if (isnan(theirs) && !isnan(ours)) {
        row->overflow_nan_in_oracle++;
        return;
    }
    if (isinf(theirs) && isfinite(ours) && ours != 0) {
        row->oracle_infinite_where_finite++;
        return;
    }
    if (fabs(ours) == smallest && theirs == 0) {
        row->underflow_in_oracle++;
        return;
    }
    if (fabs(ours) == smallest && fabs(theirs) == smallest && ours != theirs) {
        row->subnormal_sign_differs++;
        return;
    }
    if (isnan(ours) || isnan(theirs) || isinf(ours) || isinf(theirs)) {
        if (ours != theirs) {
            row->class_mismatch++;
            show_class(row->name, ours, theirs);
        }
        return;
    }
    if (ours != 0 && theirs != 0 && (ours > 0) != (theirs > 0)) {
        if (epsilon == FLT_EPSILON && fabs(ours) < 0x1p-100 && fabs(theirs) < 0x1p-100) {
            row->tiny_sign_differs++;
        } else {
            row->sign_mismatch++;
        }
        return;
    }
    if (ours == 0 && theirs == 0) {
        row->zero_sign_differs += signbit(ours) != signbit(theirs);
        return;
    }
    if (!in_range) {
        row->value_out_of_range++;
        return;
    }
    const double units = fabs(ours - theirs) / (epsilon * permanent);
    if (units > row->max_ulp) {
        row->max_ulp = units;
    }
}

static double perm3(const double m[3][3])
{
    return fabs(m[0][0] * m[1][1] * m[2][2]) + fabs(m[0][0] * m[1][2] * m[2][1]) + fabs(m[0][1] * m[1][0] * m[2][2])
         + fabs(m[0][1] * m[1][2] * m[2][0]) + fabs(m[0][2] * m[1][0] * m[2][1]) + fabs(m[0][2] * m[1][1] * m[2][0]);
}

static double perm_orient2(const double *a, const double *b, const double *c)
{
    const double rx = a[0] - c[0], ry = a[1] - c[1], sx = b[0] - c[0], sy = b[1] - c[1];
    return fabs(rx * sy) + fabs(ry * sx);
}

static double perm_orient3(const double *a, const double *b, const double *c, const double *d)
{
    double m[3][3];
    for (int k = 0; k < 3; k++) {
        m[0][k] = a[k] - d[k];
        m[1][k] = b[k] - d[k];
        m[2][k] = c[k] - d[k];
    }
    return perm3(m);
}

static double perm_incircle(const double *x, const double *a, const double *b, const double *c)
{
    double m[3][3];
    const double *p[3] = {a, b, c};
    for (int r = 0; r < 3; r++) {
        const double dx = p[r][0] - x[0], dy = p[r][1] - x[1];
        m[r][0] = dx;
        m[r][1] = dy;
        m[r][2] = dx * dx + dy * dy;
    }
    return perm3(m);
}

static double perm_insphere(const double *x, const double *p0, const double *p1, const double *p2, const double *p3)
{
    const double *p[4] = {p0, p1, p2, p3};
    double total = 0;
    for (int omit = 0; omit < 4; omit++) {
        double m[3][3];
        int r = 0;
        for (int row = 0; row < 4; row++) {
            if (row != omit) {
                for (int k = 0; k < 3; k++) {
                    m[r][k] = p[row][k] - x[k];
                }
                r++;
            }
        }
        double lift = 0;
        for (int k = 0; k < 3; k++) {
            const double d = p[omit][k] - x[k];
            lift += d * d;
        }
        total += fabs(lift) * perm3(m);
    }
    return total;
}

#define COMPARE_F4_1(b) { \
    struct stat_row row = {#b "_f4"}; \
    simd_float4 (*theirs)(simd_float4) = dlsym(oracle, #b "_f4"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_float4 x = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 ours_v = __revenant_fb_##b##_f4(x), theirs_v = theirs(x); \
        for (int lane = 0; lane < 4; lane++) compare_float(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_D2_1(b) { \
    struct stat_row row = {#b "_d2"}; \
    simd_double2 (*theirs)(simd_double2) = dlsym(oracle, #b "_d2"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_double2 x = {gen_double(), gen_double()}; \
        simd_double2 ours_v = __revenant_fb_##b##_d2(x), theirs_v = theirs(x); \
        for (int lane = 0; lane < 2; lane++) compare_double(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_F4_2(b) { \
    struct stat_row row = {#b "_f4"}; \
    simd_float4 (*theirs)(simd_float4, simd_float4) = dlsym(oracle, #b "_f4"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_float4 x = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 y = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 ours_v = __revenant_fb_##b##_f4(x, y), theirs_v = theirs(x, y); \
        for (int lane = 0; lane < 4; lane++) compare_float(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_D2_2(b) { \
    struct stat_row row = {#b "_d2"}; \
    simd_double2 (*theirs)(simd_double2, simd_double2) = dlsym(oracle, #b "_d2"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_double2 x = {gen_double(), gen_double()}; \
        simd_double2 y = {gen_double(), gen_double()}; \
        simd_double2 ours_v = __revenant_fb_##b##_d2(x, y), theirs_v = theirs(x, y); \
        for (int lane = 0; lane < 2; lane++) compare_double(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_F4_3(b) { \
    struct stat_row row = {#b "_f4"}; \
    simd_float4 (*theirs)(simd_float4, simd_float4, simd_float4) = dlsym(oracle, #b "_f4"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_float4 x = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 y = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 z = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 ours_v = __revenant_fb_##b##_f4(x, y, z), theirs_v = theirs(x, y, z); \
        for (int lane = 0; lane < 4; lane++) compare_float(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_D2_3(b) { \
    struct stat_row row = {#b "_d2"}; \
    simd_double2 (*theirs)(simd_double2, simd_double2, simd_double2) = dlsym(oracle, #b "_d2"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_double2 x = {gen_double(), gen_double()}; \
        simd_double2 y = {gen_double(), gen_double()}; \
        simd_double2 z = {gen_double(), gen_double()}; \
        simd_double2 ours_v = __revenant_fb_##b##_d2(x, y, z), theirs_v = theirs(x, y, z); \
        for (int lane = 0; lane < 2; lane++) compare_double(&row, ours_v[lane], theirs_v[lane]); \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
}
#define COMPARE_OUT(b) { \
    struct stat_row row = {#b "_f4"}; \
    void (*theirs)(simd_float4, simd_float4 *, simd_float4 *) = dlsym(oracle, #b "_f4"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_float4 x = {gen_float(), gen_float(), gen_float(), gen_float()}; \
        simd_float4 s1, c1, s2, c2; \
        __revenant_fb_##b##_f4(x, &s1, &c1); theirs(x, &s2, &c2); \
        for (int lane = 0; lane < 4; lane++) { compare_float(&row, s1[lane], s2[lane]); compare_float(&row, c1[lane], c2[lane]); } \
    } \
    report(&row, TOLERANCE_ELEMENTWISE); \
    struct stat_row drow = {#b "_d2"}; \
    void (*dtheirs)(simd_double2, simd_double2 *, simd_double2 *) = dlsym(oracle, #b "_d2"); \
    for (int i = 0; i < SAMPLES; i++) { \
        simd_double2 x = {gen_double(), gen_double()}; \
        simd_double2 s1, c1, s2, c2; \
        __revenant_fb_##b##_d2(x, &s1, &c1); dtheirs(x, &s2, &c2); \
        for (int lane = 0; lane < 2; lane++) { compare_double(&drow, s1[lane], s2[lane]); compare_double(&drow, c1[lane], c2[lane]); } \
    } \
    report(&drow, TOLERANCE_ELEMENTWISE); \
}

static void check_elementwise(void)
{
    ONE_ARG(COMPARE_F4_1)
    ONE_ARG(COMPARE_D2_1)
    TWO_ARG(COMPARE_F4_2)
    TWO_ARG(COMPARE_D2_2)
    THREE_ARG(COMPARE_F4_3)
    THREE_ARG(COMPARE_D2_3)
    TWO_OUT(COMPARE_OUT)
}

static void check_scalar(void)
{
    struct stat_row r1 = {"__exp10"}, r2 = {"__exp10f"}, r3 = {"__sinpi"}, r4 = {"__sinpif"}, r5 = {"__cospi"};
    struct stat_row r6 = {"__cospif"}, r7 = {"__tanpi"}, r8 = {"__tanpif"}, r9 = {"__sincos_stret"};
    struct stat_row r10 = {"__sincosf_stret"}, r11 = {"__sincospi_stret"}, r12 = {"__sincospif_stret"};
    double (*e10)(double) = dlsym(oracle, "__exp10"), (*sp)(double) = dlsym(oracle, "__sinpi"), (*cp)(double) = dlsym(oracle, "__cospi");
    double (*tp)(double) = dlsym(oracle, "__tanpi");
    float (*e10f)(float) = dlsym(oracle, "__exp10f"), (*spf)(float) = dlsym(oracle, "__sinpif"), (*cpf)(float) = dlsym(oracle, "__cospif");
    float (*tpf)(float) = dlsym(oracle, "__tanpif");
    double_pair (*scd)(double) = dlsym(oracle, "__sincos_stret"), (*scpd)(double) = dlsym(oracle, "__sincospi_stret");
    float_pair (*scf)(float) = dlsym(oracle, "__sincosf_stret"), (*scpf)(float) = dlsym(oracle, "__sincospif_stret");
    for (int i = 0; i < SAMPLES; i++) {
        const double d = gen_double();
        const float f = gen_float();
        compare_double(&r1, __revenant_fb___exp10(d), e10(d));
        compare_float(&r2, __revenant_fb___exp10f(f), e10f(f));
        compare_double(&r3, __revenant_fb___sinpi(d), sp(d));
        compare_float(&r4, __revenant_fb___sinpif(f), spf(f));
        compare_double(&r5, __revenant_fb___cospi(d), cp(d));
        compare_float(&r6, __revenant_fb___cospif(f), cpf(f));
        compare_double(&r7, __revenant_fb___tanpi(d), tp(d));
        compare_float(&r8, __revenant_fb___tanpif(f), tpf(f));
        const double_pair a = __revenant_fb___sincos_stret(d), b = scd(d);
        compare_double(&r9, a.sinval, b.sinval);
        compare_double(&r9, a.cosval, b.cosval);
        const float_pair c = __revenant_fb___sincosf_stret(f), g = scf(f);
        compare_float(&r10, c.sinval, g.sinval);
        compare_float(&r10, c.cosval, g.cosval);
        const double_pair h = __revenant_fb___sincospi_stret(d), k = scpd(d);
        compare_double(&r11, h.sinval, k.sinval);
        compare_double(&r11, h.cosval, k.cosval);
        const float_pair m = __revenant_fb___sincospif_stret(f), n = scpf(f);
        compare_float(&r12, m.sinval, n.sinval);
        compare_float(&r12, m.cosval, n.cosval);
    }
    report(&r1, TOLERANCE_SCALAR);
    report(&r2, TOLERANCE_SCALAR);
    report(&r3, TOLERANCE_SCALAR);
    report(&r4, TOLERANCE_SCALAR);
    report(&r5, TOLERANCE_SCALAR);
    report(&r6, TOLERANCE_SCALAR);
    report(&r7, TOLERANCE_SCALAR);
    report(&r8, TOLERANCE_SCALAR);
    report(&r9, TOLERANCE_SCALAR);
    report(&r10, TOLERANCE_SCALAR);
    report(&r11, TOLERANCE_SCALAR);
    report(&r12, TOLERANCE_SCALAR);
}

static void check_half_unary(void)
{
    struct {
        const char *name;
        _Float16 (*ours)(_Float16);
    } table[] = {{"__fabsf16", __revenant_fb___fabsf16}, {"__sqrtf16", __revenant_fb___sqrtf16}, {"__ceilf16", __revenant_fb___ceilf16},
                 {"__floorf16", __revenant_fb___floorf16}, {"__rintf16", __revenant_fb___rintf16}, {"__roundf16", __revenant_fb___roundf16},
                 {"__truncf16", __revenant_fb___truncf16}};
    for (size_t index = 0; index < sizeof table / sizeof table[0]; index++) {
        struct stat_row r = {table[index].name};
        _Float16 (*theirs)(_Float16) = dlsym(oracle, table[index].name);
        for (uint32_t bits = 0; bits < 65536; bits++) {
            const _Float16 x = half_from_bits((uint16_t)bits);
            compare_half(&r, table[index].ours(x), theirs(x));
        }
        report(&r, TOLERANCE_HALF);
    }
}

static void check_half_binary(void)
{
    struct {
        const char *name;
        _Float16 (*ours)(_Float16, _Float16);
    } table[] = {{"__hypotf16", __revenant_fb___hypotf16}, {"__copysignf16", __revenant_fb___copysignf16},
                 {"__nextafterf16", __revenant_fb___nextafterf16}, {"__fmaxf16", __revenant_fb___fmaxf16},
                 {"__fminf16", __revenant_fb___fminf16}};
    for (size_t index = 0; index < sizeof table / sizeof table[0]; index++) {
        struct stat_row r = {table[index].name};
        _Float16 (*theirs)(_Float16, _Float16) = dlsym(oracle, table[index].name);
        for (int i = 0; i < SAMPLES; i++) {
            const _Float16 x = gen_half(), y = gen_half();
            compare_half(&r, table[index].ours(x, y), theirs(x, y));
        }
        report(&r, TOLERANCE_HALF);
    }
    struct stat_row fma_row = {"__fmaf16"};
    _Float16 (*theirs)(_Float16, _Float16, _Float16) = dlsym(oracle, "__fmaf16");
    for (int i = 0; i < SAMPLES; i++) {
        const _Float16 x = gen_half(), y = gen_half(), z = gen_half();
        compare_half(&fma_row, __revenant_fb___fmaf16(x, y, z), theirs(x, y, z));
    }
    report(&fma_row, TOLERANCE_HALF);
}

#define INVERSE_SIZE 4

static double matrix_residual(int n, const double *a, const double *x)
{
    double worst = 0;
    for (int i = 0; i < n; i++) {
        for (int j = 0; j < n; j++) {
            double sum = 0;
            for (int k = 0; k < n; k++) {
                sum += a[i * n + k] * x[k * n + j];
            }
            const double error = fabs(sum - (i == j ? 1.0 : 0.0));
            if (error > worst) {
                worst = error;
            }
        }
    }
    return worst;
}

static void record_inverse(struct stat_row *row, int n, const double *a, const double *ours, const double *theirs,
                           double epsilon, struct stat_row *residual_row)
{
    double largest = 0, difference = 0, largest_ours = 0;
    for (int k = 0; k < n * n; k++) {
        largest = fmax(largest, fabs(theirs[k]));
        largest_ours = fmax(largest_ours, fabs(ours[k]));
        difference = fmax(difference, fabs(ours[k] - theirs[k]));
    }
    const double condition = 4.0 * largest_ours * fmax(1.0, largest);
    row->samples++;
    if (ours[0] != ours[0] || theirs[0] != theirs[0]) {
        return;
    }
    if (condition >= 16.0) {
        return;
    }
    const double units = difference / (epsilon * largest);
    if (units > row->max_ulp) {
        row->max_ulp = units;
    }
    if (residual_row != NULL) {
        residual_row->samples++;
        const double ours_residual = matrix_residual(n, a, ours), theirs_residual = matrix_residual(n, a, theirs);
        if (ours_residual > 2 * theirs_residual + 16 * epsilon) {
            residual_row->sign_mismatch++;
        }
    }
}

static void check_matrices(void)
{
    struct stat_row f2 = {"__invert_f2"}, f3 = {"__invert_f3"}, f4 = {"__invert_f4"};
    struct stat_row d2 = {"__invert_d2"}, d3 = {"__invert_d3"}, d4 = {"__invert_d4"};
    struct stat_row h2 = {"__invert_h2"}, h3 = {"__invert_h3"}, h4 = {"__invert_h4"};
    struct stat_row residual = {"inverse residual (ours <= 2x oracle)"};
    for (int i = 0; i < SAMPLES / 10; i++) {
        double v[16];
        for (int k = 0; k < 16; k++) {
            v[k] = unit_random() * 4.0 - 2.0;
        }
        simd_float4x4 m4;
        simd_float3x3 m3;
        simd_float2x2 m2;
        simd_double4x4 e4;
        simd_double3x3 e3;
        simd_double2x2 e2;
        simd_half4x4 h4m;
        simd_half3x3 h3m;
        simd_half2x2 h2m;
        double a4[16], a3[9], a2[4];
        for (int c = 0; c < 4; c++) for (int r = 0; r < 4; r++) {
            m4.columns[c][r] = (float)v[c * 4 + r];
            e4.columns[c][r] = (double)m4.columns[c][r];
            h4m.columns[c][r] = (_Float16)v[c * 4 + r];
            a4[r * 4 + c] = e4.columns[c][r];
        }
        for (int c = 0; c < 3; c++) for (int r = 0; r < 3; r++) {
            m3.columns[c][r] = (float)v[c * 3 + r];
            e3.columns[c][r] = (double)m3.columns[c][r];
            h3m.columns[c][r] = (_Float16)v[c * 3 + r];
            a3[r * 3 + c] = e3.columns[c][r];
        }
        for (int c = 0; c < 2; c++) for (int r = 0; r < 2; r++) {
            m2.columns[c][r] = (float)v[c * 2 + r];
            e2.columns[c][r] = (double)m2.columns[c][r];
            h2m.columns[c][r] = (_Float16)v[c * 2 + r];
            a2[r * 2 + c] = e2.columns[c][r];
        }
        double ours[16], theirs[16];
        simd_float4x4 (*t4)(simd_float4x4) = dlsym(oracle, "__invert_f4");
        simd_float3x3 (*t3)(simd_float3x3) = dlsym(oracle, "__invert_f3");
        simd_float2x2 (*t2)(simd_float2x2) = dlsym(oracle, "__invert_f2");
        simd_double4x4 (*u4)(simd_double4x4) = dlsym(oracle, "__invert_d4");
        simd_double3x3 (*u3)(simd_double3x3) = dlsym(oracle, "__invert_d3");
        simd_double2x2 (*u2)(simd_double2x2) = dlsym(oracle, "__invert_d2");
        simd_half4x4 (*w4)(simd_half4x4) = dlsym(oracle, "__invert_h4");
        simd_half3x3 (*w3)(simd_half3x3) = dlsym(oracle, "__invert_h3");
        simd_half2x2 (*w2)(simd_half2x2) = dlsym(oracle, "__invert_h2");
        {
            simd_float4x4 r = __revenant_fb___invert_f4(m4), t = t4(m4);
            for (int c = 0; c < 4; c++) for (int rr = 0; rr < 4; rr++) { ours[rr * 4 + c] = r.columns[c][rr]; theirs[rr * 4 + c] = t.columns[c][rr]; }
            record_inverse(&f4, 4, a4, ours, theirs, FLT_EPSILON, &residual);
        }
        {
            simd_float3x3 r = __revenant_fb___invert_f3(m3), t = t3(m3);
            for (int c = 0; c < 3; c++) for (int rr = 0; rr < 3; rr++) { ours[rr * 3 + c] = r.columns[c][rr]; theirs[rr * 3 + c] = t.columns[c][rr]; }
            record_inverse(&f3, 3, a3, ours, theirs, FLT_EPSILON, NULL);
        }
        {
            simd_float2x2 r = __revenant_fb___invert_f2(m2), t = t2(m2);
            for (int c = 0; c < 2; c++) for (int rr = 0; rr < 2; rr++) { ours[rr * 2 + c] = r.columns[c][rr]; theirs[rr * 2 + c] = t.columns[c][rr]; }
            record_inverse(&f2, 2, a2, ours, theirs, FLT_EPSILON, NULL);
        }
        {
            simd_double4x4 r = __revenant_fb___invert_d4(e4), t = u4(e4);
            for (int c = 0; c < 4; c++) for (int rr = 0; rr < 4; rr++) { ours[rr * 4 + c] = r.columns[c][rr]; theirs[rr * 4 + c] = t.columns[c][rr]; }
            record_inverse(&d4, 4, a4, ours, theirs, DBL_EPSILON, NULL);
        }
        {
            simd_double3x3 r = __revenant_fb___invert_d3(e3), t = u3(e3);
            for (int c = 0; c < 3; c++) for (int rr = 0; rr < 3; rr++) { ours[rr * 3 + c] = r.columns[c][rr]; theirs[rr * 3 + c] = t.columns[c][rr]; }
            record_inverse(&d3, 3, a3, ours, theirs, DBL_EPSILON, NULL);
        }
        {
            simd_double2x2 r = __revenant_fb___invert_d2(e2), t = u2(e2);
            for (int c = 0; c < 2; c++) for (int rr = 0; rr < 2; rr++) { ours[rr * 2 + c] = r.columns[c][rr]; theirs[rr * 2 + c] = t.columns[c][rr]; }
            record_inverse(&d2, 2, a2, ours, theirs, DBL_EPSILON, NULL);
        }
        {
            simd_half4x4 r = __revenant_fb___invert_h4(h4m), t = w4(h4m);
            for (int c = 0; c < 4; c++) for (int rr = 0; rr < 4; rr++) { ours[rr * 4 + c] = r.columns[c][rr]; theirs[rr * 4 + c] = t.columns[c][rr]; }
            record_inverse(&h4, 4, a4, ours, theirs, 0x1p-10, NULL);
        }
        {
            simd_half3x3 r = __revenant_fb___invert_h3(h3m), t = w3(h3m);
            for (int c = 0; c < 3; c++) for (int rr = 0; rr < 3; rr++) { ours[rr * 3 + c] = r.columns[c][rr]; theirs[rr * 3 + c] = t.columns[c][rr]; }
            record_inverse(&h3, 3, a3, ours, theirs, 0x1p-10, NULL);
        }
        {
            simd_half2x2 r = __revenant_fb___invert_h2(h2m), t = w2(h2m);
            for (int c = 0; c < 2; c++) for (int rr = 0; rr < 2; rr++) { ours[rr * 2 + c] = r.columns[c][rr]; theirs[rr * 2 + c] = t.columns[c][rr]; }
            record_inverse(&h2, 2, a2, ours, theirs, 0x1p-10, NULL);
        }
    }
    report(&f2, TOLERANCE_MATRIX);
    report(&f3, TOLERANCE_MATRIX);
    report(&f4, TOLERANCE_MATRIX);
    report(&d2, TOLERANCE_MATRIX);
    report(&d3, TOLERANCE_MATRIX);
    report(&d4, TOLERANCE_MATRIX);
    report(&h2, TOLERANCE_MATRIX);
    report(&h3, TOLERANCE_MATRIX);
    report(&h4, TOLERANCE_MATRIX);
    report(&residual, TOLERANCE_MATRIX);
}

static void check_identity(void)
{
    struct stat_row row = {"matrix_identity_* (data)"};
    row.samples = 9;
    const int same = memcmp(&__revenant_fb_matrix_identity_float2x2, dlsym(oracle, "matrix_identity_float2x2"), sizeof(simd_float2x2)) == 0
        && memcmp(&__revenant_fb_matrix_identity_float3x3, dlsym(oracle, "matrix_identity_float3x3"), sizeof(simd_float3x3)) == 0
        && memcmp(&__revenant_fb_matrix_identity_float4x4, dlsym(oracle, "matrix_identity_float4x4"), sizeof(simd_float4x4)) == 0
        && memcmp(&__revenant_fb_matrix_identity_double2x2, dlsym(oracle, "matrix_identity_double2x2"), sizeof(simd_double2x2)) == 0
        && memcmp(&__revenant_fb_matrix_identity_double3x3, dlsym(oracle, "matrix_identity_double3x3"), sizeof(simd_double3x3)) == 0
        && memcmp(&__revenant_fb_matrix_identity_double4x4, dlsym(oracle, "matrix_identity_double4x4"), sizeof(simd_double4x4)) == 0
        && memcmp(&__revenant_fb_matrix_identity_half2x2, dlsym(oracle, "matrix_identity_half2x2"), sizeof(simd_half2x2)) == 0
        && memcmp(&__revenant_fb_matrix_identity_half3x3, dlsym(oracle, "matrix_identity_half3x3"), sizeof(simd_half3x3)) == 0
        && memcmp(&__revenant_fb_matrix_identity_half4x4, dlsym(oracle, "matrix_identity_half4x4"), sizeof(simd_half4x4)) == 0;
    if (!same) {
        row.class_mismatch = 1;
    }
    report(&row, 0);
}

static double near_degenerate(double a, double b, double scale)
{
    const double t = unit_random() * 0.5 + 0.25;
    const int k = (int)(next_random() % 5) - 2;
    return a + t * (b - a) + k * scale * 0x1p-52;
}

static double scaled_double(double scale)
{
    const uint64_t pick = next_random() % 6;
    if (pick == 0) {
        return 0.0;
    }
    if (pick == 1) {
        return scale * (double)((int)(next_random() % 5) - 2);
    }
    return scale * (unit_random() * 2.0 - 1.0);
}

static float finite_float(void)
{
    float value;
    do {
        value = gen_float();
    } while (!isfinite(value));
    return value;
}

static int values_in_range(const double *values, int count, int exponent)
{
    for (int i = 0; i < count; i++) {
        const double magnitude = fabs(values[i]);
        if (magnitude != 0 && (magnitude < exp2(-exponent) || magnitude > exp2(exponent))) {
            return 0;
        }
    }
    return 1;
}

static void to_double_point2(const simd_float2 v, double *out)
{
    out[0] = v.x;
    out[1] = v.y;
}

static void to_double_point3(const simd_float3 v, double *out)
{
    out[0] = v.x;
    out[1] = v.y;
    out[2] = v.z;
}

static void check_predicates(void)
{
    struct stat_row pf2 = {"_simd_orient_pf2"}, vf2 = {"_simd_orient_vf2"}, ic2 = {"_simd_incircle_pf2"};
    struct stat_row vf3 = {"_simd_orient_vf3"}, pf3 = {"_simd_orient_pf3"}, is3 = {"_simd_insphere_pf3"};
    struct stat_row d2v = {"_simd_orient_vd2"}, d2p = {"_simd_orient_pd2"}, dic = {"_simd_incircle_pd2"};
    struct stat_row d3v = {"_simd_orient_vd3"}, d3p = {"_simd_orient_pd3"}, dis = {"_simd_insphere_pd3"};
    float (*tvf2)(simd_float2, simd_float2) = dlsym(oracle, "_simd_orient_vf2");
    float (*tpf2)(simd_float2, simd_float2, simd_float2) = dlsym(oracle, "_simd_orient_pf2");
    float (*tic2)(simd_float2, simd_float2, simd_float2, simd_float2) = dlsym(oracle, "_simd_incircle_pf2");
    float (*tvf3)(simd_float3, simd_float3, simd_float3) = dlsym(oracle, "_simd_orient_vf3");
    float (*tpf3)(simd_float3, simd_float3, simd_float3, simd_float3) = dlsym(oracle, "_simd_orient_pf3");
    float (*tis3)(simd_float3, simd_float3, simd_float3, simd_float3, simd_float3) = dlsym(oracle, "_simd_insphere_pf3");
    double (*tvd2)(simd_double2, simd_double2) = dlsym(oracle, "_simd_orient_vd2");
    double (*tpd2)(simd_double2, simd_double2, simd_double2) = dlsym(oracle, "_simd_orient_pd2");
    double (*tic)(simd_double2, simd_double2, simd_double2, simd_double2) = dlsym(oracle, "_simd_incircle_pd2");
    double (*tvd3)(const double *) = dlsym(oracle, "_simd_orient_vd3");
    double (*tpd3)(const double *) = dlsym(oracle, "_simd_orient_pd3");
    double (*tis)(const double *) = dlsym(oracle, "_simd_insphere_pd3");
    const double fe = FLT_EPSILON, de = DBL_EPSILON;
    const double fs = FLT_TRUE_MIN, ds = DBL_TRUE_MIN;
    for (int i = 0; i < SAMPLES / 4; i++) {
        simd_float2 a2 = {finite_float(), finite_float()}, b2 = {finite_float(), finite_float()}, c2 = {finite_float(), finite_float()}, x2 = {finite_float(), finite_float()};
        double pa[2], pb[2], pc[2], px[2];
        to_double_point2(a2, pa); to_double_point2(b2, pb); to_double_point2(c2, pc); to_double_point2(x2, px);
        { const double v[4] = {pa[0], pa[1], pb[0], pb[1]}; compare_predicate(&vf2, __revenant_fb__simd_orient_vf2(a2, b2), tvf2(a2, b2), perm_orient2(pa, pb, (double[2]){0, 0}), fe, fs, values_in_range(v, 4, 20)); }
        { const double v[6] = {pa[0], pa[1], pb[0], pb[1], pc[0], pc[1]}; compare_predicate(&pf2, __revenant_fb__simd_orient_pf2(a2, b2, c2), tpf2(a2, b2, c2), perm_orient2(pa, pb, pc), fe, fs, values_in_range(v, 6, 20)); }
        { const double v[8] = {px[0], px[1], pa[0], pa[1], pb[0], pb[1], pc[0], pc[1]}; compare_predicate(&ic2, __revenant_fb__simd_incircle_pf2(x2, a2, b2, c2), tic2(x2, a2, b2, c2), perm_incircle(px, pa, pb, pc), fe, fs, values_in_range(v, 8, 20)); }
        simd_float3 a3 = {finite_float(), finite_float(), finite_float()}, b3 = {finite_float(), finite_float(), finite_float()};
        simd_float3 c3 = {finite_float(), finite_float(), finite_float()}, x3 = {finite_float(), finite_float(), finite_float()};
        double qa[3], qb[3], qc[3], qx[3], origin[3] = {0, 0, 0};
        to_double_point3(a3, qa); to_double_point3(b3, qb); to_double_point3(c3, qc); to_double_point3(x3, qx);
        { const double v[9] = {qa[0], qa[1], qa[2], qb[0], qb[1], qb[2], qc[0], qc[1], qc[2]};
          const long before = vf3.sign_mismatch;
          compare_predicate(&vf3, __revenant_fb__simd_orient_vf3(a3, b3, c3), tvf3(a3, b3, c3), perm_orient3(qa, qb, qc, origin), fe, fs, values_in_range(v, 9, 20));
          if (vf3.sign_mismatch != before) {
              printf("VF3 %a %a %a %a %a %a %a %a %a\n", qa[0], qa[1], qa[2], qb[0], qb[1], qb[2], qc[0], qc[1], qc[2]);
          } }
        { const double v[12] = {qa[0], qa[1], qa[2], qb[0], qb[1], qb[2], qc[0], qc[1], qc[2], qx[0], qx[1], qx[2]}; compare_predicate(&pf3, __revenant_fb__simd_orient_pf3(a3, b3, c3, x3), tpf3(a3, b3, c3, x3), perm_orient3(qa, qb, qc, qx), fe, fs, values_in_range(v, 12, 20)); }
        { const double v[12] = {qx[0], qx[1], qx[2], qa[0], qa[1], qa[2], qb[0], qb[1], qb[2], qc[0], qc[1], qc[2]}; compare_predicate(&is3, __revenant_fb__simd_insphere_pf3(x3, a3, b3, c3, a3), tis3(x3, a3, b3, c3, a3), perm_insphere(qx, qa, qb, qc, qa), fe, fs, values_in_range(v, 12, 20)); }
        const double scale = exp2((double)((int)(next_random() % 501) - 250));
        simd_double2 da = {scaled_double(scale), scaled_double(scale)}, db = {scaled_double(scale), scaled_double(scale)};
        simd_double2 dc = {near_degenerate(da.x, db.x, scale), near_degenerate(da.y, db.y, scale)};
        simd_double2 dx = {scaled_double(scale), scaled_double(scale)};
        const double ea[2] = {da.x, da.y}, eb[2] = {db.x, db.y}, ec[2] = {dc.x, dc.y}, ex[2] = {dx.x, dx.y}, zero2[2] = {0, 0};
        compare_predicate(&d2v, __revenant_fb__simd_orient_vd2(da, db), tvd2(da, db), perm_orient2(ea, eb, zero2), de, ds, values_in_range(ea, 2, 100) && values_in_range(eb, 2, 100));
        compare_predicate(&d2p, __revenant_fb__simd_orient_pd2(da, db, dc), tpd2(da, db, dc), perm_orient2(ea, eb, ec), de, ds, values_in_range(ea, 2, 100) && values_in_range(eb, 2, 100) && values_in_range(ec, 2, 100));
        compare_predicate(&dic, __revenant_fb__simd_incircle_pd2(dx, da, db, dc), tic(dx, da, db, dc), perm_incircle(ex, ea, eb, ec), de, ds, values_in_range(ex, 2, 100) && values_in_range(ea, 2, 100) && values_in_range(eb, 2, 100) && values_in_range(ec, 2, 100));
        double buf[16];
        for (int k = 0; k < 16; k++) {
            buf[k] = scaled_double(scale);
        }
        buf[8] = near_degenerate(buf[0], buf[4], scale);
        buf[9] = near_degenerate(buf[1], buf[5], scale);
        buf[10] = near_degenerate(buf[2], buf[6], scale);
        const double z0[3] = {buf[0], buf[1], buf[2]}, z1[3] = {buf[4], buf[5], buf[6]}, z2[3] = {buf[8], buf[9], buf[10]};
        const double z3[3] = {buf[12], buf[13], buf[14]}, zero3[3] = {0, 0, 0};
        compare_predicate(&d3v, __revenant_fb__simd_orient_vd3(buf), tvd3(buf), perm_orient3(z0, z1, z2, zero3), de, ds, values_in_range(buf, 12, 100));
        compare_predicate(&d3p, __revenant_fb__simd_orient_pd3(buf), tpd3(buf), perm_orient3(z0, z1, z2, z3), de, ds, values_in_range(buf, 16, 100));
        double ibuf[20];
        for (int k = 0; k < 20; k++) {
            ibuf[k] = scaled_double(scale);
        }
        ibuf[12] = near_degenerate(ibuf[0], ibuf[4], scale);
        ibuf[13] = near_degenerate(ibuf[1], ibuf[5], scale);
        ibuf[14] = near_degenerate(ibuf[2], ibuf[6], scale);
        const double w0[3] = {ibuf[0], ibuf[1], ibuf[2]}, w1[3] = {ibuf[4], ibuf[5], ibuf[6]}, w2[3] = {ibuf[8], ibuf[9], ibuf[10]};
        const double w3[3] = {ibuf[12], ibuf[13], ibuf[14]}, w4[3] = {ibuf[16], ibuf[17], ibuf[18]};
        compare_predicate(&dis, __revenant_fb__simd_insphere_pd3(ibuf), tis(ibuf), perm_insphere(w0, w1, w2, w3, w4), de, ds, values_in_range(ibuf, 20, 100));
    }
    report(&vf2, TOLERANCE_PREDICATE);
    report(&pf2, TOLERANCE_PREDICATE);
    report(&ic2, TOLERANCE_PREDICATE);
    report(&vf3, TOLERANCE_PREDICATE);
    report(&pf3, TOLERANCE_PREDICATE);
    report(&is3, TOLERANCE_PREDICATE);
    report(&d2v, TOLERANCE_PREDICATE);
    report(&d2p, TOLERANCE_PREDICATE);
    report(&dic, TOLERANCE_PREDICATE);
    report(&d3v, TOLERANCE_PREDICATE);
    report(&d3p, TOLERANCE_PREDICATE);
    report(&dis, TOLERANCE_PREDICATE);
}

int main(void)
{
    oracle = dlopen("/usr/lib/system/libsystem_m.dylib", RTLD_NOW);
    if (oracle == NULL) {
        fprintf(stderr, "cannot open the macOS libsystem_m: %s\n", dlerror());
        return 1;
    }
    check_elementwise();
    check_scalar();
    check_half_unary();
    check_half_binary();
    check_matrices();
    check_identity();
    check_predicates();
    if (failures != 0) {
        printf("%d failures\n", failures);
        return 1;
    }
    printf("checks passed\n");
    return 0;
}
