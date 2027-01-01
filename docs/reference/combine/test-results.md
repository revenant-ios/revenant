# Test results and known limitations

Combine is validated on armv7, iOS 6.1.3, built against the toolchain Swift runtime
(Swift 6.4) with **availability checking on** for the module. Two suites run:
the project's own `import Combine` probe, and OpenCombine's own test suite.

## The upstream suite

The suite runs in the [emulator](https://github.com/revenant-ios/emulator) as an iPhone 4S with iOS 6.1.3
(`xmake emulate run /private/var/revenant/libexec/CombineTests`). All 1455 tests it runs pass, and the program exits with 0
(1454 before `DispatchQueueSchedulerTests.testScheduleActionOnceNow` was let run; the URLSession class stays out, see below).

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

## What the run leaves out

`frameworks/Combine/tests/data/skip.txt` names what the `CombineTests` daemon does not run. One entry remains:

- `URLSessionTests` (16 tests). The test classes subclass `URLSession`, which on this toolchain is the clang import
  `NSURLSession`; the backports supply that class. Measured on the 6.1.3 emulator with the class run: `testDataTaskPublisherFromURL`
  and `testDataTaskPublisherFromRequest` pass; six tests fail on the reflected name of the subscription, which is
  `(extension in Combine):__C.NSURLSession.DataTaskPublisher...` where the test expects `DataTaskPublisher`; and the process
  traps (signal 5) in `testReceiveResponseAndUnrelatedError`, which delivers a Swift error that is not a `URLError`, so the run
  ends there and the tests after it are not reached. The trap is not symbolicated (the emulator keeps a frame image only), so
  it is not attributed to a library. What would make the class runnable: a name for `DataTaskPublisher` that the test accepts,
  which needs the Swift `URLSession` declared by the Foundation overlay rather than the clang import, and a fix for the trap.
  Neither is in the backports, and both are outside this change.

The entry for `DispatchQueueSchedulerTests.testScheduleActionOnceNow` (`DispatchQueue.async(qos:)`, an iOS 8 API) is gone: the
test passes on the 6.1.3 emulator, where AppleCompat provides `dispatch_block_create_with_qos_class` and
`dispatch_get_global_queue`.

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
