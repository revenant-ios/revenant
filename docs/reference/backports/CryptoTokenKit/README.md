# CryptoTokenKit on iOS 6

CryptoTokenKitBackports supplies the parts of CryptoTokenKit that are data, not devices: the TLV records and the ATR parser.
Their source is `frameworks/Backports/src/CryptoTokenKit/CryptoTokenKit10.m`. The constant `TKErrorDomain` is exported with
the value recorded from macOS.

## Implemented

- `TKTLVRecord` (its base class raises on `recordFromData:` and `sequenceOfRecordsFromData:`, as macOS does),
  `TKBERTLVRecord`, `TKSimpleTLVRecord` and `TKCompactTLVRecord`: parsing one record or a sequence, encoding a record from a
  tag and value or from a constructed record list, and `dataForTag:`.
- `TKSmartCardATR` and `TKSmartCardATRInterfaceGroup`: the answer to reset, its protocols, interface groups, historical
  bytes and compact historical records, from bytes or from a source block.

The rules below are the ones the macOS framework follows. The host test runs the same program against the macOS framework and
the backport, and 261 lines agree.

- BER tags: a multi-byte tag continues while the high bit is set. A length in the long form may use one octet (any value)
  or two (a value of at least 256); indefinite length and three or more octets are refused.
- `recordFromData:` reads the first record and accepts only zero bytes after it. A sequence refuses a zero tag byte.
- Simple TLV: tag 0x00 and 0xFF, and length 0xFF, are refused. Compact TLV: the tag is the high nibble, and a zero byte is an
  empty record in a sequence.
- ATR: the first byte is TS, the second T0. Interface group k takes its bytes from the presence bits of the previous TD byte,
  and its protocol is that TD's low nibble. Index 0 of `interfaceGroupAtIndex:` raises `NSRangeException`. The protocols are
  listed from the last group to the first, and a card with no TD byte reports protocol 1. A protocol other than T=0 needs one
  more byte after the historical bytes (the check byte); its value is not verified. `historicalRecords` is nil unless the first
  historical byte is 0x80.

## Not built

- The reader, slot, token and token-watcher classes (`TKSmartCard`, the slot classes, `TKToken`, `TKTokenWatcher` and the
  rest). They talk to smart-card readers and the token daemon, and iOS 6 has neither; their answers on a device without a
  reader are not measured here. They stay as the generated proxies.

## Checked on the emulator

Runtime case `cryptotokenkit_tlv_atr` runs the same 261 lines on the iOS 6.1.3 emulator and compares them with the macOS
lines; its negative control flips the comparison and must fail.
