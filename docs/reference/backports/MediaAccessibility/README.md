# MediaAccessibility on iOS 6

MediaAccessibility.framework is an iOS 7 framework, so iOS 6 has none of it. The backport is
`frameworks/Backports/src/MediaAccessibility/RevenantMediaAccessibilityCaptions.m`, library `MediaAccessibilityBackports`. It
implements the caption appearance functions the gap report lists (16 functions, `MAAudibleMediaCopyPreferredCharacteristics`
included) and the three `MAMediaCharacteristic*` constants, whose values come from the recorded table (`tools/constant-values.txt`,
the same text on macOS and in the simulator).

## Where the answers come from

The defaults are the answers of the iOS Simulator's MediaAccessibility framework (iOS 27.2) on a device with no caption
settings. The same calls on macOS give the same answers, line for line. The measured calls are in
`frameworks/Backports/tests/MediaAccessibility/captions_main.m`; its output from the simulator is
`frameworks/Backports/tests/MediaAccessibility/expected_simulator.txt`.

- Colours: foreground white, background black, window black, all opaque, as `CGColor`s in the device RGB space.
- Opacities: foreground 1, background 0, window 0.5; corner radius 8; relative character size 1; text edge style none (1).
- Fonts: the names the simulator returns for styles 0 to 7 (`.AppleSystemUIFontMedium`, `Menlo-Bold`, and so on), in a descriptor.
  Some of these names are iOS 9 and later fonts that iOS 6 does not have; a descriptor naming them falls back the way CoreText does.
- Behaviour: the behaviour output is `UseValue` (0) for the default domain. In the user domain it is `UseContentIfAvailable` (1)
  for foreground, window, foreground opacity, relative size, edge style and the fonts, and 0 for background, background opacity,
  window opacity and corner radius. This is the table the simulator gives.
- Preferred captioning characteristics and audible characteristics are empty arrays.
- Display type, while nothing is stored, follows the iOS 6 Closed Captions switch in Settings > Videos. On gives `AlwaysOn` (2);
  off or unset gives `ForcedOnly` (0), as macOS gives for a device with no setting. The switch is the key
  `MovieClosedCaptioningEnabledSetting` in the `com.apple.videos` domain: the firmware's `VideoSettings.bundle/Video.plist` lists it
  with default false, and the iOS 6 media code in the dyld shared cache reads it. The simulator gave 1 (`Automatic`) on one fresh
  device and 0 on another, and iOS 6 has no such answer, so the backport does not copy it.

## Change notification

A change of a user-domain display type or selected languages posts `kMACaptionAppearanceSettingsChangedNotification` on the
local and the Darwin notification centre, as the simulator's framework does: a write that does not change the value posts
nothing, and a default-domain write posts nothing. The measurement is in `captions_main.m`, with its counts in
`expected_backport.txt`.

## Persistence

Setters persist under `com.revenant.mediaaccessibility` (the app's own preference domain, per user), not under Apple's
`com.apple.mediaaccessibility`, so an app cannot change the user's system caption settings. The keys are `DisplayType` (one value
for both domains, as the simulator's framework keeps it), `SelectedLanguages.Default` and `SelectedLanguages.User`.

`MACaptionAppearanceAddSelectedLanguage` sets the selected list to the language and then its base language (`fr-CA`, `fr`), and
returns true. It replaces the list rather than adding to it: the simulator gives `de` alone after `de` is added to `fr-CA`, `fr`.

## Differences from Apple

- The default selected languages are the first preferred language and its base (`NSLocale`), as the simulator's framework gives
  two entries. The simulator's entry is `en-US@rg=plzzzz` (a region format suffix iOS 6 has no equivalent for), so the backport gives
  `en-US` and `en`.
- `kMACaptionAppearanceDomainVideoConferencing` (iOS 27) is read as the default domain.
- `MACaptionAppearanceIsCustomized` and the profile functions are iOS 26 and iOS 27 additions outside the gap, and are not built.

## Checked

- The switch is checked on the simulator: with `MovieClosedCaptioningEnabledSetting` set to true in its own `com.apple.videos`
  domain the backport gives 2, with false or absent 0; the commit before it gave 0 in every case. The host Mac has no
  `com.apple.videos` domain, so the host test sees the default. Whether an iOS 6 app can read another app's domain with
  `CFPreferencesCopyAppValue` is not checked on a device here.
- `frameworks/Backports/tests/mediaaccessibility_captions_test.lua` runs the backport on the host and compares its 53 lines with
  `expected_simulator.txt`: they agree.
- The same 53 lines agree when the backport and the simulator's framework both run in the iOS 27.2 simulator.
- The macOS framework gives the same 53 lines with the same calls. The host test does not call the setters on macOS, because
  they write the user's caption settings.
