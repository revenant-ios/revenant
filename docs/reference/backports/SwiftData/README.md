# revenant@swift-data

The SwiftData module for the port's armv7 releases: a Swift module named `SwiftData`, built against the `revenant@swift-runtime` a
port carries, so a program writes `import SwiftData`.

The storage is the release's own Core Data (`NSPersistentContainer` and `NSPersistentStoreDescription` from iOS 6.0, the backports'
`NSPersistentHistory*`, `NSPersistentCloudKitContainer`, `NSBatchDeleteRequest` and `NSFetchIndexDescription` below them). This package is
the SwiftData API as a layer over it. What the substrate has and does not have is in `docs/reference/backports/SwiftData/Substrate.md`.
Read it first for one constraint: a Swift module cannot be built for the 4.3 band, because the runtime's `Swift` module has a floor of iOS
6.0.

## State of the package

- The SwiftData API rows of the corpus are declared, including `ModelContext.fetchHistory(_:)` and `ModelContext.deleteHistory(_:)` over
  the backports' `NSPersistentHistory*` and the `HistoryProviding` conformance of `DefaultStore`.
- The macros (`Model()`, `ModelActor()`, `Attribute`, `Relationship`, `Transient`, `#Unique`, `#Index`) are declared with the framework's own
  `@attached` roles and compile with no plugin, because `#externalMacro` is only resolved when a macro is used.
- The expansion is written in `frameworks/Backports/src/SwiftDataMacros` and built by `revenant@swift-data-macros`, a host package that
  `revenant@swift-data` names as a dependency. See "The macro plugin" below for what it supports.

## The macro plugin

`SwiftDataMacros` expands the following forms. Each expansion mirrors the shape of the macOS SDK's SwiftData expansion, read from
`swiftc -Xfrontend -dump-macro-expansions` on the Mac, so one source runs the same with either module.

| form | supported | not supported (reported as a compile error that names the form) |
| --- | --- | --- |
| `@Model` on a class, final or not | stored `var` properties, with or without an initial value, optional or not; `@Attribute`, `@Relationship`, `@Transient`; `#Unique` and `#Index` inside the class | a struct, enum or actor; a `let` property; `willSet` or `didSet` on a persisted property; `lazy` |
| `@Attribute(...)` | any arguments, passed to `Schema.Attribute` as written; `.transformable(by:)` selects the transformable accessors | on a computed property; outside a `@Model` class |
| `@Relationship(...)` | any arguments, passed to `Schema.Relationship` as written | on a computed property; outside a `@Model` class |
| `@Transient` | the property is not persisted | outside a `@Model` class |
| `#Unique<T>(...)`, `#Index<T>(...)` | the key paths as written | outside a `@Model` class |
| `@ModelActor` on an actor | `modelExecutor`, `modelContainer` and `init(modelContainer:)` | on a class or struct |

Known differences from Apple's expansion:

- The generated storage (`_name`, `_$backingData`, `_$observationRegistrar`) carries no `@Transient`, because a `@Transient` on a
  generated declaration would fail the "inside a `@Model` class" check, whose lexical context a nested expansion does not have. The effect is
  a warning, "stored property ... of 'Sendable'-conforming class is mutable", under the Swift 6 language mode, which the port's Swift 5 builds
  do not turn into an error. Apple's expansion has no such warning.
- `#Unique` and `#Index` are not wrapped in Apple's `#available` checks, because the port's schema has the two types on every release.
- The schema's constraint entries are named as Apple names them, `SwiftData.Schema.Index` and `SwiftData.Schema.Unique`, with
  `\SwiftData.Schema.encodingVersion` as the key path.

Checked on the host: the sample in `frameworks/Backports/tests/SwiftDataMacros` compiles with the plugin (`-load-plugin-executable`) against
the macOS SDK's SwiftData, with the port's own module built for the Mac, and with Apple's plugin and module. All three print the same lines.
The unsupported forms in `frameworks/Backports/tests/SwiftDataMacros/unsupported` are refused with the named message. The host suite
`swift_data_macros_test` (in `tests/toolchain`) runs these checks under `xmake test`.

## How a model is stored

- `PropertyTable` reads `schemaMetadata` once per model type and gives every key path its name, its stored form and, for a relationship, its
  destination. A `String`, number, `Bool`, `Date`, `Data` or `Decimal` is a Core Data attribute of that kind; a `UUID` and a `URL` are kept as
  their text; any other `Codable` value is a binary property list; `.transformable(by:)` uses the named value transformer.
