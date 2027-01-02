# CKRecord in Swift

`frameworks/Backports/src/CloudKit/CKRecord.swift` is the Swift part of the CloudKit records. The module `CloudKit` exports the
Objective-C declarations of the SDK as well, and `libCloudKitBackports.dylib` defines the classes that the records need on iOS 6.

| Declaration | Carried |
| --- | --- |
| `CKRecord` | `init(recordType:recordID:)`, `init(recordType:zoneID:)`, `recordType`, `object(forKey:)`, `setObject(_:forKey:)`, the subscripts, `allKeys()`, `changedKeys()`, iteration, `SystemType`, `SystemFieldKey`, `Reference.Action` |
| `CKRecord.ID`, `CKRecordZone.ID` | the initialisers with their default arguments, `default`, `defaultZoneName` |
| `CKRecordValueProtocol` | the protocol and the Swift and Foundation types that adopt it |
| `CKRecordKeyValueSetting` | the typed subscripts, also for `encryptedValues` |
| `CKQuery` | `init(recordType:predicate:)`, `recordType` |
| `CKRecord`, `CKAsset`, `CKQuery`, `CKRecordKeyValueIterator` | `Sendable`, as Apple declares it |

Not carried: Apple's Swift declarations on the operations, on `CKDatabase` and `CKContainer`, on subscriptions, shares and
`CKSyncEngine`. Their Objective-C declarations are visible. Every difference the digester reports is listed with its reason in
`frameworks/Backports/tests/CloudKit/api-gaps.txt`, which `tests/toolchain/cloudkit_test.lua` checks.

`CKRecord` adopts `CKRecordKeyValueSetting` in a class extension in `CKRecords8.m`, not in a category. A category that only adopts a
protocol is not emitted by the lowered `libCloudKitBackports.dylib` (it has no `__objc_catlist` entry), so on iOS 6.1.3
`conformsToProtocol:` answered NO for the record while the protocol and its subscripts existed. The class extension is merged into the
class at compile time, and `protocol_ck_key_value_setting` passes on the iOS 6.1.3 emulator.

## The behaviour of the classes

The classes are compared with the macOS CloudKit framework by one program, `frameworks/Backports/tests/runtime/cases/cloudkit_record.m`.
`cloudkit_record_oracle_test.lua` compiles it against macOS CloudKit and fails on any answer that differs from the expectation;
the runtime case `cloudkit_record` runs the same expectations on iOS 6.1.3.

- Identifiers. `CKRecordID` and `CKRecordZoneID` compare by value; an empty record name, a nil name, a nil owner or a nil zone
  raise the exception Apple raises. `CKRecordZone` compares by identity, and `copy` returns a new zone.
- References compare by record ID and action. `CKAsset` compares by identity and has no `copyWithZone:`, so `copy` raises the
  same unrecognised-selector exception.
- Records compare by identity, as on macOS. `copy` returns a new record with the same fields, changed keys, encrypted values and
  parent. `allTokens` is nil.
- Values. A value must conform to `CKRecordValue`: strings, numbers, dates, data, references, assets, locations and arrays of
  them. Any other object raises `NSInvalidArgumentException` with `Objects of class X cannot be set on CKRecordValueStore`
  (`CKEncryptedRecordValueStore` for encrypted values). An array must have members of one class, may not contain arrays, and
  its members must conform, except `NSNull`, which macOS accepts inside an array. A refused value or key does not change
  `changedKeys`.
- Keys. A key starts with a letter or an underscore and continues with letters, digits, underscores or `$`.
- A record keeps a nil-valued key in `changedKeys` and drops it from `allKeys`.
- `encryptedValues` is a separate store, not the record: its keys appear in the record's `allKeys` and `changedKeys`, but the
  record's subscript does not return them.
- Parent references. `setParentReferenceFromRecordID:` raises `NSInternalInconsistencyException` for a record in another zone,
  and stores a reference with `CKReferenceActionNone`. The parent is not a field. It survives `copy`, the archive, and the
  system fields.
- Archives. A record archives its system fields, parent, fields, encrypted values and changed keys. The system-fields archive
  decodes through `initWithCoder:` to the record type, record ID and parent, with no fields.
- Descriptions follow macOS's format, with the address of the object: for example
  `<CKRecord: 0x…; recordType=Note, recordID=R:(_defaultZone:__defaultOwner__)>`.

## Without an account

