# What the port gives SwiftData

The package sits on the release's own Core Data, so this page records what that substrate has, what the port does not have, and the
constraints the build imposes. The toolchain is `revenant@swift 6.4.0`; the runtime is `revenant@swift-runtime 6.4.0`, plain, without the
backports overlay (see `docs/explanation/backports-loading.md`).

## Macro plugins can be built on this toolchain

The toolchain's `lib/swift/host/plugins` carries `libSwiftMacros.dylib` and `libObservationMacros.dylib`, and `lib/swift/host` carries a host
module for each of the SwiftSyntax family (`SwiftSyntax`, `SwiftSyntaxBuilder`, `SwiftSyntaxMacros`, `SwiftParser` and the rest).

`toolchain:packages/s/swift/xmake.lua` turns on `SWIFT_BUILD_SWIFT_SYNTAX`; `packages/s/swift-runtime/xmake.lua` hands the plugin directory to a port
as `SWIFT_PLUGIN_PATH`; and `toolchain:rules/swift/xmake.lua` passes each dependency's `REVENANT_SWIFT_PLUGINS` folders to every port
compile, a plugin program as `-load-plugin-executable` and a folder of plugin libraries as `-plugin-path`, beside the `REVENANT_SWIFT_MODULES` it already reads. So `@Model`, `@Attribute`, `@Relationship`, `@Transient`,
`@Unique`, `@Index` and `@ModelActor` can be implemented. The host plugin is `revenant@swift-data-macros`
(`packages/s/swift-data-macros`), built with CMake against `revenant@swift-syntax`, as `revenant@foundation-macros` is.

## `Foundation.Predicate` and `Foundation.SortDescriptor`

The port's `Foundation` module carries `Predicate`, `Expression`, `SortDescriptor`, `KeyPathComparator` and `SortComparator`, compiled
from swift-foundation's own sources into the overlay (`docs/reference/swift-runtime/README.md`). They are the types a program names, so
SwiftData uses `Foundation` and not swift-foundation's separate `FoundationEssentials` library, whose `Date` and `UUID` are other types.

A `Predicate` is not translated into an `NSPredicate`: that conversion reads private headers of Apple's Foundation and is not in the open
sources. A fetch whose descriptor carries a predicate filters in memory with `Predicate.evaluate(_:)`, as
`DataStoreError.preferInMemoryFilter` documents.

## What Core Data carries at 6.1.3

The following names typecheck from Swift against the backports-built runtime at `armv7-apple-ios6.1.3`, so they are callable at that release:
`NSPersistentStoreDescription`, `NSPersistentCloudKitContainer`, `NSPersistentCloudKitContainerOptions(containerIdentifier:)`,
`NSPersistentHistoryChangeRequest.fetchHistory(after:)`, `NSPersistentHistoryChange`, `NSPersistentHistoryTransaction`,
`NSManagedObjectContext.transactionAuthor`, `-[NSManagedObjectContext executeRequest:error:]`, `NSBatchDeleteRequest`,
`NSFetchIndexDescription`, `NSEntityDescription.indexes`, `NSAttributeDescription.valueTransformerName`,
`NSAttributeDescription.attributeValueClassName`, `allowsExternalBinaryDataStorage`, `NSManagedObjectID.uriRepresentation`,
`NSManagedObjectID.isTemporaryID` and `undoManager`.

`NSManagedObjectContext`'s `insertedObjects`, `updatedObjects`, `deletedObjects` and `registeredObjects` are declared with no availability of
their own, inside a class available from iOS 3.0. `ModelContext.insertedModelsArray` is built on `insertedObjects`.

Three names are not carried by the registry, because the release does not support them:

| name | availability mark in the SDK header | status in the registry |
| --- | --- | --- |
| `NSEntityDescription.uniquenessConstraints` | `macosx(10.11), ios(9.0)` | absent |
| `NSPersistentStoreDescription.cloudKitContainerOptions` | `macosx(10.15), ios(13.0)` | inert |
| `NSPersistentCloudKitContainerOptions.databaseScope` | `macosx(11.0), ios(14.0)` | absent |

