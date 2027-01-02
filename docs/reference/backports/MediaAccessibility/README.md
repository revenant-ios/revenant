# MediaAccessibility on iOS 6

MediaAccessibility.framework is an iOS 7 framework, so iOS 6 has none of it. The backport is
`frameworks/Backports/src/MediaAccessibility/RevenantMediaAccessibilityCaptions.m`, library `MediaAccessibilityBackports`. It
implements the caption appearance functions the gap report lists (16 functions, `MAAudibleMediaCopyPreferredCharacteristics`
included) and the three `MAMediaCharacteristic*` constants, whose values come from the recorded table (`tools/constant-values.txt`,
the same text on macOS and in the simulator).

## Where the answers come from

The answers are the iOS Simulator's MediaAccessibility framework (iOS 27.2) where iOS 6 can give the same thing, and the iOS 6.1.3
firmware where iOS 6 has its own answer. The measured calls are in `frameworks/Backports/tests/MediaAccessibility/captions_main.m`;
the simulator's output is `frameworks/Backports/tests/MediaAccessibility/expected_simulator.txt`, and the backport's output, which
the host test compares, is `expected_backport.txt` beside it.

- Colours: foreground white, background black, window black, all opaque, as `CGColor`s in the device RGB space.
- Opacities: foreground 1, background 0, window 0.5; corner radius 8; relative character size 1; text edge style none (1).
- Behaviour: the behaviour output is `UseValue` (0) for the default domain. In the user domain it is `UseContentIfAvailable` (1)
  for foreground, window, foreground opacity, relative size, edge style and the fonts, and 0 for background, background opacity,
  window opacity and corner radius. This is the table the simulator gives.
- Fonts: one iOS 6.1.3 font per style, chosen by the style's trait: default `HelveticaNeue-Medium`, monospaced with serif
  `CourierNewPS-BoldMT`, proportional with serif `TimesNewRomanPS-BoldMT`, monospaced without serif `Courier`, proportional without
  serif `Arial-BoldMT`, casual `Chalkduster`, cursive `SnellRoundhand-Bold`, small capitals `AcademyEngravedLetPlain`. iOS 6 has no
  monospaced sans-serif font, so style 3 gets the nearest monospaced face. The simulator's names for these styles (`Menlo-Bold`,
  `IowanOldStyle-Bold`, `.SavoyeLetPlainCC`, `.AppleSystemUIFontMedium`) are not in the firmware. `ios6_font_names.txt` is the
  PostScript names of the firmware's font cache (`System/Library/Fonts/Cache`, CoreGraphics cache), and the host test checks each name
  against it.
- Preferred captioning characteristics and audible characteristics are empty arrays.
- Display type, while nothing is stored, follows the iOS 6 Closed Captions switch in Settings > Videos. On gives `AlwaysOn` (2);
  off or unset gives `ForcedOnly` (0), as macOS gives for a device with no setting. The switch is the key
  `MovieClosedCaptioningEnabledSetting` in the `com.apple.videos` domain: the firmware's `VideoSettings.bundle/Video.plist` lists it
  with default false, and the iOS 6 media code in the dyld shared cache reads it. The simulator gave 1 (`Automatic`) on one fresh
  device and 0 on another; iOS 6 has no such answer, so the backport does not copy it.

## Persistence

Setters persist under `com.revenant.mediaaccessibility` (the app's own preference domain, per user), not under Apple's
`com.apple.mediaaccessibility`, so an app cannot change the user's system caption settings. The keys are `DisplayType` (one value
for both domains, as the simulator's framework keeps it), `SelectedLanguages.Default` and `SelectedLanguages.User`.

`MACaptionAppearanceAddSelectedLanguage` sets the selected list to the language and then its base language (`fr-CA`, `fr`), and
returns true. It replaces the list rather than adding to it: the simulator gives `de` alone after `de` is added to `fr-CA`, `fr`.

## Change notification

A change of a user-domain display type or selected languages posts `kMACaptionAppearanceSettingsChangedNotification` on the
local and the Darwin notification centre, as the simulator's framework does: a write that does not change the value posts
nothing, and a default-domain write posts nothing. The measurement is in `captions_main.m`, with its counts in
`expected_backport.txt`.

## Differences from Apple

- Fonts, display type and the default selected languages are the iOS 6 answers above, not the simulator's; the host test's
  `expected_backport.txt` has them.
- The default selected languages are the first preferred language and its base (`NSLocale`), as the simulator's framework gives
  two entries. The simulator's entry is `en-US@rg=plzzzz` (a region format suffix iOS 6 has no equivalent for), so the backport
  gives `en-US` and `en`.
- `kMACaptionAppearanceDomainVideoConferencing` (iOS 27) is read as the default domain.
- `MACaptionAppearanceIsCustomized` and the profile functions are iOS 26 and iOS 27 additions outside the gap, and are not built.

## Checked

- `frameworks/Backports/tests/mediaaccessibility_captions_test.lua` runs the backport on the host, compares its output with
  `expected_backport.txt` line for line, and checks the font names against `ios6_font_names.txt`.
- The simulator's output (`expected_simulator.txt`) agrees with the backport on the colours, opacities, behaviours and the
  constants. It differs on the fonts, the default display type and the default languages listed above.
- The switch is checked on the simulator: with `MovieClosedCaptioningEnabledSetting` set to true in its own `com.apple.videos`
  domain the backport gives 2, with false or absent 0. The host Mac has no `com.apple.videos` domain, so the host test sees the
  default. Whether an iOS 6 app can read another app's domain with `CFPreferencesCopyAppValue` is not checked on a device here.
- The host test does not call the setters on macOS's own preferences: it writes only `com.revenant.mediaaccessibility` and clears it.
- The runtime case `mediaaccessibility_captions` compares with `runtime/cases/mediaaccessibility_expected.h`, which is the iOS 6 answer
  of `expected_backport.txt`: the iOS 6 font names, and the default selected languages as one entry, because the device's preferred
  language is `en` and its base is itself. The case runs the capture twice in one process (positive and negative), so `captions_main.m`
  registers its two change observers with one token, removes them after a drain, and resets its counters. Without that the second
  run counted the Darwin notifications of the first.
