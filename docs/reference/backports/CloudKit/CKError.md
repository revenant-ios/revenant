# CKError

The compiler makes `CKError` and `CKError.Code` from `CKErrorCode` of the SDK header, whose API notes name `CKErrorDomain` as its error
domain. `frameworks/Backports/src/CloudKit/CKError.swift` adds the members Apple's Swift part declares: `partialErrorsByItemID`,
`retryAfterSeconds`, `serverRecord`, `clientRecord` and `ancestorRecord`.

The file is built into the `swiftCloudKit` overlay in `frameworks/Backports/src/Swift/xmake.lua`, which `revenant@cloudkit` links.

## Checks

`swift_backports_tests/frameworkoverlay` compiles the module for armv7 at iOS 6.0 and typechecks
`frameworks/Backports/tests/CloudKit/overlay.swift` against it.
