# UIKit: Assets.car on iOS 6

An application built for iOS 7 or later keeps its images, named colours and data sets in `Assets.car`. iOS 6 has no CoreUI, so
the backports read the file themselves. The reader is `RevenantAssetCatalog` in `frameworks/Backports/src/UIKit/`, shared by
data sets (`NSDataAsset`), colours (`UIColor colorNamed:`) and images (`UIImage imageNamed:` and its variants). A loose file that
iOS 6 finds by itself is still preferred, so an application without a car behaves as before.

## The file

`RevenantAssetCatalog` maps the file (`NSDataReadingMappedIfSafe`) and never copies it. Every read is bounds-checked: a
damaged or truncated file yields nothing, and the decoders refuse what they cannot check. At open it reads the BOM block table
and the variables, the key format and the facet keys (one index of names to identifiers), and it groups the renditions by
identifier on first use. A catalogue is cached per path, file number, modification date and size.

A rendition is chosen by its key. Each attribute of the key format is scored:

- idiom: the device's idiom exactly, else universal; other idioms are refused;
- scale: the device's scale, else the next larger, else smaller;
- appearance: light only (`UIAppearanceAny`, value 0); dark variants are not used;
- display gamut: sRGB, else Display P3 converted to sRGB (`colorNamed:` and images);
- horizontal and vertical size class, localization, subtype and any other attribute: zero only;
- the element and part of the name's facet must match the rendition's, except for a vector rendition, which carries its own part.

Layout filters narrow the choice: colours are layout 1009, vectors layout 9, data sets layout 1000.

## Entry points

- `+[NSDataAsset initWithName:bundle:]`: the data bytes and the type identifier.
- `+[UIColor colorNamed:]` and `colorNamed:inBundle:compatibleWithTraitCollection:`: a colour set is found before the loose
  file; the loose file is the fallback.
- `+[UIImage imageNamed:]` is exchanged at load with a category method that calls the original first, so the loose file wins and
  the car is the fallback. `imageNamed:inBundle:compatibleWithTraitCollection:` does the same for other bundles, and
  `imageNamed:inBundle:withConfiguration:` reaches the same code through the first.
- Images named in nibs are expected to reach `imageNamed:` and so see the car as well; this is not checked on a device yet (see the device check).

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
`KCBC` chunks with a row count. Every decoder writes premultiplied BGRA rows.

| Encoding | State |
| --- | --- |
| ARGB, GA8, GRAY, RGB555 uncompressed | implemented; no local catalogue or fixture exercises it |
| RLE | implemented; no local catalogue or fixture exercises it |
| ZIP | implemented through `compression_decode_buffer(COMPRESSION_ZLIB)`: raw deflate, zlib-wrapped, or gzip without extra fields; not exercised |
| LZFSE, and LZVN in `bvxn` blocks | implemented through the Apple block walk and `compression_decode_buffer(COMPRESSION_LZFSE)`; ARGB verified on local catalogues |
| raw LZVN, without Apple block framing | refused, logged once. The Compression backport decodes LZVN only inside LZFSE streams |
| palette (8) | verified: the fixture atlas and local catalogues |
| deepmap2 (11), 8 bit, methods raw, predictive, lossless and palette, and `KCBC` tile grids | implemented; ARGB verified on local catalogues; GA8 open (below) |
| legacy deepmap (10), 8 bit | implemented; a wrapper whose first word is not 1 is refused (a version 5 wrapper occurs in a fixture); raw-LZVN tiles refused; not verified |
| deepmap 16-bit (wide), ARGB16 (RGBW) | refused, logged once |
| JPEG, raw in a `DWAR` payload | verified: ImageIO decodes it as CoreUI does |
| JPEG with LZFSE alpha (5) | refused, logged once |
| HEIF and HEVC (9), blurred (6), ASTC (7), DXTC (12) | refused, logged once; iOS 6 has no decoder for them |
| packed image: internal link (layout 1003, `KLNI`) | verified: resolved by exact key into the atlas, then cropped |
| PDF vector (layout 9, `PDF ` payload) | drawn with CoreGraphics at the device scale (below) |

Internal links: the frame's Y is measured from the bottom of the atlas, as CoreUI measures it and as `ipsw`'s `cropReference`
states. A chunk's length is the row stride times its rows, so the last row's padding is inside the bound.

Scale comes from the rendition's scale (100, 200, 300). The EXIF orientation (resource 1006) is passed to `UIImage` as its
orientation. The template flag (bit 3 of the header flags) makes the image `UIImageRenderingModeAlwaysTemplate`.

