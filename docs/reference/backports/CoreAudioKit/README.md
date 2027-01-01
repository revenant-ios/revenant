# CoreAudioKit on iOS 6

CoreAudioKitBackports provides the five CoreAudioKit classes that iOS 6 lacks, so an application linked against them starts.
Where iOS 6 has no feature, each screen gives the answer that Apple's screen gives without that feature.

- `AUViewController` is a view controller. An audio unit's view controller is requested through an app extension, and iOS 6
  has no app extensions, so `beginRequestWithExtensionContext:` never receives a request and does nothing.
- `CAInterAppAudioSwitcherView` and `CAInterAppAudioTransportView` are inter-app audio views. iOS 6 has no inter-app audio,
  so no host is connected: `contentWidth` is 0, `setOutputAudioUnit:` has nothing to attach to, and the transport reports
  not playing, not recording and not connected. The properties that an application sets (`showingAppNames`, `enabled`, the
  label and button colours) are stored and read back.
- `CABTMIDICentralViewController` is a table of Bluetooth MIDI devices titled "Bluetooth MIDI". iOS 6 has no Bluetooth MIDI,
  so the table has no sections and no rows.
- `CABTMIDILocalPeripheralViewController` is the screen of a Bluetooth MIDI peripheral of this device, titled "Bluetooth MIDI",
  with an empty grouped background.

## Tests

- `coreaudiokit_screens` (runtime, emulator only): the classes resolve to the backport, the view controller takes a request
  without a context, the switcher and transport keep their properties and report no host, the central screen is titled and
  has no rows, and the peripheral screen loads. Run with `REVENANT_RUNTIME_CASES=coreaudiokit_screens xmake test -P . backports_runtime/coreaudiokit_screens`
  in a `--tests=device` configuration, when no other emulator runs.
- No host test for the inter-app and Bluetooth MIDI screens, since macOS has neither. `AUViewController` exists on macOS,
  but its macOS base is `NSViewController`, so the iOS class has no macOS oracle beyond its name.

Result on the emulator: the positive run passes every check and the negative control fails.
