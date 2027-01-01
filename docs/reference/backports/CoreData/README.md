# Core Data on iOS 6

## The model kept inside a store

Lightweight migration needs the model a store was written with. Core Data of iOS 6 looks for it only among the models in
the program's bundles, and fails with `NSMigrationMissingSourceModelError` (134130) when the model was built in code, as
SwiftData's are, or when the old version is no longer shipped. Later systems keep the model in the store.

`frameworks/Backports/src/CoreData/RevenantModelCache.m` does the same, in the format of those systems: the table
`Z_MODELCACHE` with one row, the raw deflate stream of the model's keyed archive.

- After a writable SQLite store is added, its model is written if the store holds none or was just migrated.
- When iOS 6 finds no source model (`-[NSStoreMigrationPolicy sourceModelForStoreAtURL:metadata:error:]`), the kept model is
  read and used if its version hashes equal those in the store's metadata. Otherwise the system's error stands.
- iOS 6 infers the mapping and carries the data over, as for any other model.

Opening a store once costs 1.9 ms more on an iPhone 4S (9.3 ms, 7.4 ms without), measured over 200 opens of a small store.

A store last written by a program without the backports holds no model, so it still needs the old model in a bundle.

Difference that remains: an optional attribute added with a default value is empty in the objects carried over, while macOS
fills in the default. A required attribute gets its default on both.

The runtime case `coredata_model_cache` checks a renamed attribute, data in an external file, the replaced model, and the
error of a store without a model.
