# UIKit: Assets.car on iOS 6

An application built for iOS 7 or later keeps its images, named colours and data sets in `Assets.car`. iOS 6 has no CoreUI, so
the backports read the file themselves. The reader is `RevenantAssetCatalog` in `frameworks/Backports/src/UIKit/`, shared by
data sets (`NSDataAsset`), colours (`UIColor colorNamed:`) and images (`UIImage imageNamed:` and its variants). A loose file that
iOS 6 finds by itself is still preferred, so an application without a car behaves as before.

## The file

`RevenantAssetCatalog` maps the file (`NSDataReadingMappedIfSafe`) and never copies it. Every read is bounds-checked: a
damaged or truncated file yields nothing, and the decoders refuse what they cannot check. At open it reads the BOM block table,
the variables, the key format and the facet keys (one index of names to identifiers), and it groups the renditions by identifier
on first use. A catalogue is cached per path, file number, modification date and size.

A decoded image is kept in an `NSCache` by name, bundle and traits, and `imageNamed:` asks it before the system searches the
bundle. On an iPhone 4S a repeated name takes 0.07 ms; when the system searches first it takes 1.1 ms, nearly all of it the system's
search. A name found nowhere takes 1.6 ms, against 1.5 ms before.

For a deployment target of iOS 7 `actool` leaves a JPEG image set out of the catalogue and writes the file beside it, so such an
image is asked for as `Photo.jpg`. The `imageNamed:` path search of UIKit 7.0.1 adds only `png` to a name without an extension.

A rendition is chosen by its key. Each attribute of the key format is scored:

- idiom: the device's idiom exactly, else universal; other idioms are refused;
- scale: the device's scale, else the next larger, else smaller;
- appearance: light only (`UIAppearanceAny`, value 0); dark variants are not used;
- display gamut: sRGB, else Display P3 converted to sRGB (`colorNamed:` and images);
- horizontal and vertical size class, localization, subtype and any other attribute: zero only;
- the element and part of the name's facet must match the rendition's, except for a vector rendition, which carries its own part.

Layout filters narrow the choice: colours are layout 1009, vectors layout 9, data sets layout 1000. A name that is an icon or a
multi-size set (layouts 1010 and 1019) is not chosen by size; `imageNamed:` logs that once and returns nil.

## Entry points

- `+[NSDataAsset initWithName:bundle:]`: the data bytes and the type identifier.
- `+[UIColor colorNamed:]` and `colorNamed:inBundle:compatibleWithTraitCollection:`: a colour set is found before the loose
  file; the loose file is the fallback.
- `+[UIImage imageNamed:]` is exchanged at load with a category method that calls the original first, so the loose file wins and
  the car is the fallback. `imageNamed:inBundle:compatibleWithTraitCollection:` does the same for other bundles, and
  `imageNamed:inBundle:withConfiguration:` reaches the same code through the first.
- Images named in nibs go through `imageNamed:` and so see the car as well. This is not checked on a device yet.

A vector rendition is preferred over the rasters of the same name, as CoreUI does for preserved vectors.

## Colours

The colour payload (`COLR`, stored as `RLOC`) holds a colour space and components. Converted to sRGB and clamped to 0 to 1:

| Space | Conversion |
| --- | --- |
| sRGB, extended sRGB | the components as they are, clamped |
| Display P3 | the P3 to sRGB matrix (`RevenantColorSpace.c`), shared with `colorWithDisplayP3` |
| gray gamma 2.2 | `w^2.2`, then the sRGB encoding |
| extended linear sRGB | the sRGB encoding, clamped |

A system colour, the generic colour space and any other space are refused, and the reason is logged once.

## Images

The bitmap of a rendition is a `MLEC` record: flags (bit 0 chunks follow, bit 1 opaque), encoding, length, then the data or
`KCBC` chunks with a row count. Every decoder writes premultiplied BGRA rows. Gray with alpha (`GA8 `) is stored as gray then
alpha in every encoding, which is the order CoreUI draws.

