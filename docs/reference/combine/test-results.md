# Test results and known limitations

Combine is validated on armv7, iOS 6.1.3, built against the toolchain Swift runtime
(Swift 6.4) with **availability checking on** for the module. Two suites run:
the project's own `import Combine` probe, and OpenCombine's own test suite.

## The upstream suite

The suite runs in the [emulator](https://github.com/revenant-ios/emulator) as an iPhone 4S with iOS 6.1.3
(`xmake emulate run /private/var/revenant/libexec/CombineTests`). All 1454 tests it runs pass, and the program exits with 0.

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

`frameworks/Combine/tests/data/skip.txt` names what the `CombineTests` daemon does not run:

- `DispatchQueueSchedulerTests.testScheduleActionOnceNow` uses `DispatchQueue.async(qos:)`, a QoS API of iOS 8;
- `URLSessionTests` (16 tests): the test classes subclass `URLSession`, an iOS 7 class.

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