- A schema holds the types it is given and every type their relationships reach. An inverse that no side names is found when exactly one
  relationship leads each way.
- `ModelStorage` keeps a model's values until the model is inserted, then hands them to its managed object. Setting one side of a relationship
  sets the other, before and after insertion, and relating a model to an inserted one inserts it.
- iOS 6 has no uniqueness constraints, so `save()` looks up the rows that hold the same unique values: an inserted model with a value already
  stored becomes that row and overwrites its attributes, as with Apple's SwiftData. The unique and indexed attributes are indexed in the store.
- `rollback()` leaves the models it removes outside the context, with their values.
- A context made on the main thread uses the main queue, any other a private queue. With `autosaveEnabled` the first one saves a second after a
  change and when the application leaves the foreground, and a model actor saves after each job.
- A `SchemaMigrationPlan` runs stage by stage from the version the file holds; each stage opens the store with its schema, and Core Data infers
  the mapping.
- A `SortDescriptor` over an attribute the store can order becomes an `NSSortDescriptor`; any other order, and every `#Predicate`, is applied
  in memory.

Not provided: a `DataStore` of the program's own (the container throws `DataStoreError.unsupportedFeature`), and the history of transactions,
which Core Data of iOS 6 does not record.

## Interface against Apple's

`tests/toolchain/swiftdata_test.lua` runs three checks. The digester compares the module with the iOS 26.2 SwiftData of Apple's SDK and
finds no difference, so `frameworks/Backports/tests/SwiftData/api-gaps.txt` is empty. The client in
`frameworks/Backports/tests/SwiftData/Client` typechecks for iOS against this module and against Apple's. On the Mac the client prints the
same lines with this module, built from the sources with the plugin, and with Apple's SwiftData.

What the interface check changed, and what it keeps as Apple has it:

- `Schema.Entity` keeps its attribute and relationship sets, their by-name dictionaries, `indices` and `uniquenessConstraints` as values
  of its own, settable as Apple's are. Setting `storedProperties` refreshes `storedPropertiesByName`, and setting `inheritedProperties`
  refreshes `inheritedPropertiesByName`; the other values are made with the entity and then set by the program. The storage is unchanged.
- `DataStore` declares `fetchCount`, `fetchIdentifiers`, `initializeState(for:)`, `invalidateState(for:)` and `cachedSnapshots(for:editingState:)`
  as requirements, as Apple does. `DefaultStore` keeps a snapshot cache per editing state: `initializeState(for:)` opens it,
  `invalidateState(for:)` closes it, fetches and saves fill it, and `cachedSnapshots(for:editingState:)` reads it.
- `PersistentModel` has the associated type `Root`, which is the model itself for a model that has no superclass.
- `ModelContext.fetchHistory(_:)` and `deleteHistory(_:)` take any `HistoryTransaction`. The store records `DefaultHistoryTransaction`
  only, so a descriptor of another type throws `DataStoreError.unsupportedFeature`.
- `DataStoreError` compares and hashes as Apple declares it, `DataStoreSnapshot` and `DefaultSnapshot` take a `BackingData` of any model,
  and the types the port's values are made of conform to `Sendable` where Apple's do.

Not verified: the armv7 typecheck. `revenant@swift-foundation` supplies `Predicate` and `SortDescriptor` to the armv7 build, and its package
folder is empty in the store on this machine, so `FetchDescriptor.swift`, `DataStore.swift`, `History.swift` and `ModelContext.swift` fail
with `cannot find type 'Predicate' in scope` when the module is typechecked for `armv7-apple-ios6.0`. The same errors come from the commit
before this change.

## Verifying the module

`frameworks/Backports/tests/emulate/swiftdata/swiftdata.lua` builds the same sample for armv7 over the port's `SwiftData`, runs it on iOS 6 in
the emulator, and compares its lines with those of Apple's SwiftData on the Mac: the schema, relationships, saving, unique values, rollback,
fetching with `#Predicate` and `SortDescriptor`, limits, counting, deleting by predicate, a model actor, stores in files, a migration in two
stages, a read-only store and a container of two stores.

## Where the module is wired

`DefaultStore` conforms to `HistoryProviding` and holds `fetchHistory` and `deleteHistory`
(`frameworks/Backports/src/SwiftData/DefaultStore.swift`). `ModelContext.fetchHistory` and `deleteHistory` hand the descriptor to the store
(`frameworks/Backports/src/SwiftData/ModelContext.swift`).

The executor of the model actor and the `DefaultHistoryTransaction` name are described in `Substrate.md`.
