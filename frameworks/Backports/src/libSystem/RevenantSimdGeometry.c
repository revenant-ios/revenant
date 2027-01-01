#pragma clang fp contract(off)

#include "../revenant_impl.h"
#include <float.h>
#include <math.h>
#include <simd/simd.h>
#include <stdlib.h>
#include <string.h>

#define REVENANT_EPS 0x1p-53
#define REVENANT_SPLITTER 134217729.0
#define REVENANT_FILTER_2 (16 * REVENANT_EPS)
#define REVENANT_FILTER_3 (32 * REVENANT_EPS)
#define REVENANT_FILTER_INCIRCLE (64 * REVENANT_EPS)
#define REVENANT_FILTER_INSPHERE (256 * REVENANT_EPS)

typedef struct revenant_chunk {
    struct revenant_chunk *next;
    size_t used;
    size_t capacity;
    double data[];
} revenant_chunk;

typedef struct {
    revenant_chunk *head;
} revenant_arena;

typedef struct {
    double *v;
    int n;
} revenant_expansion;

static double *revenant_take(revenant_arena *arena, size_t count)
{
    if (arena->head == NULL || arena->head->capacity - arena->head->used < count) {
        size_t capacity = count > 65536 ? count : 65536;
        revenant_chunk *chunk = malloc(sizeof *chunk + capacity * sizeof(double));
        if (chunk == NULL) {
            abort();
        }
        chunk->next = arena->head;
        chunk->used = 0;
        chunk->capacity = capacity;
        arena->head = chunk;
    }
    double *out = arena->head->data + arena->head->used;
    arena->head->used += count;
    return out;
}

static void revenant_release(revenant_arena *arena)
{
    while (arena->head != NULL) {
        revenant_chunk *next = arena->head->next;
        free(arena->head);
        arena->head = next;
    }
}

static inline void revenant_two_sum(double a, double b, double *sum, double *error)
{
    const double s = a + b;
    const double bv = s - a;
    const double av = s - bv;
    *error = (a - av) + (b - bv);
    *sum = s;
}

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

static revenant_expansion revenant_expansion_difference(revenant_arena *arena, double x, double y)
{
    double sum, error;
    revenant_two_sum(x, -y, &sum, &error);
    revenant_expansion out = {revenant_take(arena, 2), 0};
    if (error != 0) {
        out.v[out.n++] = error;
    }
    if (sum != 0) {
        out.v[out.n++] = sum;
    }
    return out;
}

static revenant_expansion revenant_expansion_grow(revenant_arena *arena, revenant_expansion e, double b)
{
    revenant_expansion out = {revenant_take(arena, e.n + 1), 0};
    double q = b;
    for (int i = 0; i < e.n; i++) {
        double sum, error;
        revenant_two_sum(q, e.v[i], &sum, &error);
        q = sum;
        if (error != 0) {
            out.v[out.n++] = error;
        }
    }
    if (q != 0) {
        out.v[out.n++] = q;
    }
    return out;
}

static revenant_expansion revenant_expansion_scale(revenant_arena *arena, revenant_expansion e, double b)
{
    revenant_expansion out = {revenant_take(arena, 2 * e.n + 1), 0};
    if (e.n == 0) {
        return out;
    }
    double q, low;
    revenant_two_product(e.v[0], b, &q, &low);
    if (low != 0) {
        out.v[out.n++] = low;
    }
    for (int i = 1; i < e.n; i++) {
        double p1, p0, sum, error;
        revenant_two_product(e.v[i], b, &p1, &p0);
        revenant_two_sum(q, p0, &sum, &error);
        if (error != 0) {
            out.v[out.n++] = error;
        }
        revenant_two_sum(p1, sum, &q, &error);
        if (error != 0) {
            out.v[out.n++] = error;
        }
    }
    if (q != 0) {
        out.v[out.n++] = q;
    }
    return out;
}

