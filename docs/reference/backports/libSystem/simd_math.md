# simd and libm vector mathematics on iOS 6

The iOS 26.2 SDK's `libsystem_m.tbd` lists 161 names that the iOS 6.1.3 shared cache does not export. They are the vector functions of `<simd/math.h>`, `<simd/matrix.h>` and `<simd/geometry.h>` (`_simd_<function>_f4` and `_d2`, the older `__sin_f4`, `__cos_d2` and the like), the matrix inverses and `matrix_identity_*` objects, the orientation and in-circle tests, the half-precision names, and the libm extensions `__exp10`, `__sinpi`, `__cospi`, `__tanpi` and the `_stret` sincos family. `SystemBackports` supplies 141 of them, in `src/libSystem/RevenantMath.c`, `RevenantSimdElementwise.c`, `RevenantSimdMatrix.c`, `RevenantSimdGeometry.c` and `RevenantSimdHalf.c`. Twenty are left out, for the reasons below.

## What is implemented

- **Scalar extensions** (`RevenantMath.c`): `__exp10` and `__exp10f` are `pow(10, x)`. `__sinpi`, `__cospi` and `__tanpi` and their `f` forms reduce the argument exactly modulo 2 and evaluate `sin` and `cos` of `pi * r` with a two-part `pi`, so the half-turn points are exact (`sinpi(0.5)` is 1 and `cospi(0.5)` is +0). `__sincos_stret`, `__sincosf_stret`, `__sincospi_stret` and `__sincospif_stret` return the pairs in the layout the SDK declares. The SDK's own pair type exists only for iOS 7 and later targets, so the file declares a struct with the same two fields.
- **Elementwise vectors** (`RevenantSimdElementwise.c`): each lane of `_simd_<f>_f4` and `_simd_<f>_d2` is the release's own scalar function (`sinf`, `lgammaf`, `fmaf`, ...), or the scalar `__exp10`, `__sinpi` family above where the release lacks one. The four `__sin_*` and `__cos_*` names are the same. There is no NEON path: the lane loop is correct, not vectorised.
- **Matrices** (`RevenantSimdMatrix.c`): `__invert_{f,d,h}{2,3,4}` run a Gauss-Jordan elimination with partial pivoting in double, then round to the element type. A singular matrix gives NaN (the header calls that result undefined). The nine `matrix_identity_*` objects are initialised data, copied by the generated global when the release lacks the name.
- **Orientation and in-circle tests** (`RevenantSimdGeometry.c`): `_simd_orient_{vf2,pf2,vf3,pf3,vd2,pd2,vd3,pd3,vh2,ph2,vh3,ph3}`, `_simd_incircle_{pf2,pd2,ph2}` and `_simd_insphere_{pf3,pd3,ph3}`. The sign is exact. Each call first evaluates the determinant in double with a filter, an error bound of a few multiples of `eps` times the permanent (the sum of absolute products). If the filter cannot decide, the determinant is evaluated exactly with floating-point expansions (Dekker splitting and Shewchuk-style grow and scale operations, written here, not copied). The file has `#pragma clang fp contract(off)`, so the split products are not fused, which matters on arm64 hosts; the device (Cortex-A8/A9, VFPv3) has no fused multiply-add anyway. Float and half inputs convert to double without loss and need no scaling. Double inputs are scaled by a power of two when the largest nonzero coordinate exceeds `2^100` or the smallest falls below `2^-100`.
  - Conventions, checked against the Mac's results: `orient(a, b)` is `det(a, b)`; `orient(a, b, c)` is `det(a - c, b - c)`; `orient3(a, b, c, d)` is `det(a - d, b - d, c - d)`; `incircle(x, a, b, c)` is the lifted determinant of rows `(a - x, |a - x|^2)`, positive when `x` is inside a counter-clockwise `abc`; `insphere(x, a, b, c, d)` is the determinant of rows `(p - x, |p - x|^2)`. The double entry points read their arguments with the SDK's `simd_double3` stride of four doubles (`_simd_insphere_pd3` takes the five points `x, a, b, c, d`).
