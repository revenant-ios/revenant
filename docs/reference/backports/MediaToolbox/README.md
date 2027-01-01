# MediaToolbox names on iOS 6

The iOS 6.1.3 MediaToolbox image does not export `MTCopyLocalizedNameForMediaType` and `MTCopyLocalizedNameForMediaSubType`
(the gap report lists both), although the SDK declares them for iOS 6.0. The backport is in
`frameworks/Backports/src/MediaToolbox/RevenantMediaToolboxNames.m`, library `MediaToolboxBackports`.

## Where the names come from

The names are not written into the backport. The iOS 6.1.3 framework carries them in its own resources:
`MediaToolbox.framework/<lang>.lproj/MediaAndSubtypes.strings`, keyed by FourCC. The functions read that table through
`NSBundle` of `/System/Library/Frameworks/MediaToolbox.framework`, so each answer is the one the device's localization gives.

## Key rule

Measured on macOS with `frameworks/Backports/tests/MediaToolbox/names_main.m`:

- A code with no NUL byte is looked up as its four characters (MacRoman). A subtype is looked up as the type's four characters
  followed by the subtype's, such as `vide` `avc1`, giving `H.264`. When no key exists, the answer is the subtype's four characters
  (`zzzz` gives `zzzz`; `vide` `5551` gives `Uncompressed 16-bit RGB 5551 (Little Endian)` because its key exists).
- A code with a NUL byte (a numeric code such as `0x00000010`) is looked up by its decimal value (`vide16` gives
  `Uncompressed 16-bit RGB 555 (Big Endian)`). When that key is missing, a type answers the empty string, and a subtype answers the
  type's name (`vide` `0x00000031` gives `Video`).
- A zero code answers NULL. A zero type also answers NULL for a subtype.

## Checked

- `frameworks/Backports/tests/mediatoolbox_names_test.lua` runs the same 190 calls on the macOS framework and on the backport, and
  the output agrees line for line. The inputs are the four-character types and the type-and-subtype keys of the iOS 6.1.3 English
  table, plus numeric and non-printable codes.
- The inputs exclude `soun` with `paac`. The iOS 6.1.3 table gives `MPEG-4 AAC` for `sounpaac`, and macOS's function answers
  `MPEG-4 AAC` too, but the macOS framework's own `MediaAndSubtypes` bundle table gives `AAC (protected)` for that key, so a host
  run cannot tell which one the backport should read. On the device the backport reads the iOS 6 table, which gives `MPEG-4 AAC`;
  this has not been run on a device.
- The gateway checks (`xmake test -P . 'backports_packages/*' 'gateway*/*'`) pass with `MediaToolbox` in the iOS 6 list.

## Limits

- The answers are localized: on a device they follow the user's language, as the framework's own table does. The host test runs
  with the macOS locale.
- The names on a device have not been compared with the iOS Simulator; the simulator is not used for this group.