The backport does not talk to the cloudd daemon. CloudKit's public web service needs the app's own server-to-server key, and
the backport does not create one. The answers follow from that:

- `accountStatusWithCompletionHandler:` answers `CKAccountStatusAvailable` only when an account's user record ID is known, and
  `CKAccountStatusNoAccount` otherwise, with no error.
- `fetchUserRecordIDWithCompletionHandler:` answers the known ID, or `CKErrorNotAuthenticated` ("Not authenticated") with no record.
  No fixed identity is returned.
- Operations that need the server (save, fetch, zone and subscription changes) answer `CKErrorNotAuthenticated` when the app
  has no key for its container, including the empty save and zone save, which still check the key before they finish.
  The key is read from the app's bundle, never invented.

The runtime case `cloudkit_no_account` checks these answers on iOS 6.1.3. It has no macOS oracle, because a macOS run would contact
the iCloud account of the machine.

## Requests of the record operations

The save and delete requests follow the `records/modify` page of the CloudKit Web Services Reference
(https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/ModifyRecords.html),
and the value types follow its Types and Dictionaries page
(https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/Types.html).

- The body has `operations`, one `zoneID` at the top level, and `atomic` (default true). A request takes one zone; records in
  several zones fail with `CKErrorInvalidArguments`.
- An operation is `{operationType, record}`. `CKRecordSaveIfServerRecordUnchanged` sends `create` for a record without a change
  tag and `update` with the tag otherwise; `CKRecordSaveChangedKeys` and `CKRecordSaveAllKeys` send `forceUpdate`, also for a new
  record. An update carries the changed fields, `CKRecordSaveAllKeys` carries all of them, and a removed field is sent as null. A deletion is `forceDelete` with `record: {recordName}`.
- A field is `{value: …}`. A date is a number of milliseconds since 1970; a location, a reference and a list are the dictionaries
  and arrays of the Types page. A fetched record reads the `value` of each field.
- The answer has `records`, one result per operation; each result is read as a record dictionary.
- Encrypted values are not sent: the Web Services Reference documents no encrypted field type, so a record with encrypted values
  fails with `CKErrorInvalidArguments` inside `CKErrorPartialFailure`, keyed by its record ID. Nothing is sent for the request
  and no value is sent as plaintext.
- A parent or share reference is not sent, for the same reason: the page documents no parent key in a record, so a record with
  one fails the same way.
- A fetched record has no changed keys, as on macOS.

Not checked against the reference, for separate issues: `zones/modify`, `subscriptions/modify`, `records/lookup`, `records/query`,
`changes/*`, the asset upload steps (an asset is sent as a checksum and size with an empty wrapping key, without the upload step the page describes), and the `clientChangeToken`
of the modify operation, which the modify page does not list and is no longer sent.

## Known differences

- The Foundation class names in messages are the ones of the running system (`__NSDictionaryI` on iOS 6, `NSConstantDictionary`
  on macOS); the checks test the message by its suffix.
- The order of `allKeys()` and `changedKeys()` is not defined, on macOS or here; the checks compare them as sets.
- A decoded asset's description on macOS shows `uploadRank=0`; the backport keeps the UUID and path only.
- The digester lists `CKRecordZone.ID.default`, `defaultZoneName` and `init(zoneName:ownerName:)` as removed, while the client
  sample in `frameworks/Backports/tests/CloudKit/client.swift` uses them and typechecks against both modules.

## Checks

- `cloudkit_record_oracle_test.lua` (`backports/cloudkit_record`): the runtime case, compiled for macOS, equal to macOS CloudKit.
- `cloudkit_request_bodies_test.lua` (`backports/cloudkit_request_bodies`): the CloudKit sources compiled for macOS, with the request
  bodies of the record operations, the refusals, the fetched change state and the zone archive.
- `cloudkit_record` and `cloudkit_no_account` (`backports_runtime`): the same expectations on iOS 6.1.3, and the no-account answers.
- `cloudkit_record_value` (`backports_runtime`): the conformances of the Foundation classes, `CLLocation`, `CKReference` and
  `CKAsset` to `CKRecordValue`.
- `revenant_toolchain_light/cloudkit_test`: the Swift overlay against the digester and the client sample.
- `swift_backports_tests/frameworkoverlay`: the module and `frameworks/Backports/tests/CloudKit/overlay.swift` for armv7 at iOS 6.0.