A uniqueness constraint that the store of iOS 6 cannot enforce would let in the duplicates the model forbids, and no release this port runs
on has CloudKit, so there is no database for a scope to name. The gap is at a seam: `Schema.Unique` keeps its constraints in the schema,
`ModelContext.save` enforces them, and `ModelConfiguration.cloudKitDatabase` decides the store's kind and is readable, but the mirroring it
asks for is not available.

## `NSUUIDAttributeType` is iOS 11

`NSAttributeDescription.h` of SDK 26.2 declares `NSUUIDAttributeType` with `ios(11.0)`, and no file of the registry carries it. The type-preserving
answer at 6.1.3 is `NSTransformableAttributeType` (`ios(3.0)`) with a value transformer, which is what
`Schema.Attribute.Option.transformable(by:)` is for.

## A Swift module cannot be built for the 4.3 band

Typechecking one file against the runtime builds and deployment targets gives:

- deployment 4.3 fails with both runtime builds: the `Swift` module of the runtime has a minimum deployment target of iOS 6.0 in one build and 6.1.3 in the other;
- deployment 6.0 passes with the build whose floor is 6.0 and fails with the build whose floor is 6.1.3;
- deployment 6.1.3 passes with the build whose floor is 6.1.3.

The floor is a property of the runtime and of the Core Data backports under it: the backports' Core Data registry entries have
`"minimum": "6.0"`, so there is no Core Data backport for a band below 6.0. A module that imports Core Data, which is all of SwiftData, exists
for the 6.0 and 6.1.3 bands and not for 4.3. Moving that floor is the Core Data band's decision.

## The headers follow the SDK of the build

A build that imports the SDK reads its headers through a VFS overlay, which names the SDK's files by path. The toolchain writes that overlay
into the project's own `build/generated/backports/`, from the SDK the same configure resolved, and writes it again when the path of the SDK,
its contents or the list of lowered names changes (`modules/revenant/apple/lowered.lua` in the toolchain). No package ships an overlay, so
the module cannot be compiled against headers lowered for another SDK, and `swift-data` has nothing to compare in a test of its own.

## The model executor

`DefaultSerialModelExecutor` enqueues a job with

```swift
let unowned = UnownedJob(job)
let serial = self.asUnownedSerialExecutor()
context.perform { unowned.runSynchronously(on: serial) }
```

`UnownedJob(job)` is the standard library's form of a job that can be captured by an escaping closure. An `ExecutorJob` is noncopyable and
`~Escapable`, so `context.perform { job.runSynchronously(on:) }` is rejected at SILGen with "noncopyable 'job' cannot be consumed when
captured by an escaping closure". A typecheck does not diagnose that, while the compile does, so the compile is the check that matters.

The job runs on `context.perform`, not on a `DispatchQueue` of the executor's own, because the context's queue is what serialises the actor's
work against the context's own operations. A second queue would let a job read a row while the context saves it. The release has no way to
ask an `NSManagedObjectContext` for its queue: `perform` and `performAndWait` are the whole of it.

Apple's executor is declared over the same `ModelContext`, and the interface does not show which queue it uses. This port uses the context's.
A job therefore runs off the caller's thread, and a job that touches the context's rows runs on the queue the context saves on.

Not established: that a job runs on the context's queue in practice. The compile shows the code is well formed; a probe would need an actor
that uses this executor and a way to read the thread back. No test in the tree runs a job on the 6.1.3 emulator. A job on the wrong queue would
show as a Core Data concurrency violation or a hang.

## `DefaultHistoryTransaction` is a public name of Apple's

The host's SwiftData declares `DefaultHistoryTransaction`, and `ModelContext.fetchHistory` answers `[SwiftData.DefaultHistoryTransaction]`
(checked in the macOS SDK's `SwiftData` interface). The port declares the same name with its own members, over Core Data's
`NSPersistentHistoryTransaction` rather than over Apple's store. A program that imports both would see two definitions.

The transaction's identity here is the release's `NSPersistentHistoryTransaction.transactionNumber`, the store identifier is its `storeID`, and
a token is that number per store. A program that only goes through this port's `ModelContext` cannot tell the two apart; one that mixed the
two would see the difference.

The oracle for the history family uses the bare name on purpose: it resolves to whichever module is in scope, so one source can be both Apple's
program and the port's.
