# CKRecord in Swift

`frameworks/Backports/src/CloudKit/CKRecord.swift` is the Swift part of the CloudKit records. The module `CloudKit` exports the
Objective-C declarations of the SDK as well, and `libCloudKitBackports.dylib` defines the classes.

| Declaration | Carried |
| --- | --- |
| `CKRecord` | `init(recordType:recordID:)`, `init(recordType:zoneID:)`, `recordType`, `object(forKey:)`, `setObject(_:forKey:)`, the subscripts, `allKeys()`, `changedKeys()`, iteration, `SystemType`, `SystemFieldKey` |
| `CKRecord.ID`, `CKRecordZone.ID` | the initialisers with their default arguments, `default`, `defaultZoneName` |
| `CKRecordValueProtocol` | the protocol and the Swift and Foundation types that adopt it |
| `CKRecordKeyValueSetting` | the typed subscripts, also for `encryptedValues` |
| `CKQuery` | `init(recordType:predicate:)`, `recordType` |

Not carried: Apple's Swift declarations on the operations, on `CKDatabase` and `CKContainer`, on subscriptions, shares and
`CKSyncEngine`. Their Objective-C declarations are visible.

`encryptedValues` returns the record itself, so its values are not encrypted apart from the others.

## Values

A value set from Swift is bridged to its Foundation class and stored if that class conforms to `CKRecordValue`.
`frameworks/Backports/src/CloudKit/CKRecordValue8.m` gives `NSString`, `NSNumber`, `NSArray`, `NSDate`, `NSData`, `CLLocation`,
`CKReference` and `CKAsset` that conformance, which the SDK header declares and iOS 6 does not have.

## Checks

- `swift_backports_tests/frameworkoverlay`: the module and `frameworks/Backports/tests/CloudKit/overlay.swift` for armv7 at iOS 6.0.
- `cloudkit_record_value`: the conformances, in the runtime test app.
