#include "../revenant_impl.h"
#include <math.h>
#include <simd/simd.h>
#include <string.h>

static int revenant_invert_rows(int n, const double *in, double *out)
{
    double a[4][8];
    for (int row = 0; row < n; row++) {
        for (int column = 0; column < n; column++) {
            a[row][column] = in[row * n + column];
            a[row][n + column] = row == column ? 1.0 : 0.0;
        }
    }
    for (int column = 0; column < n; column++) {
        int pivot = column;
        for (int row = column + 1; row < n; row++) {
            if (fabs(a[row][column]) > fabs(a[pivot][column])) {
                pivot = row;
            }
        }
        if (a[pivot][column] == 0.0) {
            return 0;
        }
        if (pivot != column) {
            for (int j = 0; j < 2 * n; j++) {
                const double swap = a[column][j];
                a[column][j] = a[pivot][j];
                a[pivot][j] = swap;
            }
        }
        const double diagonal = a[column][column];
        for (int j = 0; j < 2 * n; j++) {
            a[column][j] = a[column][j] / diagonal;
        }
        for (int row = 0; row < n; row++) {
            if (row != column) {
                const double factor = a[row][column];
                for (int j = 0; j < 2 * n; j++) {
                    a[row][j] = a[row][j] - factor * a[column][j];
                }
            }
        }
    }
    for (int row = 0; row < n; row++) {
        for (int column = 0; column < n; column++) {
            out[row * n + column] = a[row][n + column];
        }
    }
    return 1;
}

static void revenant_invert(int n, const double *in, double *out)
{
    if (!revenant_invert_rows(n, in, out)) {
        for (int index = 0; index < n * n; index++) {
            out[index] = NAN;
        }
    }
}

__attribute__((visibility("default"))) simd_float2x2 BACKPORT_IMPL(__invert_f2)(simd_float2x2 x)
{
    double in[4], out[4];
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            in[row * 2 + column] = x.columns[column][row];
        }
    }
    revenant_invert(2, in, out);
    simd_float2x2 result;
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            result.columns[column][row] = (float)out[row * 2 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_float3x3 BACKPORT_IMPL(__invert_f3)(simd_float3x3 x)
{
    double in[9], out[9];
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            in[row * 3 + column] = x.columns[column][row];
        }
    }
    revenant_invert(3, in, out);
    simd_float3x3 result;
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            result.columns[column][row] = (float)out[row * 3 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_float4x4 BACKPORT_IMPL(__invert_f4)(simd_float4x4 x)
{
    double in[16], out[16];
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            in[row * 4 + column] = x.columns[column][row];
        }
    }
    revenant_invert(4, in, out);
    simd_float4x4 result;
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            result.columns[column][row] = (float)out[row * 4 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_double2x2 BACKPORT_IMPL(__invert_d2)(simd_double2x2 x)
{
    double in[4], out[4];
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            in[row * 2 + column] = x.columns[column][row];
        }
    }
    revenant_invert(2, in, out);
    simd_double2x2 result;
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            result.columns[column][row] = out[row * 2 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_double3x3 BACKPORT_IMPL(__invert_d3)(simd_double3x3 x)
{
    double in[9], out[9];
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            in[row * 3 + column] = x.columns[column][row];
        }
    }
    revenant_invert(3, in, out);
    simd_double3x3 result;
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            result.columns[column][row] = out[row * 3 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_double4x4 BACKPORT_IMPL(__invert_d4)(simd_double4x4 x)
{
    double in[16], out[16];
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            in[row * 4 + column] = x.columns[column][row];
        }
    }
    revenant_invert(4, in, out);
    simd_double4x4 result;
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            result.columns[column][row] = out[row * 4 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_half2x2 BACKPORT_IMPL(__invert_h2)(simd_half2x2 x)
{
    double in[4], out[4];
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            in[row * 2 + column] = (double)x.columns[column][row];
        }
    }
    revenant_invert(2, in, out);
    simd_half2x2 result;
    for (int row = 0; row < 2; row++) {
        for (int column = 0; column < 2; column++) {
            result.columns[column][row] = (_Float16)out[row * 2 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_half3x3 BACKPORT_IMPL(__invert_h3)(simd_half3x3 x)
{
    double in[9], out[9];
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            in[row * 3 + column] = (double)x.columns[column][row];
        }
    }
    revenant_invert(3, in, out);
    simd_half3x3 result;
    for (int row = 0; row < 3; row++) {
        for (int column = 0; column < 3; column++) {
            result.columns[column][row] = (_Float16)out[row * 3 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) simd_half4x4 BACKPORT_IMPL(__invert_h4)(simd_half4x4 x)
{
    double in[16], out[16];
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            in[row * 4 + column] = (double)x.columns[column][row];
        }
    }
    revenant_invert(4, in, out);
    simd_half4x4 result;
    for (int row = 0; row < 4; row++) {
        for (int column = 0; column < 4; column++) {
            result.columns[column][row] = (_Float16)out[row * 4 + column];
        }
    }
    return result;
}

__attribute__((visibility("default"))) const simd_float2x2 BACKPORT_IMPL(matrix_identity_float2x2) = {{{1, 0}, {0, 1}}};
__attribute__((visibility("default"))) const simd_float3x3 BACKPORT_IMPL(matrix_identity_float3x3) = {{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
__attribute__((visibility("default"))) const simd_float4x4 BACKPORT_IMPL(matrix_identity_float4x4) = {{{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}}};
__attribute__((visibility("default"))) const simd_double2x2 BACKPORT_IMPL(matrix_identity_double2x2) = {{{1, 0}, {0, 1}}};
__attribute__((visibility("default"))) const simd_double3x3 BACKPORT_IMPL(matrix_identity_double3x3) = {{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
__attribute__((visibility("default"))) const simd_double4x4 BACKPORT_IMPL(matrix_identity_double4x4) = {{{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}}};
__attribute__((visibility("default"))) const simd_half2x2 BACKPORT_IMPL(matrix_identity_half2x2) = {{{1, 0}, {0, 1}}};
__attribute__((visibility("default"))) const simd_half3x3 BACKPORT_IMPL(matrix_identity_half3x3) = {{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}};
__attribute__((visibility("default"))) const simd_half4x4 BACKPORT_IMPL(matrix_identity_half4x4) = {{{1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}}};