| Encoding | State |
| --- | --- |
| uncompressed (0) | ARGB verified (7.0 fixture); GA8 and GRAY implemented, not exercised by a fixture |
| RLE (1) | verified: a 9.0 gray rendition (GA8) and a 7.0 vector raster |
| ZIP (2) | verified: a 7.0 vector raster; raw deflate, zlib and gzip without extra fields through `compression_decode_buffer(COMPRESSION_ZLIB)` |
| LZFSE (4) | verified: a 9.0 vector raster; the Apple block walk calls `compression_decode_buffer(COMPRESSION_LZFSE)` |
| LZVN (3) in `bvxn` blocks | implemented through the same block walk; not produced by actool 7 to 10 and not in the local catalogues |
| raw LZVN, without block framing | decoded with the Compression backport's LZVN (private algorithm 0x900, `CompressionBuffer.c`); verified as the tiles of legacy deepmap |
| palette (8) | verified on the local catalogues (palette atlases); not in a fixture |
| deepmap2 (11), 8 bit, methods raw, predictive, lossless and palette, `KCBC` tile grids | ARGB and GA8 verified on the local catalogues |
| legacy deepmap (10), 8 bit | verified (12.0 fixture, GA8 gray): wrapper versions 1 and 5 are read; a wrapper with another version is refused |
| deepmap 16-bit, ARGB16 (RGBW) | refused, logged once |
| JPEG, raw in a `DWAR` payload | verified: ImageIO decodes it as CoreUI does (12.0 fixture) |
| JPEG with LZFSE alpha (5) | refused, logged once |
| HEIF and HEVC (9), blurred (6), ASTC (7), DXTC (12) | refused, logged once; iOS 6 has no decoder for them |
| RGB555 | implemented, not exercised by a fixture or a local catalogue |
| packed image: internal link (layout 1003, `KLNI`) | verified: resolved by exact key into the atlas, then cropped |
| PDF vector (layout 9, `PDF ` payload) | drawn with CoreGraphics at the device scale (below) |

Internal links: the frame's Y is measured from the bottom of the atlas, as CoreUI measures it and as `ipsw`'s `cropReference`
states. A chunk's length is the row stride times its rows, so the last row's padding is inside the bound.

Scale comes from the rendition's scale (100, 200, 300). The EXIF orientation (resource 1006) is passed to `UIImage` as its
orientation. The template flag (bit 3 of the header flags) makes the image `UIImageRenderingModeAlwaysTemplate`.

### Resizing and alignment

`RevenantAssetResizingOf` reads the slices (resource 1001) and the metrics (resource 1003) of a rendition. `UIImage` applies them
with `resizableImageWithCapInsets:resizingMode:` and `imageWithAlignmentRectInsets:`, both iOS 6 APIs, so the iOS 6 UIKit does the
drawing. What the car holds, as read from the fixtures and compared with CoreUI:

- Layout: a sliced image is an internal link whose `KLNI` record carries the layout as a u16 at offset 24. The values are 20
  (three parts, horizontal, tile), 21 (horizontal, stretch), 23 (vertical, tile), 24 (vertical, stretch), 30 (nine parts, tile)
  and 31 (nine parts, stretch). CoreUI's resizing mode is 0 for tile and 1 for stretch, which is `UIImageResizingMode` on the
  device. The `ipsw` layout table names 0 to 9 and 12, and leaves 20 as unknown; the mapping above is from our fixtures.
- Slices: a count, then `x, y, width, height` as u32 for each slice, with the origin at the bottom left. A horizontal or
  vertical image has three slices and the centre is slice 1; a nine-part image has nine and the centre is slice 4. The cap
  insets are left `x`, right `W - (x + width)`, bottom `y`, top `H - (y + height)`, in pixels of the rendition's scale. A
  rendition with one slice is not sliced.
- Metrics: a count, then `left, top, right, bottom, width, height` as int32. The first four are the alignment insets in pixels,
  and the size is the alignment rectangle. An image without alignment has zeros.
- Scale: the insets are in pixels of the rendition's scale, so a 2x rendition with the same written value has half the points.
  CoreUI's `edgeInsets` and `alignmentEdgeInsets` are in points, as the reader's values are.

`actool` in this Xcode (27.2) honours `resizing` and `alignment-insets` only inside each `images` entry of `Contents.json`. Placed at
the `properties` level they were ignored, and the car held one slice covering the whole image; that was checked with four
placements. The fixtures use the per-entry placement.

The comparison covers `hasSliceInformation`, `resizingMode`, `edgeInsets`, `hasAlignmentInformation` and `alignmentEdgeInsets` of
the CoreUI image at 1x and 2x, for the six sets in the image fixture (nine-part stretch and tile, horizontal and vertical
three-part, alignment only, and alignment with nine parts). All agree.

Not covered: a sliced rendition stored directly rather than as a link (the header layout is read by the same code, but every
image in the fixtures is a link); a sliced layout that is not in the table above is refused and logged once; the alignment of a
vector rendition (`vectorGlyphAlignmentRectInsets`) is not read.

## Vectors

The `PDF ` payload is DWAR-framed. `RevenantAssetCreateVectorImage` opens the page with `CGPDFDocument`, applies the page's
media box and rotation, and draws it into a premultiplied BGRA context of `ceil(size * scale)` pixels.

Against the raster actool made from the same PDF at 1x, 2x and 3x, the drawing differs by at most one 8-bit step.

