# ImageIO image metadata on iOS 6

ImageIOBackports supplies the `CGImageMetadata` API that iOS 6 lacks: the tag tree, its paths, the XMP packet that it
reads and writes, and the bridge from the EXIF, TIFF, GPS and IPTC dictionaries. A metadata object is a Core Foundation
object, as on macOS. Its source is `frameworks/Backports/src/Graphics/ImageIOMetadata7.m` (tags, paths, the bridge),
`ImageIOMetadataXMP7.m` (the packet) and `ImageIOMetadataBridge7.h` (the bridge table).

## Implemented

- `CGImageMetadataGetTypeID`, `CGImageMetadataCreateMutable`, `CGImageMetadataCreateMutableCopy`,
  `CGImageMetadataTagGetTypeID`, `CGImageMetadataTagCreate`, `CGImageMetadataTagCopyNamespace`, `...CopyPrefix`,
  `...CopyName`, `...CopyValue`, `...GetType`, `...CopyQualifiers`, `CGImageMetadataCopyTags`,
  `CGImageMetadataCopyTagWithPath`, `CGImageMetadataCopyStringValueWithPath`,
  `CGImageMetadataRegisterNamespaceForPrefix`, `CGImageMetadataSetTagWithPath`, `CGImageMetadataSetValueWithPath`,
  `CGImageMetadataRemoveTagWithPath`, `CGImageMetadataEnumerateTagsUsingBlock`,
  `CGImageMetadataCopyTagMatchingImageProperty`, `CGImageMetadataSetValueMatchingImageProperty`,
  `CGImageMetadataCreateXMPData` and `CGImageMetadataCreateFromXMPData`.
- The constant `kCFErrorDomainCGImageMetadata`; the namespace and prefix constants come from the generated values.
- Paths: `prefix:name`, struct fields with `.`, array items with `[index]` (0-based), alternate items with `[language]`.
  A parent tag makes the path relative to it. A `?qualifier` is read; it is not written.
- Writes: a string, number (`%f` for a float, decimal otherwise) or Boolean (`True`/`False`) becomes a string tag; an array
  becomes an ordered array; a dictionary becomes a structure. A missing intermediate tag is created with the type its
  next step needs. An index equal to the count appends; a larger index fails.
- The namespace registry starts with the XMP namespaces of ImageIO (exif, aux, exifEX, dc, Iptc4xmpCore, Iptc4xmpExt,
  photoshop, tiff, xmp, xmpRights). Registering a prefix that another URI uses replaces that URI's prefix; registering a
  second prefix for a URI returns false with error 4 (`PrefixConflict`), as on macOS.
- The XMP packet: the `x:xmpmeta` wrapper with one `rdf:Description`, the namespaces it uses, structures as
  `rdf:parseType="Resource"`, `rdf:Seq`, `rdf:Bag`, `rdf:Alt` with `xml:lang`, and `&`, `<`, `>` escaped in text.
