# CoreGraphics: CGColorConversionInfo on iOS 6

`frameworks/Backports/src/CoreGraphics/CGColorConversionInfo10.m` gives the iOS 10 colour conversion names of the
SDK 26.2 headers (`CGColorConversionInfo.h`) to iOS 6.1.3. The class is a Core Foundation type registered with
the runtime, and its creators answer from the release's colour transform engine, the private `CGColorTransformCreate`,
`CGColorTransformConvertColor` and `CGColorTransformRelease`, which the release exports.

The release cannot do most of what macOS does with these names, and each answer below is one Apple gives for the same
input, not a fixed value. The one difference that is not a refusal is the colour itself: where a conversion exists, the
backport would compute it with the release's engine, and none exists on this release for the pairs measured here.

## The names

| Name | On iOS 6.1.3 | On macOS |
| --- | --- | --- |
| `CGColorConversionInfoGetTypeID` | the identifier the runtime registers for the type | a type identifier (75 in one run) |
| `CGColorConversionInfoCreate` | NULL for an uncalibrated space (DeviceRGB, and the named generic RGB space, which is the device space on this release), a nil space, the same space, and a calibrated pair the engine cannot convert | NULL for the same space, uncalibrated spaces and nil; a conversion otherwise |
| `CGColorConversionInfoCreateWithOptions` | as `Create`, with the options given to the engine | as `Create`; options change the conversion |
| `CGColorConversionInfoCreateFromList`, `...WithArguments` | NULL: the only list this release could create is a from-space and a to-space pair, and that pair is a calibrated conversion, which is NULL; a list with an implicit device end is NULL | a pair from-space then to-space equals `Create`; an implicit end uses the display profile, which programs cannot read on this release |
| `CGColorConversionInfoCreateForToneMapping` | NULL, with the error `NSCocoaErrorDomain` 3328 (`NSFeatureUnsupportedError`), since tone mapping is an iOS 26 feature | a conversion |
| `CGColorConversionInfoConvertData` | false: no information object is created on this release for a pair the engine converts | converts a pixel buffer in the given formats |
| `kCGColorConversionBlackPointCompensation`, `kCGColorConversionTRCSize` | the names macOS gives (`kCGColorTransformBlackPointCompensation`, `kCGColorConversionTRCSize`), recorded in `constant-values.txt` | the same |

## What the release's engine does

Measured on the 6.1.3 emulator with two spaces made from profile bytes: the sRGB profile of macOS (3144 bytes) and its
generic RGB profile (1992 bytes), loaded with `CGColorSpaceCreateICCBased`. A colour in sRGB is converted to:

- the named generic RGB space: a colour comes back;
- sRGB itself: a colour comes back;
- generic RGB from its profile, and device RGB to generic RGB from its profile: NULL.

So the engine converts to its device space and does no conversion between two calibrated spaces. On macOS the same sRGB
red becomes `251 0 7` in generic RGB, and `234 51 35` in Display P3, which this release does not name at all.

`CGColorConversionInfoCreate` therefore probes the engine: it converts a mid-grey colour in the source space, and answers
NULL when the engine does not, as it does for every calibrated pair measured above. The probe runs once per created
object.

## Why no rounding limit

The difference from macOS is not rounding of the colour engine. On this release the conversion between two calibrated
spaces is not computed at all, so there is no colour to compare, and the largest difference over a grid of colours is not
defined. Nothing in the backport converts between two calibrated spaces by a fixed or approximate answer.

## Two facts of this release that the backport depends on

- `CGColorSpaceCreateWithName(kCGColorSpaceGenericRGB)` returns the device RGB space: its name is
  `kCGColorSpaceDeviceRGB` and it has no ICC profile. `kCGColorSpaceSRGB` is not a name of this release (NULL).
- `CFEqual` of DeviceRGB and of the generic RGB space is true on this release, and false on macOS. A space is
  therefore calibrated here when it has an ICC profile (`CGColorSpaceCopyICCProfile`), and two spaces are the same when
  they are one object or their profiles are equal bytes. `CGColorMatching9.m` compares spaces with `CFEqual` to find the
  device spaces, which on this release finds every RGB space; that file is not changed here.

## The test

`frameworks/Backports/tests/runtime/cases/colour_conversion.m` (runtime case `colour_conversion`) passes on the iOS 6.1.3
emulator. It checks the NULL answers listed above, that the type is registered, that the list forms and tone mapping are
NULL with the error, and that converting with no information converts nothing. Its sRGB and generic RGB profiles are
`colour_conversion_srgb.h` and `colour_conversion_generic.h`, taken from macOS.

A macOS reference run converts the same profiles: sRGB to generic RGB is not NULL there, which is the gap this page names.