static revenant_expansion revenant_expansion_add(revenant_arena *arena, revenant_expansion e, revenant_expansion f)
{
    revenant_expansion out = e;
    for (int j = 0; j < f.n; j++) {
        out = revenant_expansion_grow(arena, out, f.v[j]);
    }
    return out;
}

static revenant_expansion revenant_expansion_negate(revenant_arena *arena, revenant_expansion e)
{
    revenant_expansion out = {revenant_take(arena, e.n), e.n};
    for (int i = 0; i < e.n; i++) {
        out.v[i] = -e.v[i];
    }
    return out;
}

static revenant_expansion revenant_expansion_subtract(revenant_arena *arena, revenant_expansion e, revenant_expansion f)
{
    return revenant_expansion_add(arena, e, revenant_expansion_negate(arena, f));
}

static revenant_expansion revenant_expansion_multiply(revenant_arena *arena, revenant_expansion e, revenant_expansion f)
{
    revenant_expansion out = {revenant_take(arena, 0), 0};
    for (int j = 0; j < f.n; j++) {
        out = revenant_expansion_add(arena, out, revenant_expansion_scale(arena, e, f.v[j]));
    }
    return out;
}

static double revenant_expansion_estimate(revenant_expansion e)
{
    double sum = 0;
    for (int i = 0; i < e.n; i++) {
        sum += e.v[i];
    }
    return sum;
}

static revenant_expansion revenant_determinant3_exact(revenant_arena *arena, revenant_expansion m[3][3])
{
    revenant_expansion first = revenant_expansion_subtract(arena,
        revenant_expansion_multiply(arena, m[1][1], m[2][2]), revenant_expansion_multiply(arena, m[1][2], m[2][1]));
    revenant_expansion second = revenant_expansion_subtract(arena,
        revenant_expansion_multiply(arena, m[1][0], m[2][2]), revenant_expansion_multiply(arena, m[1][2], m[2][0]));
    revenant_expansion third = revenant_expansion_subtract(arena,
        revenant_expansion_multiply(arena, m[1][0], m[2][1]), revenant_expansion_multiply(arena, m[1][1], m[2][0]));
    revenant_expansion sum = revenant_expansion_multiply(arena, m[0][0], first);
    sum = revenant_expansion_subtract(arena, sum, revenant_expansion_multiply(arena, m[0][1], second));
    return revenant_expansion_add(arena, sum, revenant_expansion_multiply(arena, m[0][2], third));
}

static double revenant_determinant3_naive(const double m[3][3])
{
    return m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
         - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
         + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
}

static double revenant_permanent3(const double m[3][3])
{
    return fabs(m[0][0] * m[1][1] * m[2][2]) + fabs(m[0][0] * m[1][2] * m[2][1])
         + fabs(m[0][1] * m[1][0] * m[2][2]) + fabs(m[0][1] * m[1][2] * m[2][0])
         + fabs(m[0][2] * m[1][0] * m[2][1]) + fabs(m[0][2] * m[1][1] * m[2][0]);
}

static int revenant_scale(const double *in, int count, double *out, int *exponent)
{
    double high = 0;
    double low = INFINITY;
    *exponent = 0;
    for (int i = 0; i < count; i++) {
        if (!isfinite(in[i])) {
            memcpy(out, in, count * sizeof *out);
            return 0;
        }
        const double magnitude = fabs(in[i]);
        if (magnitude > high) {
            high = magnitude;
        }
        if (magnitude != 0 && magnitude < low) {
            low = magnitude;
        }
    }
    if (high > 0x1p100 || (low < 0x1p-100 && low != INFINITY)) {
        *exponent = ilogb(high);
    }
    for (int i = 0; i < count; i++) {
        out[i] = ldexp(in[i], -*exponent);
    }
    return 1;
}