## Tests

- `frameworks/Backports/tests/UIKit/asset_catalog_test.m` (`UIKitBackports_asset_catalog_test`): compiles a fixture data set with
  `actool` at 12.0, compares the bytes with the file and with CoreUI, checks names that are missing or empty, and reads every
  truncation and every byte flip of the car: no crash, no bytes past the file.
- `asset_color_test.m` (`UIKitBackports_asset_color_test`): compiles the colour fixture at 6.0, compares each variant (light,
  dark, P3 converted, gray, extended, iPhone and iPad) with CoreUI's colour converted to sRGB, within one 8-bit step, and refuses
  synthetic payloads that are truncated, empty, NaN, a system colour, the generic space or with the wrong count.
- `asset_image_test.m` (`backports/assetimage`, run by `asset_image_backport_test.lua`, which builds the decoders with the
  codec packages and a zlib header from the SDK): compiles the image fixture at 12.0, 9.0 and 7.0 and compares each rendition
  with CoreUI. Pixels are compared as the image's own colour space, premultiplied BGRA, byte for byte, except vectors (one step)
  and gray (the native 16-bit gray of CoreUI, byte for byte). It checks the template flag, the resizing and alignment (above),
  and reads damaged and truncated catalogues. The run reports `checks=146 failures=0`.

The fixtures are our own: `tests/UIKit/asset_catalog/Fixture.xcassets` and `tests/UIKit/asset_image/Fixture.xcassets`, with the
PNG, JPEG and PDF generated for the purpose. `xmake test -P .` needs `DEVELOPER_DIR` to name an Xcode with `actool`, and the CoreUI
oracle needs a Mac. AddressSanitizer and UBSan ran clean on the three asset test programs (13, 19 and 146 checks). A mutation run decoded the image, resizing, colour and data paths of five cars with both sanitizers. The colour and data car and
the 12.0 data car were mutated at every truncation length and every byte; the 9.0, 12.0 and 7.0 image cars at every 14th, 2nd and
12th position; each car also got 3000 seeded runs of one to three byte flips. Nineteen batches, none failing.

## GA8 against CoreUI

On the eleven application catalogues on the development Mac, read with the same decoders and compared with CoreUI natively
(one rendition per name and scale, light appearance, iOS idioms, the atlas names skipped): 1705 gray renditions match and none
differ. Before the last fixes, a comparison with a faulty oracle showed 12 mismatches; they came from comparing CoreUI's gray
image through a 4-channel context and against dark-appearance renditions, and the channel order was the one now in use. ARGB
renditions of the same catalogues match in every encoding. The catalogues are not in the repository.

## Coverage on local catalogues (not committed)

The comparison above is the coverage on the local catalogues. Refusals there are icon and multi-size names (no rendition is
chosen) and one HEIF rendition.

## Device check

`frameworks/Backports/xmake.lua` defines the target `AssetCatalogProbe`: a command-line program for armv7 that reads the car with
the device's reader. It is built with `xmake f -P . -p iphoneos -a armv7` and `xmake build -P . AssetCatalogProbe`. Its build
compiles the catalogue and image fixtures with `actool` at 7.0 (`Assets.car`) and the image fixture at 9.0 (`Assets9.car`), and
compiles a generator against the Mac's CoreUI that writes the expected checksums, sizes and colour components into the build. The output folder is
`build/iphoneos/armv7/release/AssetCatalogProbe-bundle/` and holds `AssetCatalogProbe`, `Assets.car`, `Assets9.car`,
`Info.plist` and the loose `Photo.jpg`. Copy the whole folder to the device and run `AssetCatalogProbe` there.

The probe prints one `ok` or `FAIL` line per item (an image's pixel checksum and size, a colour's components), the
open time of each catalogue, the first decode time of each encoding, and the resident memory before and after the opens.
Its final line is `probe items ok N failed M`. The items are in `tests/device_probe/asset_catalog_items.h`. The probe does not
check the resizing and alignment values; they are checked on the Mac only.

## What is open

- Raw LZVN decoding is the Compression backport's own; the 16-bit deepmap, ARGB16, HEIF, JPEG with LZFSE alpha, blurred, ASTC and
  DXTC are refused and logged.
- Legacy deepmap wrappers other than versions 1 and 5 are refused.
- Sliced renditions stored directly, and the vector alignment, are not verified (above).
- Localized renditions, size classes and the appearance variants other than light are not chosen; the trait collection's size
  class is not used.
- Multi-size and icon sets are not chosen by size.
- Data sets are in the car only from iOS 12 on in the fixture; the iOS 7 and 9 fixtures keep them loose.
- The device run and the A5 measurements (open time, decode time, mapped memory) are not made by this change.
