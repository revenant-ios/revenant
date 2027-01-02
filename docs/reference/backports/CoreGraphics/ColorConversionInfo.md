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

`CGColorCreateCopyByMatchingToColorSpace` converts one colour. When both spaces are calibrated it uses the engine, and
the last four transforms are kept, keyed by the two profile bytes, so a repeated match does not build the tables again.
When either space is a device, CMYK or pattern space, it uses the system's `CGColorTransformCreate` and
`CGColorTransformConvertColor`, as before; a device colour has no profile, so the engine cannot convert it. A pattern
destination or source is refused (NULL). Spaces are compared by profile bytes, not with `CFEqual`: on iOS 6.1.3
`CFEqual` reports DeviceRGB and the generic RGB space equal.

## Measured against macOS

`frameworks/Backports/tests/CoreGraphics/engine_test.m` (host test `engine`) builds the profiles of the engine from the
published definitions and compares it with macOS on the same named spaces, in every pair of the ten spaces above. The
colours are a 17 by 17 by 17 grid of RGB values, and a 17-step grey ramp for the grey spaces, with alpha 200/255 where
the layout has alpha. For a pair of RGB spaces each layout converts into itself; for a pair with a grey space the input
and output layouts are taken in turn from the layouts of each channel count.

Three numbers are given for each layout, the largest over all pairs, in steps of 255:

- the engine against the exact result, computed in double precision from the published definitions (which macOS
  differs from by its own residue: the third column);
- the engine against macOS;
- macOS against the exact result.

| Layout | Engine vs exact | Engine vs macOS | macOS vs exact |
| --- | --- | --- | --- |
| 8-bit RGB, RGBX, XRGB, RGBA, ARGB, BGRA, ABGR, BGRX, XBGR | 3.000 | 2.000 | 3.000 |
| 8-bit premultiplied RGBA, ARGB, BGRA | 2.000 | 2.000 | 3.000 |
| 8-bit RGBA, 32-bit big-endian byte order | 3.000 | 2.000 | 3.000 |
| 16-bit RGB, RGBA, big and little endian | 2.572 | 1.724 | 3.125 |
| 32-bit float RGB, RGBA, little and big endian | 2.570 | 1.722 | 3.123 |
| half-float RGBA, big and little endian | 2.570 | 1.722 | 3.123 |
| 8-bit gray, gray alpha, gray alpha first, gray alpha premultiplied | 1.000 | 1.000 | 1.000 |
| 16-bit gray alpha | 0.023 | 0.051 | 0.051 |
| 32-bit float gray alpha | 0.024 | 0.050 | 0.047 |

Layouts that both sides refuse (the 16-bit and float layouts with the wrong byte order, and the float layout with no byte
order) are not compared; the harness counts them as refused by both, and it fails if only one side refuses.

What the numbers mean:

- The largest difference from macOS is 2.0 steps, for RGB pairs, in 8-bit and in 16-bit and float. It occurs where a
  channel is near black: macOS gives 0 where the exact result and the engine give a residue of 1 to 2 steps, from the
  rounding of the colorants in the profile. The residue is a property of the profile format (s15Fixed16 colorants), and
  it is amplified by the steep inverse of the curve near black.
- The engine's largest difference from exact is 3 steps, the same as macOS's largest difference from exact.
- The 16-bit and float numbers show the same residue as the 8-bit ones: the worst pixels are the near-black ones above.
  The tables were not refined, so the share of the error that the 2048-entry tables contribute is not measured.
- Every pair with a grey space is within 1 step of macOS in 8-bit, and within 0.05 steps in 16-bit.

The harness exits non-zero when an RGB pair differs from macOS by more than 2.05 steps, when a grey pair differs by more
than 1.05 steps, when a layout is refused by one side only, or when a skipped byte is not zero.

## Timing

A 1280 by 720 RGBA 8-bit frame, sRGB to Display P3, measured on the Mac (`-Os`, the mean of ten runs; the machine was shared,
so the numbers vary by about 20 percent):

| Conversion | Before | After |
| --- | --- | --- |
| Engine | 24 to 34 ms | 15 to 18 ms |
| macOS `CGColorConversionInfoConvertData` | 30 to 78 ms across runs, with the load of the shared machine; this work does not change it | the same |

One colour match, sRGB red to Display P3, on the Mac: 0.106 ms before the cache, 0.016 ms after it.

The iOS measurement of the frame and the colour match is not done: the device build needs the shared swift-runtime
package, which was being rebuilt. The figures above are the Mac's only.

## Not done

- Tone mapping is not provided (see above).
- The options of `CreateWithOptions` and of the list forms are not read.
- Table profiles (A2B0, B2A0).
- Extended sRGB, extended linear sRGB and extended gray (values outside 0 to 1).
- Display P3 is not generated while its conversions differ from macOS (see above).
- Float input outside 0 to 1 is clamped to 0 to 1; macOS extends the curves there.

## The tests

- Host, comparison with macOS: `engine` (`frameworks/Backports/tests/CoreGraphics/engine_test.m`).
- Host, colour matching against macOS: `matching` (`frameworks/Backports/tests/CoreGraphics/matching_test.m`). It covers
  device RGB, grey and CMYK sources and destinations, sRGB to Display P3, and the pattern refusal. The committed matching
  code answered NULL for six device colours.
- Host, conversion lists: `conversion_list` (`frameworks/Backports/tests/CoreGraphics/conversion_list_test.m`). It
  makes a list whose second pair is refused. Under AddressSanitizer the committed code reported a double free in the
  finalizer, and the code now passes it.
- Runtime on iOS 6.1.3: `frameworks/Backports/tests/runtime/cases/colour_conversion.m`, case `colour_conversion`. It
  checks the named spaces, sRGB red to Display P3 (234, 51, 35, within one step), the same-space and device NULLs, a
  chained list against two conversions in sequence, the device and CMYK matches, the pattern refusal, and a 1280 by 720
  frame. It has not been run yet; see the timing section.