static double revenant_orient2d_scaled(const double *s, int exact)
{
    const double rx = s[0] - s[4], ry = s[1] - s[5], sx = s[2] - s[4], sy = s[3] - s[5];
    const double det = rx * sy - ry * sx;
    const double perm = fabs(rx * sy) + fabs(ry * sx);
    if (!exact || fabs(det) > REVENANT_FILTER_2 * perm) {
        return det;
    }
    revenant_arena arena = {NULL};
    revenant_expansion value = revenant_expansion_subtract(&arena,
        revenant_expansion_multiply(&arena, revenant_expansion_difference(&arena, s[0], s[4]), revenant_expansion_difference(&arena, s[3], s[5])),
        revenant_expansion_multiply(&arena, revenant_expansion_difference(&arena, s[1], s[5]), revenant_expansion_difference(&arena, s[2], s[4])));
    const double result = revenant_expansion_estimate(value);
    revenant_release(&arena);
    return result;
}

static double revenant_orient3d_scaled(const double *s, int exact)
{
    double m[3][3];
    for (int k = 0; k < 3; k++) {
        m[0][k] = s[k] - s[9 + k];
        m[1][k] = s[3 + k] - s[9 + k];
        m[2][k] = s[6 + k] - s[9 + k];
    }
    const double det = revenant_determinant3_naive(m);
    const double perm = revenant_permanent3(m);
    if (!exact || fabs(det) > REVENANT_FILTER_3 * perm) {
        return det;
    }
    revenant_arena arena = {NULL};
    revenant_expansion e[3][3];
    for (int row = 0; row < 3; row++) {
        for (int k = 0; k < 3; k++) {
            e[row][k] = revenant_expansion_difference(&arena, s[3 * row + k], s[9 + k]);
        }
    }
    const double result = revenant_expansion_estimate(revenant_determinant3_exact(&arena, e));
    revenant_release(&arena);
    return result;
}

static double revenant_incircle_scaled(const double *s, int exact)
{
    double m[3][3];
    for (int row = 0; row < 3; row++) {
        const double dx = s[2 + 2 * row] - s[0];
        const double dy = s[3 + 2 * row] - s[1];
        m[row][0] = dx;
        m[row][1] = dy;
        m[row][2] = dx * dx + dy * dy;
    }
    const double det = revenant_determinant3_naive(m);
    const double perm = revenant_permanent3(m);
    if (!exact || fabs(det) > REVENANT_FILTER_INCIRCLE * perm) {
        return det;
    }
    revenant_arena arena = {NULL};
    revenant_expansion e[3][3];
    for (int row = 0; row < 3; row++) {
        const revenant_expansion dx = revenant_expansion_difference(&arena, s[2 + 2 * row], s[0]);
        const revenant_expansion dy = revenant_expansion_difference(&arena, s[3 + 2 * row], s[1]);
        e[row][0] = dx;
        e[row][1] = dy;
        e[row][2] = revenant_expansion_add(&arena, revenant_expansion_multiply(&arena, dx, dx), revenant_expansion_multiply(&arena, dy, dy));
    }
    const double result = revenant_expansion_estimate(revenant_determinant3_exact(&arena, e));
    revenant_release(&arena);
    return result;
}

