# Test results and known limitations

Combine is validated on armv7, iOS 6.1.3, built against the toolchain Swift runtime
(Swift 6.4) with **availability checking on** for the module. Two suites run:
the project's own `import Combine` probe, and OpenCombine's own test suite.

## The upstream suite

The suite runs in the [emulator](https://github.com/revenant-ios/emulator) as an iPhone 4S with iOS 6.1.3
(`xmake emulate run /private/var/revenant/libexec/CombineTests`). With the pin `bb0e5c2d98` of the fork (see
[the package](package.md)), one run executes 1471 tests, 0 fail and 0 are skipped, and the program exits with 0. Before this
change the same run executed 1454, with the 16 URLSession tests and the QoS test left out.

`Int` is 32 bits wide on armv7, so two answers differ from a 64-bit device:

- `DispatchQueue.SchedulerTimeType.Stride` counts in 64-bit nanoseconds, while its public `magnitude` is an `Int`, as Apple
  declares it. `magnitude` stops at `Int.max` for a stride above 2.1 seconds. Arithmetic, comparison and `timeInterval` keep
  the whole value.
- `Stride.nanoseconds(.max).timeInterval` is `.never`, where a 64-bit device answers `.nanoseconds(.max)`. Both mean no limit.

## The `import Combine` probe

A standalone probe exercises the surface real apps depend on; all checks pass in
emulation:

- `ObservableObject` + `@Published` + `objectWillChange` — `objectWillChange`
  fires **synchronously in `willSet`, before the stored value changes**, and
  `@Published` does not alter a property's storage.
- `.sink(receiveValue:)`, `.sink(receiveCompletion:receiveValue:)`,
  `AnyCancellable`, `.store(in:)`.
- `Timer.publish(every:on:in:).autoconnect()` with `RunLoop.main` / `.common`.
- `NotificationCenter.default.publisher(for:)`.
- `DispatchQueue` / `RunLoop` as `Scheduler`; `receive(on:)`,
  `debounce(for:scheduler:)`.
- `PassthroughSubject`, `CurrentValueSubject`, `map`, `removeDuplicates`,
  `eraseToAnyPublisher`, `assign(to:on:)`, `scan`, `Zip`, `Future` + `flatMap`.

## What the run covers

Nothing is left out: the daemon runs every test that upstream's suite declares. The URLSession data task publisher
was the last group excluded, and its tests now run on the device. What was wrong, and where each part is fixed:

- **The trap.** The publisher completed a failed task with `URLError(_nsError: error as NSError)`. `URLError(_nsError:)`
  asserts `NSURLErrorDomain`, so an error of any other domain (the test's `TestingError`) trapped the process. Apple's
  `URLError(_nsError:)` traps on the same input on the Mac, and Apple's own publisher never makes that call: on the Mac it
  completes with `URLError` code -1 (`NSURLErrorUnknown`). The fork now completes with `URLError(.unknown)` unless the
  domain is `NSURLErrorDomain` (`2d51aaa`).
- **The name.** The subscription's `String(describing:)` is `DataTaskPublisher`, on the Mac and now on the device. The
  reflected type name differs in its module prefix (`(extension in Foundation)` on the Mac, `(extension in Combine)` here),
  because the extension is declared in another module; the tests compare the description, which is the one Apple
  prints, so the fix is the description (`2d51aaa`, `bb0e5c2`).
- **Completion and demand.** A completion with neither data, response nor error is `URLError(.unknown)`, as on the Mac (it was
  `badServerResponse`). Each positive demand resumes the task, as the Mac's does; the demand accumulates (`a8a7552`, `83c8a48`).
- **The reflection.** The subscription's mirror has `task`, `downstream`, `parent` and `demand`, and clears them on completion
  or cancellation, as the Mac's does (`a8a7552`).

The run with the URLSession class was first made to pass on the device in this order: the trap, the name, the completion
and demand, and the mirror. The `CombineTests` daemon runs upstream's whole suite with no skip list, and its run on the
6.1.3 emulator is the result at the top of this page.


## Why `-disable-availability-checking` stays

The `CombineTests` target compiles with `-disable-availability-checking`. Built without it, the compiler reports 1496 errors
(a run of the build without the flag), in two groups:

- 1464 in the generated `main.swift` (`frameworks/Combine/tools/discover.lua` writes it): the list refers to the test classes
  and test methods by name, and upstream annotates them `@available(macOS 10.15, iOS 13.0, *)` or later (`OptionalPublisherTests`
  iOS 14, `PublisherConcurrencyTests` iOS 15, `IntrospectionTests` iOS 14). A reference from code that must run on iOS 6 needs
  an `if #available`, which is false there, so no test would run; the list cannot be written without the flag.
- 32 in upstream's own files: `URLSessionTests.swift` (26 lines) uses `URLSession`, `URLSessionDelegate`, `URLSessionTask` and
  their relatives, which the SDK declares for iOS 7, and `priority` for iOS 8; `OperationQueueSchedulerTests.swift` (6 lines)
  uses `QualityOfService`, `qualityOfService` and `underlyingQueue`, which the SDK declares for iOS 8. The backports supply
  the runtime methods, but the availability the compiler checks comes from the SDK's declarations, which a backport cannot
  change. Removing the flag would mean editing upstream's tests, which this change does not do.

## Not covered by upstream's tests

- **`URLSession.dataTaskPublisher`** is marked iOS 7; on iOS 6 it needs the
  `URLSession` a port carries from the backports.
- **`Merge`, `CombineLatest`, `collect(_:options:)`**: revenant's fork of OpenCombine
  has them, upstream does not, and the suite has no test of them.

## Device status

Verified on live hardware: a jailbroken iPhone (armv7) and a jailbroken iPad, both on iOS 6.1.3.
The `import Combine` probe passes all checks on each device (process exit 0),
including the paths emulation and type-checking cannot fully exercise:
`Timer.publish(every:on:in:).autoconnect()` delivering ticks on a real run loop,
and `NotificationCenter.default.publisher(for:)` firing. The full upstream suite
numbers above are from emulation.
