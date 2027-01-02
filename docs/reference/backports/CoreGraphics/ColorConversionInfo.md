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
  check that the curve is monotonic.
- Colour: the matrix from the colorants to the D50 profile connection space, with the colorants already adapted to D50.
  A conversion is the destination's inverse matrix times the source's matrix.
- Table profiles (`A2B0` and `B2A0` lookup tables) are not implemented: a profile with them gives NULL. The published
  spaces do not have them.
- Rendering intent is not used. The profiles have no perceptual table, and the measured Apple answers for matrix
  profiles do not change with the intent.
- The engine is written from the ICC specification. No code of GPL, LGPL or Apple sources is used. lcms2 was not built
  or measured, so it is not used.

## The named spaces

`CGColorSpaceCreateWithName` on iOS 6.1.3 answers NULL for `kCGColorSpaceSRGB` and the other new names. The backport
makes the spaces from the published primaries, white points and transfer functions, as ICC profiles:

| Name | Profile made from |
| --- | --- |
| `kCGColorSpaceSRGB` | D65, the sRGB curve |
| `kCGColorSpaceDisplayP3` | D65, the sRGB curve |
| `kCGColorSpaceAdobeRGB1998` | D65, gamma 563/256 |
| `kCGColorSpaceROMMRGB` | D50, gamma 1.8 |
| `kCGColorSpaceGenericGrayGamma2_2` | gamma 2.2 |

Each generated space is a calibrated space with an ICC profile, so it converts. The backport makes a space only when
the system answers NULL; an answer from the system is kept.

`kCGColorSpaceGenericRGB` is not changed. On iOS 6.1.3 it names the device RGB space, which has no profile, so it does
not convert.

`CGColorSpaceCreateWithICCData` takes CFData or a `CGDataProvider` and makes a space from its bytes, or answers NULL
when the profile is not one the engine reads.

## `CGColorConversionInfo`

| Function | Behaviour |
| --- | --- |
| `CGColorConversionInfoCreate`, `CreateWithOptions` | a conversion from the source to the destination; NULL when either space has no profile, when they are the same space, or when the profile is a table profile. The options are accepted and not read. |
| `CGColorConversionInfoCreateFromList`, `...WithArguments` | a list of (space, transform type, rendering intent) triples ending with NULL. The triples alternate from-space and to-space. A list of one pair is `Create`. A longer list chains the conversions: the output of each to-space is read as the next from-space, as the reference does. A list that starts with a to-space, or ends with a from-space, refers to the display profile, which the release does not expose, so it is NULL. Two to-spaces in a row are NULL. |
| `CGColorConversionInfoCreateForToneMapping` | NULL, with no error set. Tone mapping is an iOS 26 feature, and it is not implemented here. |
| `CGColorConversionInfoConvertData` | converts a buffer of rows with the conversion created for it. The tables are made once, when the object is created. A conversion of a grey buffer, in or out, is refused (false), as on the reference. |
| `CGColorConversionInfoGetTypeID` | the identifier the runtime registers for the type. |

A conversion of a pixel buffer supports 8-bit, 16-bit and 32-bit float components, in big and little byte order,
with every alpha placement (first or last, skipped or not), premultiplied and not premultiplied. A pair of conversions
in a list is run one row at a time through a float buffer.

`CGColorCreateCopyByMatchingToColorSpace` makes the same conversion for one colour. The comparison of the device spaces
uses the profile bytes, not `CFEqual`: on iOS 6.1.3 `CFEqual` reports DeviceRGB and generic RGB equal, so it cannot
tell a device space from a calibrated one.

## Measured against macOS

`frameworks/Backports/tests/CoreGraphics/engine_test.m` (host test `engine`) builds the profiles of the engine and
gives the same profile bytes to macOS. It converts a 17 by 17 by 17 grid of colours in every pair of spaces, in 8-bit,
16-bit and float formats with every alpha placement, and compares the engine's answer with Apple's. RGB conversions
are compared with `CGColorConversionInfoConvertData`; conversions that involve a grey space are compared with
`CGColorCreateCopyByMatchingToColorSpace`, since the reference refuses grey buffers.

| Pair (RGB spaces: sRGB, Display P3, Adobe RGB, ROMM RGB, generic RGB) | Largest difference, steps of 255 |
| --- | --- |
| The other 19 ordered pairs, every format | 1.000 |
| Display P3 to Adobe RGB, 16-bit big-endian | 1.066 |

| Pair with a grey space (generic gray 1.8, generic gray 2.2) | Largest difference, steps of 255 |
| --- | --- |
| sRGB, Display P3, Adobe RGB, generic RGB, ROMM RGB to grey | 0.50 to 0.71 |
| grey to sRGB, Display P3, Adobe RGB | 0.42 to 0.50 |
| grey to ROMM RGB, generic RGB | 0.00 |
| grey 2.2 to any RGB space or grey | 0.03 to 0.49 |

Every 8-bit RGB answer is within one step of 255. The 16-bit case is 0.066 of a step above one step: the engine's
2048-entry tables are the cause that was measured, and the rest was not traced. The grey answers are 0.4 to 0.7 of a
step: the grey conversion is one channel through the same tables, and its remaining error was not traced. The harness
exits non-zero when an RGB pair exceeds 1.1 steps or a grey pair exceeds 0.75, or when an RGB pair is refused.

The 242 conversions not made in the harness are grey buffers, which the reference and the engine both refuse.

## Timing

A 1280 by 720 RGBA 8-bit frame, sRGB to Display P3, measured as the mean of ten runs on the Mac (`-O2`):

| Conversion | Time per frame |
| --- | --- |
| Engine | 0.022 s |
| Apple `CGColorConversionInfoConvertData` | 0.041 s |

The runtime case `colour_conversion` converts the same frame on the iOS 6.1.3 emulator and logs the time; see the test
section for its result.

## Not done

- Tone mapping (`CreateForToneMapping`): NULL with no error. Apple's answer needs the iOS 26 curves, which are not
  implemented, so this is a gap, not a reported error.
- The options of `CreateWithOptions` and the list forms are not read.
- Table profiles (A2B0, B2A0), and the colour of a profile that has them.
- `kCGColorSpaceGenericRGB` stays the device space.

## The tests

- Host: `engine` (`frameworks/Backports/tests/CoreGraphics/engine_test.m`), run with `xmake test -P . 'CoreGraphicsBackports_engine_test/default'`.
- Runtime on iOS 6.1.3: `frameworks/Backports/tests/runtime/cases/colour_conversion.m`, case `colour_conversion`. It checks
  the named spaces, sRGB red to Display P3 (234, 51, 35, within one step), the same-space and device NULLs, a chained list
  against two conversions in sequence, the matching of sRGB red, a 1280 by 720 frame, and that a NULL info converts nothing.