static double revenant_insphere_scaled(const double *s, int exact)
{
    const double sign[4] = {-1, 1, -1, 1};
    double det = 0;
    double perm = 0;
    for (int omit = 0; omit < 4; omit++) {
        double m[3][3];
        int r = 0;
        for (int row = 0; row < 4; row++) {
            if (row != omit) {
                for (int k = 0; k < 3; k++) {
                    m[r][k] = s[3 * (row + 1) + k] - s[k];
                }
                r++;
            }
        }
        double lift = 0;
        for (int k = 0; k < 3; k++) {
            const double d = s[3 * (omit + 1) + k] - s[k];
            lift += d * d;
        }
        det += sign[omit] * lift * revenant_determinant3_naive(m);
        perm += fabs(lift) * revenant_permanent3(m);
    }
    if (!exact || fabs(det) > REVENANT_FILTER_INSPHERE * perm) {
        return det;
    }
    revenant_arena arena = {NULL};
    revenant_expansion total = {revenant_take(&arena, 0), 0};
    for (int omit = 0; omit < 4; omit++) {
        revenant_expansion e[3][3];
        int r = 0;
        for (int row = 0; row < 4; row++) {
            if (row != omit) {
                for (int k = 0; k < 3; k++) {
                    e[r][k] = revenant_expansion_difference(&arena, s[3 * (row + 1) + k], s[k]);
                }
                r++;
            }
        }
        revenant_expansion lift = {revenant_take(&arena, 0), 0};
        for (int k = 0; k < 3; k++) {
            const revenant_expansion d = revenant_expansion_difference(&arena, s[3 * (omit + 1) + k], s[k]);
            lift = revenant_expansion_add(&arena, lift, revenant_expansion_multiply(&arena, d, d));
        }
        const revenant_expansion term = revenant_expansion_multiply(&arena, lift, revenant_determinant3_exact(&arena, e));
        total = sign[omit] > 0 ? revenant_expansion_add(&arena, total, term) : revenant_expansion_subtract(&arena, total, term);
    }
    const double result = revenant_expansion_estimate(total);
    revenant_release(&arena);
    return result;
}

static double revenant_rescale(double value, int exponent)
{
    const double scaled = ldexp(value, exponent);
    if (scaled == 0 && value != 0) {
        return copysign(DBL_TRUE_MIN, value);
    }
    return scaled;
}

static int revenant_all_finite(const double *in, int count)
{
    for (int i = 0; i < count; i++) {
        if (!isfinite(in[i])) {
            return 0;
        }
    }
    return 1;
}

static double revenant_orient2d(const double *in)
{
    double s[6];
    int exponent;
    const int finite = revenant_scale(in, 6, s, &exponent);
    const double value = revenant_orient2d_scaled(s, finite);
    return finite ? revenant_rescale(value, 2 * exponent) : value;
}

static double revenant_orient3d(const double *in)
{
    double s[12];
    int exponent;
    const int finite = revenant_scale(in, 12, s, &exponent);
    const double value = revenant_orient3d_scaled(s, finite);
    return finite ? revenant_rescale(value, 3 * exponent) : value;
}

static double revenant_incircle(const double *in)
{
    double s[8];
    int exponent;
    const int finite = revenant_scale(in, 8, s, &exponent);
    const double value = revenant_incircle_scaled(s, finite);
    return finite ? revenant_rescale(value, 4 * exponent) : value;
}

static double revenant_insphere(const double *in)
{
    double s[15];
    int exponent;
    const int finite = revenant_scale(in, 15, s, &exponent);
    const double value = revenant_insphere_scaled(s, finite);
    return finite ? revenant_rescale(value, 5 * exponent) : value;
}

static double revenant_orient2d_plain(const double *in)
{
    return revenant_orient2d_scaled(in, revenant_all_finite(in, 6));
}

static double revenant_orient3d_plain(const double *in)
{
    return revenant_orient3d_scaled(in, revenant_all_finite(in, 12));
}

static double revenant_incircle_plain(const double *in)
{
    return revenant_incircle_scaled(in, revenant_all_finite(in, 8));
}

static double revenant_insphere_plain(const double *in)
{
    return revenant_insphere_scaled(in, revenant_all_finite(in, 15));
}

static float revenant_to_float(double value)
{
    const float rounded = (float)value;
    if (value != 0 && rounded == 0) {
        return (float)copysign(FLT_TRUE_MIN, value);
    }
    return rounded;
}

