# CoreGraphics: colour conversion on iOS 6

The colour conversion names of the SDK 26.2 headers (`CGColorConversionInfo.h`, `CGColorMatching.h`, `CGColorSpace.h`)
are provided on iOS 6.1.3 by these files:

- `src/CoreGraphics/revenant_colour.c` and `revenant_colour.h`: the conversion engine. It reads ICC profiles, builds the
  conversions and converts pixel rows. It uses no system colour code.
- `src/CoreGraphics/revenant_colour_spaces.c`: generates the profiles of the published colour spaces.
- `src/CoreGraphics/revenant_colour_cg.c` and `.h`: the glue from CoreGraphics colour spaces to the engine.
- `src/CoreGraphics/CGColorConversionInfo10.m`: the `CGColorConversionInfo` type, registered with the runtime.
- `src/CoreGraphics/CGColorMatching9.m`: `CGColorCreateCopyByMatchingToColorSpace`.
- `src/CoreGraphics/CGColorSpaceNamed9.m`: `CGColorSpaceCreateWithName` for the new names and `CGColorSpaceCreateWithICCData`.

## The engine

- Profiles: ICC v2 and v4 RGB matrix/TRC profiles and grey TRC profiles. The header, the tag table and every tag are
  bounds-checked, so a malformed profile is refused (NULL) rather than read past its end.
- Tone curves: `curv` with 0 entries (identity), 1 entry (gamma in u8Fixed8) and n entries, and `para` types 0 to 4 as
  the ICC specification defines them. Each curve becomes a forward table and an inverse table of 2048 entries, with a
  check that the curve is monotonic. An 8-bit input code has its own table of 256 forward values, built with the
  transform.
- Colour: the matrix from the colorants to the D50 profile connection space, with the colorants already adapted to D50.
  A conversion is the destination's inverse matrix times the source's matrix, in double precision.
- The 8-bit pixel path: for three-channel profiles, with 8-bit components and 8-bit output, a conversion reads each
  input byte through the 256-entry table (premultiplied input is unpremultiplied first, then looked up in a float forward
  table of the source curve), multiplies by a single-precision copy of the matrix, and encodes each output with a table
  of the destination curve. The tables are built once per conversion object: 2561 entries per channel on a grid that is
  uniform within each power-of-two octave from 2^-20 to 1 (128 entries per octave), interpolated between entries. The
  output table is 16-bit and built from the same inverse the general path uses; it agrees with it to 0.003 of an 8-bit
  step at the worst point. The forward table is float, because a 16-bit one is coarser than the dark region of the
  profile's curve. Grey input and layouts other than 8-bit keep the general path. The conversion object is 172600 bytes,
  from 126464 before the pixel path: 46136 bytes more (three output tables of 16-bit entries, three float forward tables,
  and the matrix).
- Table profiles (`A2B0` and `B2A0` lookup tables) are not implemented: a profile with them gives NULL. The published
  spaces do not have them.
- Rendering intent is not used: the profiles have no perceptual table, and the Apple answers for them do not change with
  the intent.
- The engine is written from the ICC specification. No code of GPL, LGPL or Apple sources is used. lcms2 was not built
  or measured, so it is not used.

## Pixel layouts

A layout is the CoreGraphics bitmap information and the bits per component and per pixel. The engine reads and writes
each component at the byte offset its byte order gives: the components of a pixel are reversed within groups of 2 bytes
(`16Little`) or 4 bytes (`32Little`), so BGRA and ABGR with 8-bit components are read and written in memory order.

| Layout | macOS (the reference) | Engine |
| --- | --- | --- |
| default byte order | 8-bit components only | same |
| `16Little`, `16Big` | 16-bit components only | same |
| `32Little`, `32Big` | 8-bit and 32-bit components, not 16-bit | same |
| a float layout with no byte order | refused | refused |
| 16-bit with the default order | refused | refused |

Layouts that macOS refuses are refused by `CGColorConversionInfoConvertData`, and the engine refuses them too, so a
program sees the same answer. A skipped alpha byte is written as zero, as on macOS. All alpha placements, premultiplied
and not premultiplied, the three byte orders and 8-bit, 16-bit, half-float and 32-bit float components are supported.
The 8-bit layout with `16Little` and a 24-bit pixel was not measured.

