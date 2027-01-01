# SwiftRuntime

The component is [frameworks/SwiftRuntime](../../../frameworks/SwiftRuntime/README.md).

| Path | What it is |
| --- | --- |
| `src/swift-runtime/overlay/` | the overlays: Foundation, os (`RevenantOSLogRender.h`, the log renderer the Backports runtime includes too) and the other overlays of the release |
| `tests/swift-runtime/` | the suites, each a host test: `url_components`, `Foundation`, `symbol_effects` and the rest of the directory |

Package: `swift-runtime` (`revenant@swift-runtime`). The package reads its overlays from this component and takes what the
release lacks from `revenant@apple-compat` ([AppleCompat](../apple-compat/README.md)). A project requires it for the full Swift
language; a project with the language core only requires `swift-embedded` ([SwiftEmbedded](../swift-embedded/README.md)).

## What Foundation takes from swift-foundation

The overlay is the one of Swift 5.4.3 with this component's additions. Two families come from the sources of swift-foundation, pinned as the
resource `foundation` of the package and compiled with `FOUNDATION_OVERLAY`:

- `Predicate`, `Expression` and `PredicateExpressions`, with the macros `#Predicate` and `#Expression`. The compiler expands them through the
  program of `revenant@foundation-macros`, which the runtime names in `REVENANT_SWIFT_PLUGINS`.
- In predicates, the functions Apple's Foundation adds to swift-foundation's: `localizedStandardContains`, `localizedCompare`,
  `caseInsensitiveCompare` and `evaluate` of another predicate.
- `SortComparator`, `SortDescriptor`, `KeyPathComparator`, `ComparableComparator`, `String.StandardComparator` and `String.Comparator`, with the
  conversion to and from `NSSortDescriptor`.

Predicates and expressions are `Codable`, with `PredicateCodableConfiguration` and the `CodableWithConfiguration` protocols, in the
format of Apple's Foundation. Swift-foundation does this through a private module of Apple; the fork's `GenericTypes.swift` does it
through the type metadata of the Swift runtime: it takes a generic type apart into its declaration and arguments, and has the runtime
build and check the type again when a predicate is read.

Not carried: the initializer of `NSPredicate` that takes a `Predicate`, which swift-foundation builds only inside Apple's Foundation,
against private headers.

`LocalizedStringResource`, `String.LocalizationValue` and `String(localized:)` are this component's own
(`src/swift-runtime/overlay/Foundation/LocalizedStringResource.swift`).

Run the suites on the host with `xmake test -P .`. The rules and the frontend flags are in
[the toolchain's rules reference](https://github.com/revenant-ios/toolchain/blob/main/docs/reference/toolchain/rules.md).