static _Float16 revenant_to_half(double value)
{
    const _Float16 rounded = (_Float16)value;
    if (value != 0 && rounded == 0) {
        return (_Float16)copysign(0x1p-24, value);
    }
    return rounded;
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_orient_vf2)(simd_float2 x, simd_float2 y)
{
    const double v[6] = {x.x, x.y, y.x, y.y, 0, 0};
    return revenant_to_float(revenant_orient2d_plain(v));
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_orient_pf2)(simd_float2 a, simd_float2 b, simd_float2 c)
{
    const double v[6] = {a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_to_float(revenant_orient2d_plain(v));
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_incircle_pf2)(simd_float2 x, simd_float2 a, simd_float2 b, simd_float2 c)
{
    const double v[8] = {x.x, x.y, a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_to_float(revenant_incircle_plain(v));
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_orient_vf3)(simd_float3 x, simd_float3 y, simd_float3 z)
{
    const double v[12] = {x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z, 0, 0, 0};
    return revenant_to_float(revenant_orient3d_plain(v));
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_orient_pf3)(simd_float3 a, simd_float3 b, simd_float3 c, simd_float3 d)
{
    const double v[12] = {a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, d.x, d.y, d.z};
    return revenant_to_float(revenant_orient3d_plain(v));
}

__attribute__((visibility("default"))) float BACKPORT_IMPL(_simd_insphere_pf3)(simd_float3 x, simd_float3 a, simd_float3 b, simd_float3 c, simd_float3 d)
{
    const double v[15] = {x.x, x.y, x.z, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, d.x, d.y, d.z};
    return revenant_to_float(revenant_insphere_plain(v));
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_orient_vd2)(simd_double2 x, simd_double2 y)
{
    const double v[6] = {x.x, x.y, y.x, y.y, 0, 0};
    return revenant_orient2d(v);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_orient_pd2)(simd_double2 a, simd_double2 b, simd_double2 c)
{
    const double v[6] = {a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_orient2d(v);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_incircle_pd2)(simd_double2 x, simd_double2 a, simd_double2 b, simd_double2 c)
{
    const double v[8] = {x.x, x.y, a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_incircle(v);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_orient_vd3)(const double *args)
{
    const double v[12] = {args[0], args[1], args[2], args[4], args[5], args[6], args[8], args[9], args[10], 0, 0, 0};
    return revenant_orient3d(v);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_orient_pd3)(const double *args)
{
    const double v[12] = {args[0], args[1], args[2], args[4], args[5], args[6], args[8], args[9], args[10], args[12], args[13], args[14]};
    return revenant_orient3d(v);
}

__attribute__((visibility("default"))) double BACKPORT_IMPL(_simd_insphere_pd3)(const double *args)
{
    const double v[15] = {args[0], args[1], args[2], args[4], args[5], args[6], args[8], args[9], args[10],
                          args[12], args[13], args[14], args[16], args[17], args[18]};
    return revenant_insphere(v);
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_orient_vh2)(simd_half2 x, simd_half2 y)
{
    const double v[6] = {x.x, x.y, y.x, y.y, 0, 0};
    return revenant_to_half(revenant_orient2d_plain(v));
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_orient_ph2)(simd_half2 a, simd_half2 b, simd_half2 c)
{
    const double v[6] = {a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_to_half(revenant_orient2d_plain(v));
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_incircle_ph2)(simd_half2 x, simd_half2 a, simd_half2 b, simd_half2 c)
{
    const double v[8] = {x.x, x.y, a.x, a.y, b.x, b.y, c.x, c.y};
    return revenant_to_half(revenant_incircle_plain(v));
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_orient_vh3)(simd_half3 x, simd_half3 y, simd_half3 z)
{
    const double v[12] = {x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z, 0, 0, 0};
    return revenant_to_half(revenant_orient3d_plain(v));
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_orient_ph3)(simd_half3 a, simd_half3 b, simd_half3 c, simd_half3 d)
{
    const double v[12] = {a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, d.x, d.y, d.z};
    return revenant_to_half(revenant_orient3d_plain(v));
}

__attribute__((visibility("default"))) _Float16 BACKPORT_IMPL(_simd_insphere_ph3)(simd_half3 x, simd_half3 a, simd_half3 b, simd_half3 c, simd_half3 d)
{
    const double v[15] = {x.x, x.y, x.z, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, d.x, d.y, d.z};
    return revenant_to_half(revenant_insphere_plain(v));
}
