# Combine for the port's armv7 releases

One Swift module, built for armv7 by `packages/c/combine/xmake.lua` against the
`revenant@swift-runtime` a port carries. A port takes it with
`add_requires("revenant@combine", {alias = "combine"})` and `add_packages("combine")`
beside the runtime and libcxx, and writes `import Combine`.

## Where the module comes from

| | |
| --- | --- |
| Upstream | [OpenCombine](https://github.com/OpenCombine/OpenCombine), MIT — the reimplementation of Apple's Combine |
| Base commit | `1c6f02c7ed8140c0ba7a783aaddb6e0685a0037b`, the upstream commit the series is built on |
| Pinned archive | `revenant-ios/OpenCombine` at `bb0e5c2d98ebfb8f7afe2f7ec83a72d8f4074ab9`, the head of its `patched/2026.10.19` branch, sixteen commits above the base; version `2026.10.19`; sha256 `b18c3f6c07085ca4cfc6fb97be66115bb62bf292a82be639f67b8e2ad21fe182` |
| Our patches | the sixteen commits of that branch, in order (below): the three modules made one named `Combine`, the iOS 6 adaptations, what OpenCombine lacks and Apple declares, the helper archive named in the C module's map, and the URLSession data task publisher's error, resumption, reflection and name as Apple's behave |
| The licence | the upstream's `LICENSE`, installed with the package under `licenses/LICENSE`: MIT License, Copyright (c) 2019 Sergej Jaskiewicz |
| Our terms | the patches claim no new licence over Sergej Jaskiewicz's work, and the upstream's copyright and permission notice travel with the code unchanged |

The recipe downloads that archive by its URL and sha256, keeps the licence beside the install,
and builds the library. The package is identified by its pin, so a changed pin is a different
package with its own install path.

## How the tree is laid out

The commits carry only content edits; they rename no file. The recipe lays the patched tree
out as the one module under `src/` of the install: `Sources/OpenCombine` as `src/Combine`,
`OpenCombineDispatch` as `src/Combine/Schedulers`, `OpenCombineFoundation` as
`src/Combine/Foundation` less the helper files the core's `Helpers` has under the same name,
`COpenCombineHelpers` as `src/CombineHelpers`, upstream's `Tests` as `src/Tests`, and the
header of its gyb templates with the Python module they import as `src/utils`.

It then compiles `src/Combine` into `libCombine.a` and its module, and the C++ helper into
`libCombineHelpers.a`. With `sources = true` it installs the tree alone and compiles nothing,
for a project that builds the module itself. No target in the repository sets that option; the
`frameworks/Combine` component compiles upstream's own tests out of the installed tree either way.

## How a link finds the archives

`libCombine.a` is one object, and it calls the lock and identifier functions of the C++ helper:
`opencombine_unfair_lock_*`, `opencombine_unfair_recursive_lock_*`, `opencombine_stop_in_debugger`
and `opencombine_next_combine_identifier`, defined in `libCombineHelpers.a`. The C module's map
names its archive with `link "CombineHelpers"` (the last commit of the series), so the compiler records
`-lCombineHelpers` in `Combine.o` itself, and the `-module-link-name Combine` the recipe passes makes
every Swift object that imports Combine record `-lCombine`. A link that names no archive, as
a Bazel application's link does, needs only the package's `lib` folder on its `-L` path: ld64 loads
`libCombine.a` because an object references it, reads `-lCombineHelpers` from that member, and
finds `libCombineHelpers.a` in the same folder. Without the `link` line the helper archive is
never asked for, and the link ends with the `_opencombine_*` symbols undefined. With the line
and a folder that lacks the archive, ld64 warns
`Could not find or use auto-linked library 'CombineHelpers'` before it reports the same symbols.

A target that takes the package with `add_packages("combine")` also lists both archives, so it
does not show whether the autolink records are right. `CombineHelpers/autolink` in
`frameworks/Combine` links a target that does not take the package, for that reason
([build and test](../../guides/combine/build-and-test.md)).

## The series

The series is the commits of `patched/2026.10.19` in the fork, in order. Each row is a commit (its short hash) and what it carries.

| Commit | Carries |
| --- | --- |
| `089516d543` | the imports between the three folders gone, the module named `Combine`, and the `OCombine` namespaces' declarations at Apple's level |
| `1106078677` | `DispatchTime` distances from the scheduler's own arithmetic: the runtime's Dispatch overlay has no `DispatchTime.distance(to:)` |
| `054ea6f707` | the run loop timer's tolerance read and set only behind `#available` (iOS 7) |
| `0b2156fd17` | `URLSession.dataTaskPublisher(for:)` on `URLSession` itself, marked iOS 7 |
| `faed32edcc` | `Publishers.Merge` through `Merge8`, `MergeMany`, the `merge(with:)` operators, their equality, and `MergeKit.swift`, the behaviour the merge and combineLatest families share |
| `5d2e5b807f` | `Publishers.CombineLatest`, `CombineLatest3`, `CombineLatest4`, the `combineLatest` operators, their equality |
| `fca9a7b917` | `Publishers.TimeGroupingStrategy`, `Publishers.CollectByTime`, `collect(_:options:)` |
| `4f5d732c7b` | the `==`, `hash(into:)` and `hashValue` Apple's interface declares in the open, and `Publishers.MapError`'s labelled initializer |
| `213cfaee90` | the C module's map names its archive, `link "CombineHelpers"`, so a link that takes its archives from the objects' records finds the helper |
| `bdba7dd906` | dispatch strides counted in 64-bit nanoseconds, so delays above 2.1 s work where `Int` is 32-bit, and distances in nanoseconds instead of Mach ticks |
| `d6446317eb` | `==` of `Empty` and of `Publishers.Contains` compares all they hold, as Apple's does |
| `ffe10596a7` | the reflection test of `map(_:)` expects the key path itself, whatever text Swift prints for it |
| `2d51aaaec6` | an error outside `NSURLErrorDomain` completes the data task publisher with `URLError(.unknown)`: `URLError(_nsError:)` traps on any other domain, on the Mac as on the device; the subscription describes itself as `DataTaskPublisher`, as Apple's does |
| `83c8a485cd` | each request with a positive demand resumes the task, as on macOS; a completion with neither data, response nor error is `URLError(.unknown)`, not `badServerResponse` |
| `a8a7552ed5` | the subscription's mirror has its `task`, `downstream`, `parent` and `demand`, and completion or cancellation clears them, the demand going back to `max(0)` |
| `bb0e5c2d98` | the subscription's playground description is `DataTaskPublisher` |

## Equality

Each publisher's `==` compares what Apple's declaration constrains, and no more.
`Publishers.Drop`, `CollectByCount`, `Retry` and `Output` compare every stored property, so
publishers that differ only in their count, retries or range are not equal. `Output.range`
(a `CountableRange<Int>`) is compared by its two bounds. `ReplaceEmpty`, `ReplaceError`,
`DropUntilOutput` and `Concatenate` follow Apple's declaration for their other properties.

## What is not in the module

- The Foundation integration (`NotificationCenter.Publisher`, `Timer.publish`, the run loop and
  operation queue schedulers, `KeyValueObservingPublisher`) is covered by the device run only,
  not by the host build ([test results](test-results.md)).
- The four `__AsyncSequence_Failure` / `__AsyncIteratorProtocol_Failure` typealiases the corpus
  lists: these are the names the compiler synthesises when a type conforms to `AsyncSequence`, and
  it prints them in a framework's interface but not in the interface synthesised out of a module
  built for a target. The conformances themselves are there.