## The named spaces

`CGColorSpaceCreateWithName` on iOS 6.1.3 answers NULL for the names below. The backport makes the spaces from the
published primaries and transfer functions, as ICC profiles:

| Name | Profile made from |
| --- | --- |
| `kCGColorSpaceSRGB` | D65, the sRGB curve |
| `kCGColorSpaceDisplayP3` | D65, the sRGB curve |
| `kCGColorSpaceAdobeRGB1998` | D65, gamma 563/256 |
| `kCGColorSpaceROMMRGB` | D50, gamma 1.8 |
| `kCGColorSpaceGenericGrayGamma2_2` | gray, the sRGB curve (measured on macOS: the neutrals follow it) |
| `kCGColorSpaceLinearSRGB` | the sRGB primaries, gamma 1 |
| `kCGColorSpaceLinearGray` | gray, gamma 1 |
| `kCGColorSpaceITUR_709` | the sRGB primaries, gamma 2.4 (the curve of the named space on macOS) |
| `kCGColorSpaceITUR_2020` | the BT.2020 primaries, gamma 2.4 |

`CGColorSpaceCopyPropertyList` has no backport body. On the emulator's 6.1.3 the system answers for every space measured:
a name for the device spaces, and the ICC bytes for the generated spaces. Both releases export it, so the system's
function is used.

Each generated space is a calibrated space with an ICC profile, so it converts. The backport makes a space only when the
system answers NULL; an answer from the system is kept.

Not generated:

- `kCGColorSpaceExtendedSRGB`, `kCGColorSpaceExtendedLinearSRGB`, `kCGColorSpaceExtendedGray`: their values lie outside
  0 to 1, which an ICC curve cannot take, and the engine clamps its input to 0 to 1. They stay NULL.
- `kCGColorSpaceDCIP3`: its conversions differ from macOS by up to 16 steps of 255 in 8-bit, with a D65 white point
  worse, and the cause is not known. It stays NULL.
- `kCGColorSpaceGenericRGB` and the generic gray 1.8 space: the system answers the device space, as before, and the
  backport does not replace that answer.

`CGColorSpaceCreateWithICCData` takes CFData or a `CGDataProvider` and makes a space from its bytes, or answers NULL
when the profile is not one the engine reads.

## `CGColorConversionInfo`

| Function | Behaviour |
| --- | --- |
| `CGColorConversionInfoCreate`, `CreateWithOptions` | a conversion from the source to the destination; NULL when either space has no profile, when they are the same space, or when the profile is a table profile. The options are accepted and not read. |
| `CGColorConversionInfoCreateFromList`, `...WithArguments` | a list of (space, transform type, rendering intent) triples ending with NULL. The triples alternate from-space and to-space. A list of one pair is `Create`. A longer list chains the conversions: the output of each to-space is read as the next from-space, as macOS does. A list that starts with a to-space, or ends with a from-space, refers to the display profile, which the release does not expose, so it is NULL. Two to-spaces in a row are NULL. A refused pair makes the whole list NULL, and the transforms already made are freed once. |
| `CGColorConversionInfoConvertData` | converts a buffer of rows with the conversion created for it. The tables are made once, when the object is created. A conversion of a grey buffer, in or out, is refused (false), as on macOS. |
| `CGColorConversionInfoGetTypeID` | the identifier the runtime registers for the type. |

`CGColorConversionInfoCreateForToneMapping` is not provided. An app that calls it fails to link, and it is listed as
missing. Tone mapping is an iOS 26 feature whose curves are not implemented here.

`CGColorCreateCopyByMatchingToColorSpace` converts one colour. The cases, in order:

- CMYK to CMYK returns the colour.
- RGB or grey to device CMYK uses the plain formula (see the next section).
- A device RGB or device grey colour has the profile of sRGB or gray 2.2 that the backport generates, so it goes to the
  engine, as a calibrated space does. When both spaces are calibrated the engine is used, and the last four transforms
  are kept, keyed by the two profile bytes, so a repeated match does not build the tables again.
