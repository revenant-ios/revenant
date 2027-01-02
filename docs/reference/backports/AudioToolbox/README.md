# AudioToolbox parameter listeners on iOS 6

The iOS 6.1.3 AudioToolbox image does not export the AUListener or AUEventListener functions (the gap report lists `AUListenerCreate`,
`AUListenerCreateWithDispatchQueue`, `AUListenerDispose`, `AUListenerAddParameter`, `AUListenerRemoveParameter`,
`AUParameterSet`, `AUParameterListenerNotify`, `AUEventListenerCreate`, `AUEventListenerCreateWithDispatchQueue`,
`AUEventListenerAddEventType`, `AUEventListenerRemoveEventType` and `AUEventListenerNotify`), although the SDK declares them for iOS 6.0. The backport is
`frameworks/Backports/src/AudioToolbox/RevenantAUListeners.m`, library `AudioToolboxBackports`. It changes parameters with
`AudioUnitSetParameter` and `AudioUnitGetParameter`, which iOS 6 has.

## Behaviour measured on macOS

Measured with a built-in delay effect (`kAudioUnitSubType_Delay`) on macOS; `frameworks/Backports/tests/AudioToolbox/listeners_main.m`
runs the same calls on both.

- `AUParameterSet` sets the value first, then calls every registered listener with the value the unit now holds. A failed set
  returns its status and calls nobody.
- A registration is the pair (listener, object) for one parameter, added with `AUListenerAddParameter`. The callback receives the
  object of that registration, not the object of the sender.
- The sending listener is skipped only for its own registration whose object equals the sending object. Measured: sender `s`
  with object `0x4444` skips `s`'s registration (object `0x4444`) and calls `l`; sender `s` with object `0x3333` calls both.
- `AUListenerRemoveParameter` with the same object and parameter stops later calls; a disposed listener gets no new calls.
  A call already queued on a run loop or a queue is still delivered after removal or disposal, as macOS does (measured with
  `listeners_main.m`'s sibling probe: a set from a background thread, then dispose or remove before the run loop runs, still
  called the listener once on the main thread). The backport does the same, so the callback's `userData` must outlive the queued call.
- The registrations of a listener are read and changed under one lock, so `AUParameterSet` on one thread and add, remove or dispose
  on another do not race. `frameworks/Backports/tests/audiotoolbox_listeners_race_test.lua` runs that under ThreadSanitizer: with
  the lock it reports no race; the version without the lock (commit b1657fc49) reports 4 data races on the same program.
- A run-loop listener and a main-queue listener, set from the main thread, are called before `AUParameterSet` returns.

## AUEventListener, measured on macOS

`AUEventListenerCreate` and `AUEventListenerCreateWithDispatchQueue` make a listener whose callback also gets the event and the host time.
A listener calls back for the (object, event) pairs it registers, with `AUListenerAddParameter` (a value change of the parameter) or
`AUEventListenerAddEventType` (any `AudioUnitEvent`). Measured with `frameworks/Backports/tests/AudioToolbox/event_listeners_main.m`:

- A gesture or property event reaches a listener only after that event type is registered, and removal stops it.
- Registering the same (object, event) again returns -50 (measured for a value change already added by `AUListenerAddParameter`).
- The sending listener is skipped for its own registration with the sending object, as for parameter listeners.
- A value change reports the parameter's current value; gesture and property events report 0.
- Coalescing: with interval 0 every change is delivered. With interval 0.1 and granularity 0, ten changes at once give ten calls;
  with interval 0.1 and granularity 0.05 they give one call with the last value. Measured with 0.05 and 0.1 (eight changes
  30 ms apart give 4 calls). So an event listener coalesces only when both the interval and the granularity are non-zero, and
  its exact window for granularity is not reproduced beyond that gate. A parameter listener coalesces on the interval alone.
- The host time is the time of the notification (`mach_absolute_time`, the same clock on macOS and iOS).
- Several listeners notified by one change are called in an order that differs between macOS and the backport, so the test sorts
  the calls of each step before comparing.

## Checked

- `frameworks/Backports/tests/audiotoolbox_event_listeners_test.lua` runs `event_listeners_main.m` (56 lines, the calls sorted per step)
  on the macOS framework and on the backport, and they agree line for line.
- `frameworks/Backports/tests/audiotoolbox_listeners_test.lua` runs the same 46 output lines on the macOS framework and on the backport,
  and they agree line for line. The lines cover the sender rule, the object of each registration, removal, disposal, the block
  listener on the main queue, and the run-loop listener on the main run loop.

- The runtime case `audiotoolbox_event_listeners` (`frameworks/Backports/tests/runtime/cases/audiotoolbox_event_listeners.m`) runs
  `event_listeners_main.m` on the iOS 6.1.3 emulator and compares its 56 lines with `audiotoolbox_event_listeners_expected.h`, which
  is the macOS output of the same program. It passes in both modes on the emulator.

## Not built

- The notification interval (`inNotificationInterval`) is measured on macOS: interval 0 delivers every change; with interval 0.1
  and ten changes made at once, the listener is called once, with the last value, after the interval. The backport keeps one
  pending value per registration and one timer per listener, and delivers the latest value when the timer fires. Its timing
  was compared for the all-at-once case only (`listeners_interval_main.m`, host test `audiotoolbox_listeners_interval_test.lua`;
  the previous source gave 10 calls for 0.1). With changes spread over time, macOS delivered at irregular intervals, which a
  timer cannot reproduce exactly; that timing is not checked.
- Run-loop and dispatch-queue listeners are delivered synchronously on the main thread, as macOS does; on another thread the
  backport hands them to the run loop or the queue. Behaviour off the main thread was not measured on macOS.
- Return codes other than `noErr` and `paramErr` (for NULL arguments) were not measured.
- `AUParameterValueFromLinear`, `AUParameterValueToLinear` and `AUParameterFormatValue` are not built.
- `AudioCodec*` and `AUAudioUnitV2Bridge` are not built. They need a codec component and an audio unit bridge that the
  backport does not have.