- **Half precision** (`RevenantSimdHalf.c`): the libm names compute in double, which holds every half value exactly, and round once. `__nextafterf16` steps the bit pattern. The half predicates and inverses use the same code as the single and double versions.

## Left out, and why

- **`__inline_isfinite{d,f,l}`, `__inline_isinf*`, `__inline_isnan*`, `__inline_isnormal*`, `__inline_signbit*`** (15 names). In `<math.h>` they are `__header_always_inline`, which is `extern __inline` with `always_inline`; every use is inlined, and nothing references the external symbol. Checked: `nm -u` of armv7 objects compiled against the SDK with targets iOS 9 and iOS 10, with and without `-ffast-math`, shows no `__inline_` reference.
- **`__sincos`, `__sincosf`, `__sincospi`, `__sincospif`** (4 names). These are also header inlines. On an iOS 7 target they call the `_stret` functions, which are implemented. On an iOS 6 target the SDK declares `__sincospi` and `__sincospif` nowhere (a compile error), and `__sincos` and `__sincosf` inline to `sin` and `cos`. No armv7 object references them.
- **`_FE_DFL_DISABLE_DENORMS_ENV`** (1 name). `<fenv.h>` declares this object and its `FE_DFL_DISABLE_DENORMS_ENV` macro only in the `__arm64__` branch. For armv7 both are undeclared: `clang -target armv7-apple-ios6.0` and `armv7-apple-ios10.0` each fail with `use of undeclared identifier`, while arm64 compiles. No armv7 program can name it, so it is not implemented.

## Deviations from Apple

These are measured, not assumed. Each is a case where the release or the Mac gives an answer the header does not promise, or gives a value the header says is exact but is not.

- **Signed zero.** The Mac's vector functions return `+0` or `-0` for the same input inconsistently: `sin(-0)` is `-0` on both, `tan(-0)` and `sinpi(-1)` are `+0` on the Mac, and `sinpi_d2(1)` is `-0` on the Mac but `sinpi_f4(1)` is `+0`. The header does not specify a zero sign, so zero results compare equal, and the counts of differing zero signs are reported in the test output (`zero sign differs`). Our scalar functions keep the IEEE sign.
- **Overflow to NaN.** When a predicate's determinant is finite but its float intermediates overflow, the Mac returns NaN (the header says the result must keep the correct sign). We return the correctly signed infinity, or the finite value when the scaling keeps it in range. Counted as `oracle nan where ours overflows`.
- **Underflow to zero.** When the determinant is below the smallest subnormal, the Mac returns zero. We return the smallest subnormal with the correct sign. Counted as `underflow`.
- **Sign lost by the Mac at the smallest subnormal and in float intermediates.** For `_simd_insphere_pd3` at magnitude `2^-1074`, and for `_simd_orient_vf3` in float at about `2^-131`, the Mac's sign disagrees with ours. Exact rational arithmetic (Python `fractions`) on the dumped inputs gives our sign: for the float case the exact determinant is `+4.287e-40`, our `+2^-131` is right and the Mac's `-2^-133` is wrong. These are counted as `subnormal sign differs` and `tiny sign differs` and are not failures.
- **Value accuracy in cancellation.** The Mac's predicate values can differ from the exact value when terms cancel. For `_simd_orient_pd3` at magnitude `2^113` the Mac's value is 2.6% from the exact determinant (Python `fractions`), and ours is exact. The test therefore compares values only where the inputs are in the normal range (float coordinates within `2^±20`, double within `2^±100`) and measures the difference in units of `eps` times the permanent.
- **Non-finite inputs.** The Mac evaluates the formula with IEEE arithmetic (for example `orient(inf, ...)` is `-inf`). We do the same, but the NaN-versus-number pattern can differ by evaluation order. The header promises nothing for non-finite input, so the test excludes it.

## Domain