- A device CMYK colour is drawn by the system into a 1 by 1 device RGB bitmap, which is the system's answer for a
  device colour, and the drawn device RGB colour then goes to the destination by the same rules as a device RGB colour.
  The alpha of the colour is applied to the drawn colour and kept.
- Any other pair uses the system's `CGColorTransformCreate` and `CGColorTransformConvertColor`.

A pattern destination or source is refused (NULL). Spaces are compared by profile bytes, not with `CFEqual`: on iOS
6.1.3 `CFEqual` reports DeviceRGB and the generic RGB space equal.

## Device CMYK

A device CMYK colour has no profile, so the engine cannot read it. Two answers exist on iOS 6.1.3, and the backport uses
each where the system gives one:

- Device CMYK into any other space: the system draws the colour into a device RGB bitmap, and the drawn values go on to
  the destination. The system's drawing does not follow the plain formula for mixed values: corners and greys agree
  with it, but cmyk(0.2, 0.4, 0.6, 0.1) draws to (179, 128, 76) where the formula gives about (184, 138, 92), and
  cmyk(1, 0.5, 0, 0) draws to (0, 128, 255). The backport returns the drawn values, so it agrees with the system.
  Drawing into a bitmap of a calibrated (ICC) space is not used: on iOS 6.1.3 the system fails that conversion (its log
  reports CGColorTransformConvertColorFloatComponents failed) and returns black, on the phone and on the emulator alike.
  The grid of 12 colours at alpha 1 and .5, drawn into device RGB, is the same on the phone and on the emulator, byte
  for byte; the emulator is not the cause.
- RGB or grey into device CMYK: `CGBitmapContextCreate` with a device CMYK space returns NULL on 6.1.3 for every RGB
  colour tested, so the system gives no reference. The backport uses the plain formula, k = 1 - max(r, g, b) and
  c = (1 - r - k) / (1 - k) and the same for m and y (k = 1 gives zeros). The direction is not comparable with the
  system; the host test holds the formula exact.

macOS's CMYK is not iOS 6.1.3's, so the host matching test does not compare this direction with macOS.

## Measured against macOS and against the exact result

`frameworks/Backports/tests/CoreGraphics/engine_test.m` (host test `engine`) converts a 17 by 17 by 17 grid between
every pair of the ten spaces above, in every layout of the table below, and compares three answers, in steps of 255:

- the engine against the exact result, computed in double precision from the profile bytes of the same space: the
  colorants and the curves are read from the bytes, with the same clamping as the engine (inputs and encoded outputs to
  0 to 1, and a linear value below half a 16-bit unit encodes to 0);
- the engine against macOS's conversion of the same bytes;
- macOS against the exact result.

The exact result is compared unrounded, so an 8-bit value is within 0.5 of it whenever the engine is exact.

| Layout | Engine vs exact | Engine vs macOS | macOS vs exact |
| --- | --- | --- | --- |
| 8-bit, every layout with 8-bit components | 0.500 | 2.000 | 2.000 |
| 16-bit RGB and RGBA, big and little endian | 0.004 | 2.093 | 1.724 |
| 32-bit float, little and big endian | 0.003 | 2.097 | 1.722 |
| half-float RGBA, little and big endian | 0.063 | 2.128 | 1.722 |
| 8-bit gray, gray alpha, premultiplied gray alpha | 0.500 | 1.000 | 0.534 |
| 16-bit and 32-bit float gray alpha | 0.002 | 0.051 | 0.052 |

Layouts that both sides refuse are counted, not compared. Half-float differs from exact by its own rounding (half an
ulp near 1 is 0.063 of 255).

What the numbers mean:

- The engine's output is exact for every value outside the dark region below: 8-bit within rounding, 16-bit and float
  within 1 of 65535.
- Engine against macOS is 2.0 steps at most in 8-bit and about 2.1 in 16-bit and float. macOS reads the same profile
  bytes, and its difference from the exact result is of the same size, so the gap is macOS's own dark-tone error, not
  the engine's.