- The parser (`NSXMLParser`, namespaces processed): the `x:xmpmeta` root, property elements, attribute-form properties,
  containers, structures, text with `xml:lang`, unknown namespaces (registered with the document's prefix), and an
  xpacket wrapper. It adds `iio:hasXMP`, as macOS does, and the packet does not contain that tag when it is written.
- The bridge: 346 EXIF, TIFF, GPS and IPTC property keys map to their XMP tags. `CGImageMetadataSetValueMatchingImageProperty`
  and `CGImageMetadataCopyTagMatchingImageProperty` return failure and nil for a key outside the table, as macOS does.
- Renames of legacy names, measured on macOS: `tiff:Software`, `tiff:DateTime`, `tiff:Copyright`, `tiff:Artist`,
  `tiff:ImageDescription` and `exif:DateTimeDigitized` are written under their XMP names (`xmp:CreatorTool`,
  `xmp:ModifyDate`, `dc:rights`, `dc:creator` as a sequence, `dc:description` as an alternate with `x-default`,
  `xmp:CreateDate`); the parser renames the same names and also `exif:DateTimeOriginal` (to `photoshop:DateCreated`)
  and `exif:UserComment` (to an alternate with `x-default`).

## Checked against macOS

`frameworks/Backports/tests/imageio_metadata_test.lua` builds `tests/Graphics/imageio_metadata_main.m` twice on the host:
against the macOS ImageIO framework (the oracle) and against the sources with `REVENANT_GATEWAY` set. The program prints
600 lines: the writes and reads of a scripted sequence, the enumerations (sorted, since macOS does not order them the same
way), the registration errors, the parse of an XMP document, the round trip, and one line for each of the 383 property
keys of the four dictionaries (set result, the tag it reads back, and every path it creates). The two outputs are
compared line by line. The exact bytes of a one-tag packet are compared as well.

## Differences from macOS

- Element order. macOS orders the tags of an enumeration and the elements of a packet by a hash; the backport keeps
  insertion order. Both are valid; the test compares them sorted.
- `CGImageMetadataCopyStringValueWithPath` on an alternate returns its first element in insertion order, not the element
  with `x-default`. The header says `x-default`; macOS returns the first element, so the backport does the same.
- A single-quoted namespace declaration (`xmlns:x='...'`) makes macOS fail to parse the packet. The backport's parser is
  the standard one and accepts it.
- `CGImageMetadataRemoveTagWithPath` on a structure field or an array item crashes macOS ImageIO. The backport removes
  the item. The test does not call it on those paths.
- A value of an unsupported type (NSDate, NSData) returns true on macOS and stores an invalid placeholder that a later
  write to the same path does not replace. The backport stores nothing and returns true. A nested dictionary, or a
  Boolean inside a structure, is kept by macOS as an invalid tag that is not serialized; the backport drops it. A number
  inside a structure is not measured.
- A structure that is replaced by a dictionary, or an array that is replaced by an array, leaves invalid children on macOS
  (the children read as invalid tags and the items as raw values). The backport writes the new children.
- A scalar written over an array drops its items and keeps the array's type; macOS reads the empty array as nil, as the
  backport does. A scalar written over a structure becomes its string value. The XMP packet of that structure is not
  compared.
- `CGImageMetadataTagCreate` with an empty name returns NULL; macOS creates the tag. A custom namespace without a prefix
  returns NULL; macOS creates the tag with a prefix it chooses. The documentation requires a name and a prefix.
- A parsed `tiff:Copyright` written again is an alternate on macOS (macOS keeps a schema type for a parsed tag that the
  public API does not report). The backport writes the string.
- The parser keeps the first top-level element for a name, as macOS does.

## Not implemented

- `CGImageDestinationAddImageAndMetadata` and `CGImageDestinationCopyImageSource`. iOS 6's destination writes the
  properties that it is given and no XMP: an XMP-only tag could not be written, and a bridged EXIF value must be
  written with the type ImageIO expects for its key (a number for a rational, a string for an ASCII tag). Those types
  are not measured for iOS 6 on a device, so the functions are left out rather than approximated.
- The other ImageIO functions outside this change (`CGImageSourceGetPrimaryImageIndex`,
  `CGImageSourceCopyAuxiliaryDataInfoAtIndex`, `CGImageDestinationAddAuxiliaryDataInfo`, `CGImageSourceSetAllowableTypes`):
  their formats (HEIF, auxiliary images) are not in iOS 6.

## Only a device can check

- The parse of a real photo's XMP packet (the file's own packet with its xpacket and padding) on iOS 6, which the host
  does not have.
- `NSXMLParser` on iOS 6 with namespace processing: the host runs the same Foundation class, but iOS 6's copy is not measured.
- The bridge table and the renames are measured on macOS. The iOS 6 framework has no such table to compare against, so
  the values are macOS's, as the constant values are.
