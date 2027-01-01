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
- The host inputs exclude `soun` with `paac`. The iOS Simulator (iOS 27.2) decides: its framework answers `MPEG-4 AAC` for
  `soun` `paac` and for `soun` `aac ` (with a trailing space), while the `sounpaac` key of the same table says `AAC (protected)`
  and there is no `sounaac ` key. The backport reads the table, so on iOS it answers `AAC (protected)` for `paac` and `aac ` for
  `aac `, where Apple answers `MPEG-4 AAC` for both.
  The framework's answer is not a rule about protected types. Measured on the simulator: `vide` `pavc` gives `pavc`, `soun`
  `drms` gives `drms`, `soun` `enca` gives `enca`, `soun` `mp4a` gives `mp4a`, and `vide` `avc1` gives `H.264` from the table.
  The only other answer for an AAC code is `MPEG-4 AAC`, which the iOS 6.1.3 and 27.2 tables do not contain; the string is in the
  dyld shared cache, so the framework has an AAC alias in code. No rule that fits the measured answers is known, so the backport
  does not special-case these codes. This is an open difference.
- On the simulator, the backport and the framework agree on the 190 inputs of the host test (which exclude `paac`).
- The gateway checks (`xmake test -P . 'backports_packages/*' 'gateway*/*'`) pass with `MediaToolbox` in the iOS 6 list.

## Limits

- The answers are localized: on a device they follow the user's language, as the framework's own table does. The host test runs
  with the macOS locale.
- The names on a device have not been compared with the iOS Simulator; the simulator is not used for this group.