- The dark region: a linear value below about 2.5e-5 (about one and a half 16-bit units) is outside the comparison.
  The profile's 16-bit curve has its first entries at 0 and one unit, so the curve cannot express those values, and
  the encoded result there can differ from the curve by up to 2 steps of 255. The harness counts these pixels and
  reports them separately (80927 of the grid's conversions).

Float input outside 0 to 1 is clamped to 0 to 1, as macOS clamps it on this release (measured: 1.5 and 1.0 give the
same output, and -0.2 and 0.0 do). No extension is applied.

The harness exits non-zero when the engine differs from exact by more than 0.51 in 8-bit, 0.02 in 16-bit and float,
0.07 in half float; when an RGB pair differs from macOS by more than 2.05 steps, or a grey pair by more than 1.05; when
a layout is refused by one side only; or when a skipped byte is not zero.

## Timing

A 1280 by 720 RGBA 8-bit frame, sRGB to Display P3, measured on the Mac (`-Os`, the mean of ten runs; the machine was shared,
so the numbers vary by about 20 percent):

| Conversion | Before | After |
| --- | --- | --- |
| Engine | 24 to 34 ms | 15 to 18 ms |
| macOS `CGColorConversionInfoConvertData` | 30 to 78 ms across runs, with the load of the shared machine; this work does not change it | the same |

One colour match, sRGB red to Display P3, on the Mac: 0.106 ms before the cache, 0.016 ms after it.

On the phone (iPhone 4S, iOS 6.1.3, locked throughout; the programs are the sources compiled into a phone binary, with
no installed package). The before build is `origin/main`'s `CGColorMatching9.m`, which calls the system's transform for
every colour; the after build is this branch. Means over the runs in brackets, the first call after them:

| Operation | Before | After |
| --- | --- | --- |
| Device RGB to device CMYK (2000 runs) | 0.0236 ms (first 3.01 ms), the system's transform | 0.0235 ms (first 0.18 ms), the formula |
| Device CMYK to device RGB (2000 runs) | 0.0231 ms (first 0.04 ms), the system's transform | 0.0885 ms (first 3.19 ms), the system's drawing |
| Device CMYK to sRGB (2000 runs) | not available: sRGB is NULL on iOS 6.1.3 without the backport | 0.0909 ms (first 0.16 ms) |
| sRGB red to Display P3 (2000 runs) | not available: the named spaces are NULL on iOS 6.1.3 without the backport | 0.0270 ms (first 13.22 ms) |
| Image 320 by 480 RGBA8, sRGB to Display P3 (20 runs) | not available: `CGColorConversionInfoCreate` is not in the system, so an app fails at load | 118.67 ms (first 120.29 ms) |
| Image 960 by 640 RGBA8, sRGB to Display P3 (5 runs) | not available (as above) | 475.84 ms (first 481.18 ms) |
| Video frame 640 by 480 BGRA8, sRGB to Display P3 (20 runs) | not available (as above) | 217.15 ms (first 221.51 ms) |

The image and frame rows cost about 0.25 microseconds a pixel on the phone after the pixel-path change below, where the
table above had 0.75 to 0.85. The Mac's frame (15 to 18 ms for 1280 by 720, about 0.02 microseconds a pixel) is still
about ten times faster per pixel.

## The pixel path on the phone

The same programs were run on the phone, locked, before and after the pixel-path change (the branch tip before it,
`98cb4f513`, and this change). Each row is the mean of 20, 5 or 20 runs, the two builds interleaved in two rounds, and
the rounds are averaged:

| Conversion | Before | After | Speed |
| --- | --- | --- | --- |
| Image 320 by 480 RGBA8, sRGB to Display P3 | 130.6 ms (0.85 us a pixel) | 40.5 ms (0.26 us a pixel) | 3.2 times |
| Image 960 by 640 RGBA8, sRGB to Display P3 | 528.0 ms (0.86 us a pixel) | 160.2 ms (0.26 us a pixel) | 3.3 times |
| Video frame 640 by 480 BGRA8, sRGB to Display P3 | 242.4 ms (0.79 us a pixel) | 71.3 ms (0.23 us a pixel) | 3.4 times |
| General path: image 320 by 480 RGBA8 to RGBA16, sRGB to Display P3 | 140.4 ms (0.92 us a pixel) | 140.9 ms (0.92 us a pixel) | unchanged |

The general path is the same code in both builds, so its row is the control for the machine's load.

The output of the 320 by 480 image is identical to the before build's, byte for byte. The 640 by 480 frame differs in
2400 of 1228800 bytes, always by one step.

Where the time went, on the phone, per pixel, from the profiling program that includes the engine source:

| Stage | Before | After |
| --- | --- | --- |
| Reading and writing the components through the layout | 0.33 us | inside the loop, with the byte offsets fixed per row |
| The three inverse curve evaluations | 0.26 us | replaced by the three output tables, 0.09 us |
| The 3x3 matrix | 0.14 us, in double precision | 0.04 us, in single precision |
| The source lookups | 0.03 us | 0.02 us |
| The whole conversion | 0.84 us | 0.25 us |

The remaining cost is the loop's stores and its flags for alpha and premultiplication.

Premultiplied input, which UIKit images with alpha nearly always are, was at the general path's speed before the last
round: 383 ms for the 320 by 480 image (2.45 us a pixel), against 88 ms now (0.57 us a pixel), 4.4 times faster. The
output of that image differs from the general path's in 600 of 614400 bytes, always by one step.

A NEON version of the matrix, the clamp and the table index, for eight pixels at a time with a single vector load and
store, was written and measured on the phone, and dropped: 0.30 us a pixel against 0.24 us for the scalar loop, so it is
a quarter slower. The table lookups are scalar in either form, since NEON has no gather, and the conversions between
vector and scalar lanes cost more than the arithmetic saves.

## Not done

- Tone mapping is not provided (see above).
- The options of `CreateWithOptions` and of the list forms are not read.
- Table profiles (A2B0, B2A0).
- Extended sRGB, extended linear sRGB and extended gray (values outside 0 to 1).
- Display P3 is not generated while its conversions differ from macOS (see above).
- Float input outside 0 to 1 is clamped to 0 to 1; macOS extends the curves there.

## The tests

- Host, comparison with macOS: `engine` (`frameworks/Backports/tests/CoreGraphics/engine_test.m`). It also compares the
  8-bit pixel path with the general path over every pair of the spaces that are matrix and curve, with 8-bit output in
  four layouts: the grid of 17 levels per channel and 20000 random RGBA pixels, at most one step apart, alpha exact.
- Host, colour matching against macOS: `matching` (`frameworks/Backports/tests/CoreGraphics/matching_test.m`). It covers
  device RGB, grey and CMYK sources and destinations, sRGB to Display P3, and the pattern refusal. Before this change the
  matching code answered NULL for six device colours. After it, the largest differences from macOS are 0.00005 for
  device RGB to sRGB, 0.00002 for device RGB to Display P3, 0.00007 for device grey, 0.00024 for device CMYK to sRGB
  (drawn by the system, 8-bit), 0.00011 for sRGB to device RGB, and 0.00016 for sRGB red to Display P3, all within
  the test's tolerances. sRGB to device CMYK is checked against the formula, exactly (0.00000), not against macOS.
- Host, conversion lists: `conversion_list` (`frameworks/Backports/tests/CoreGraphics/conversion_list_test.m`). It
  makes a list whose second pair is refused. Under AddressSanitizer the committed code reported a double free in the
  finalizer, and the code now passes it.
- Runtime on iOS 6.1.3: `frameworks/Backports/tests/runtime/cases/colour_conversion.m`, case `colour_conversion`. It
  checks the named spaces, sRGB red to Display P3 (234, 51, 35, within one step), the same-space and device NULLs, a
  chained list against two conversions in sequence, the device and CMYK matches, the pattern refusal, and a 1280 by 720
  frame, and the 8-bit conversion against the 16-bit conversion (the general path) on a grid and random pixels, within one
  step. It passed on the emulator with firmware 6.1.3+iPhone4.1, both the positive run and the negative control. The
  device CMYK check is a 12-colour grid at alpha 1 and .5, each colour drawn by the system into a device RGB bitmap and
  held to our match within one 8-bit step. The device has not run the case; the phone numbers are in the timing section.