Predicates are exact for any finite float or half input, whose exact products stay inside the double range. For doubles, the design keeps every product above `2^-1022` when the nonzero coordinates, after the largest is scaled to one, stay within about `2^100` of each other. That range is argued, not tested: the test's double inputs span magnitudes of `2^±250` but keep one scale per sample. A wider spread can lose the bits of a small term, so the sign of such a near-degenerate double is not guaranteed. The header's promise of exact signs for every double is met within this range only.

## Tolerances and measurements

The host test compares each function with the Mac's own through `dlopen` of `/usr/lib/system/libsystem_m.dylib` (not `RTLD_DEFAULT`, which would find our object first). It uses a fixed-seed generator with special values, zeros, signed zeros, infinities, NaN, denormals and range edges. Measured on the final run: 200000 vectors per elementwise function (800000 lanes for `_f4`, 400000 for `_d2`), 200000 per scalar function, 20000 matrices per inverse, 50000 per predicate, and all 65536 half bit patterns for the unary half functions:

| group | tolerance | largest measured |
| --- | --- | --- |
| elementwise `_f4`, `_d2` and `__sin`/`__cos` | 4 ULP | 4.00 (`_simd_tanpi_f4`, `_simd_atanh_d2`) |
| scalar `__exp10`, `__sinpi`, `__cospi`, `__tanpi` and the `f` forms, `_stret` pairs | 4 ULP | 4.00 (`__tanpi`) |
| half libm (`__fabsf16` ... `__fmaf16`, exhaustive for unary) | 1 ULP | 0 |
| matrix inverse, normwise, well-conditioned (condition below 16) | 8 units of `eps` times the largest element | 6.51 (`__invert_h4`), 6.10 (`__invert_f4`) |
| inverse residual `‖AX - I‖` against the Mac | ours no worse than 2x the Mac's, plus 16 `eps` | passed |
| predicate values | 4 units of `eps` times the permanent | 2.78 (float), 1.28 (double) |
| predicate signs | exact, except the documented cases | 0 disagreements outside them |

The matrix tolerance is wider than the elementwise one because Apple's float inverse is less accurate than ours: its residual is about three times ours on average, so element-by-element ULP against the Mac grows with the condition number. The test therefore uses the normwise measure and gates the residual. The ULP figures of the elementwise and scalar groups are the ones the release's scalar libm produces against the Mac's vector path; on the device the release's libm is its own, so those figures are the host's, not the phone's.

## Tests

- `frameworks/Backports/tests/libsystem_simd/main.c`, built by `libsystem_simd_test.lua` as `backports/libsystem_simd` with the five source files. It prints one line per row and ends with `checks passed`.
- Without the five implementation files the test does not link: 135 `__revenant_fb_` names are undefined, so before the change there is no passing run at all.
- `frameworks/Backports/tests/runtime/cases/libsystem_simd.m`, run as `backports_runtime/libsystem_simd` on the emulated iOS 6.1.3. It calls a sample of each group through the SDK's declarations, with a negative control that the driver requires to fail. `__fabsf16` prints an unguarded-availability warning, since the SDK marks half-precision functions iOS 18.
- The gateway, `SystemGateway`, binds these names for prebuilt programs. Its objects are built with hidden default visibility, so every definition carries `__attribute__((visibility("default")))`, as `RevenantMemsetS.c` does; without it the gateway had the 141 names as `private external` and exported none of them. Its `exported.txt` now lists all 141 and none of the 20 left-out names, and the gateway's own check found no stray owner.
- The armv7 build of `SystemBackports` succeeds. The generator emits the new names as trampolines with the release's image as the first choice and these implementations as the fallback. The simd matrix globals need `<simd/simd.h>` in the generated file, so `skeleton.lua` now adds that include for a source-only global whose type names a simd type. The build reports six `@encode` warnings for the simd globals, which are harmless; `@encode` has no encoding for vector types.

## Not verified

- No device timing. The elementwise functions and the predicate filter are not measured on a Cortex-A9; the hot path is a scalar call per lane with no NEON. A before and after measurement on the phone is still to do.
- The predicate values on the device use the iOS 6 release's own `sin`, `cos`, `pow` and friends; the host test uses the Mac's. Only the emulator run checks the device path, and only for a sample.
