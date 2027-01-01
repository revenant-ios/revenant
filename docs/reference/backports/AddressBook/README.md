# AddressBook composite names and alternate birthday on iOS 6

The iOS 6.1.3 AddressBook image has the global `ABPersonGetCompositeNameFormat` but not the record forms, and it has none of the
alternate birthday constants that iOS 8 added. The backport is `frameworks/Backports/src/Contacts/RevenantABCompositeName.m`,
library `ContactsBackports`.

## Values and rules

Measured on the iOS Simulator (iOS 27.2) with unsaved person records; the macOS AddressBook framework has neither the record
functions nor the constants, so the simulator is the only oracle.

- `kABPersonAlternateBirthdayProperty` is `49`. The keys are `calendarIdentifier`, `era`, `year`, `month`, `isLeapMonth` and `day`.
- `ABPersonGetCompositeNameFormatForRecord` answers `kABPersonCompositeNameFormatLastNameFirst` (1) when the record has at least
  one name and every name present (first, last) starts with a CJK character (Hangul, Kana, Han, CJK punctuation block); otherwise
  `FirstNameFirst` (0). Cases measured: Chinese, Korean and Kana names (both present, or one present), CJK first with Latin last
  (0), Latin first with CJK last (0), organisation only (0), empty record (0).
- `ABPersonCopyCompositeNameDelimiterForRecord` answers the empty string for the last-name-first case and a space otherwise.

The CJK blocks in the source are this backport's. The simulator showed these cases; it was not checked against every character.

## Checked

`frameworks/Backports/tests/AddressBook/composite_main.m` runs 17 lines: the constants and 15 records. The simulator's framework and
the backport built for the simulator print the same 17 lines (`expected_simulator.txt` is the framework's output). The host has no
test for this group: the macOS AddressBook headers lack the iOS names the source uses.

## Not built

- The alternate birthday property and keys are constants only; no birthday record is read or written by the backport.
- The iOS 6 AddressBook records are used as they are; the composite name of a record is the system's.