Cap insets come from the slice resource (1001) when it has a centre slice that lies inside the image. Resizing is always
`UIImageResizingModeStretch`: the reader does not read a tile mode. Alignment insets are not in the car as this reader
reads it, and are not set.

## Vectors

The `PDF ` payload is DWAR-framed. `RevenantAssetCreateVectorImage` opens the page with `CGPDFDocument`, applies the page's
media box and rotation, and draws it into a premultiplied BGRA context of `ceil(size * scale)` pixels.

Against the raster actool made from the same PDF at 1x, 2x and 3x, the drawing differs by at most one 8-bit step.

## GA8: open

A gray image with alpha (`GA8 `) is stored as two bytes per pixel. In the raw encodings (uncompressed, RLE, ZIP, LZFSE, LZVN)
the first byte is the alpha and the second the gray, which matches CoreUI on local catalogues (1194 link renditions match, the
largest group); the code reads them that way.

Not resolved. On the same catalogues, about 470 GA8 link renditions and 6 deepmap2 GA8 renditions still differ from CoreUI, and
a deepmap2 GA8 differs whichever byte order it uses. A GA8 image from these catalogues can therefore be drawn wrongly. The
first step to fix it is the atlas frame of a mismatching link (`Icon_MyNotes` at 1x in Telegram), whose crop matches CoreUI's
crop at many positions of a flat region.

## Tests

- `frameworks/Backports/tests/UIKit/asset_catalog_test.m` (`UIKitBackports_asset_catalog_test`): compiles a fixture data set with
  `actool` at 12.0, compares the bytes with the file and with CoreUI, checks names that are missing or empty, and reads every
  truncation (bytes below 1024, then every 61st) and every byte flip of the car: no crash, no bytes past the file.
- `asset_color_test.m` (`UIKitBackports_asset_color_test`): compiles the colour fixture at 6.0, compares each variant (light,
  dark, P3 converted, gray, extended, iPhone and iPad) with CoreUI's colour converted to sRGB, within one 8-bit step, and refuses
  synthetic payloads that are truncated, empty, NaN, a system colour, the generic space or with the wrong count.
- `asset_image_test.m` (`UIKitBackports_asset_image_test`): compiles the image fixture at 12.0 and compares each rendition pixel
  for pixel with CoreUI's (Pattern at 1x and 2x, Photo, Template); checks the template flag; refuses Gray with a reason; compares
  the vector at 1x, 2x and 3x within one step; and reads damaged and truncated catalogues.

The fixtures are our own: `tests/UIKit/asset_catalog/Fixture.xcassets` and `tests/UIKit/asset_image/Fixture.xcassets`, with the
PNG, JPEG and PDF generated for the purpose. `xmake test -P .` needs `DEVELOPER_DIR` to name an Xcode with `actool`, because
`xcrun` must find it; the CoreUI oracle needs a Mac. Sanitizers (AddressSanitizer and UBSan) ran clean on the asset tests.

## Coverage on local catalogues (not committed)

Eleven application catalogues on the development Mac were read with the same decoders and compared with CoreUI, one rendition
per name and scale: ARGB renditions (links, palette, deepmap2, LZFSE, JPEG) all match; GA8 is the open item above; one HEIF
rendition is refused. No pixel of these catalogues is in the repository.

## Device check

Built, not run. `xmake f -P . -p iphoneos -a armv7` and `xmake build -P . UIKitBackports` produce `libUIKitBackports.dylib`
for armv7 with the new sources; `libCompressionBackports` exports `compression_decode_buffer`, which the dylib imports (weakly,
as the backports' other libraries are).

`frameworks/Backports/tests/device_probe/asset_catalog_probe_main.m` loads images at several names, colours and a data set, and
logs their sizes, scales, rendering modes, pixel checksums and components. It is syntax-checked against the iPhone SDK, not
linked, and not run. To run it, a catalogue that holds the colour, data and image fixtures must be compiled at 12.0, the probe
packaged as an application with that `Assets.car` in its bundle, and the log read on the phone. The packaging is not written.

The measurements on the A5 (time to open the catalogue, time to decode one image, memory of the map) are not made.

## What is open

- GA8 pixels (above).
- Raw LZVN, 16-bit deepmap, ARGB16, HEIF, JPEG with LZFSE alpha, blurred, ASTC and DXTC: refused.
- Legacy deepmap wrapper versions other than 1, and its raw-LZVN tiles.
- Cap insets and the resizing mode: the local Xcode writes no centre slice for the nine-part images tried, so the insets
  are not compared with CoreUI; the resizing mode is fixed to stretch.
- Alignment insets: not found in the car as read.
- Localized renditions, size classes and the appearance variants other than light are not chosen; the trait collection's
  size class is not used.
- The device check and the measurements.
