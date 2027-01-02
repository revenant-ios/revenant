# AVPlayerItemLegibleOutput on iOS 6

iOS 6.1.3 has no `AVPlayerItemLegibleOutput` class (it is an iOS 7 API, and the class name is not in the 6.1.3 runtime). The Backports
library defines it, and adds the `AVPlayerItem` methods that attach it. Sources:

| File | What it does |
| --- | --- |
| `src/AVFoundation/AVPlayerItemLegibleOutput7.m` | the class: `initWithMediaSubtypesForNativeRepresentation:`, `setDelegate:queue:` (the delegate is held weakly, as on macOS), `advanceIntervalForDelegateInvocation`, `suppressesPlayerRendering`; the wake-up schedule that delivers the cues |
| `src/AVFoundation/AVPlayerItemLegibleCues7.m` | reads the cues of one subtitle track with `AVAssetReader` (nil output settings), and decodes the text |
| `src/AVFoundation/AVPlayerItem+LegibleOutput7.m` | exchanges `addOutput:`, `removeOutput:` and `outputs` on `AVPlayerItem`; other outputs go to the system |
| `src/AVFoundation/RevenantLegibleOutput.h` | the cue type and the functions and internal methods the three files share |

## Which track

The output delivers the track of the item's selected legible option. The option's own track id (`trackID` of the
`AVMediaSelectionOption`) names the subtitle track, and the cues are read from that track by id. An option that names no track
delivers nothing, and so does an item with no selected option, as Apple's does. A change of selection made with
`selectMediaOption:inMediaSelectionGroup:` or `selectMediaOptionAutomaticallyInMediaSelectionGroup:` runs a delivery check at once;
other changes are seen at the next wake-up.

iOS 6 has no `selectMediaOptionAutomaticallyInMediaSelectionGroup:`. The library adds it (`AVPlayerItem+AutomaticSelection7.m`):
it asks a fresh item on the same asset what the system chooses by itself, and selects that. The call returns at once and the
choice arrives when the fresh item is ready, at most 10 seconds later; if the item never becomes ready, the selection stays and
the reason is printed. A manual choice made meanwhile in the same group wins; a choice in another group changes nothing.

The track is never chosen by position. On the host, the options of an asset with three subtitle tracks (each with a normal and a
forced option) follow the track order of the file, so a test cannot show the mapping by reordering; it shows that each option
delivers the text of its own track.

## What is delivered

- A `tx3g` sample is a 2-byte big-endian length and the text. The text is UTF-8, or UTF-16 when it starts with a byte order mark
  (`FE FF` big endian, `FF FE` little endian); the mark is removed. The sample's style records are not applied.
- A cue is delivered when the item's time reaches its start, and the message's `itemTime` is that start. The delivery is early by
  `advanceIntervalForDelegateInvocation`.
- An empty sample is delivered as an empty array of attributed strings, which clears the text on screen; a cue with text is
  delivered as an array of one attributed string. Both match macOS (measured, below).
- Progression: while the item plays, every cue that starts within the advance interval is delivered in order.
- A jump (a move of the item's time backwards, a move forward of more than one second, or the first check after an option is
  selected or the track changes) delivers the cue active at the new time, with that cue's start as `itemTime`, unless it is the cue
  delivered last. The cues the jump passed are not delivered.
- Measured on macOS with a subtitle movie (cues `A` at 0.5 s, `B` at 1.5 s, `C` at 2.5 s, each followed by an empty sample):

| Case | macOS delivers | The backport |
| --- | --- | --- |
| select an option at 0.8 s (inside `Cue`, 0.5 to 1.5 s) | `Cue` at 0.500 | the same |
| seek back from 1.2 s into the `Cue` on screen, to 0.8 s | nothing | the same |
| seek back from 2.2 s (an empty cue) to 0.8 s | `A` at 0.500 | the same |
| seek forward from 0 s to 2.2 s | the empty cue at 2.000 only; `B` is not delivered | the same |
| play through from 0 s | an empty array at 0.000, `A` at 0.5, empty at 1.0, `B` at 1.5, and so on | the same |
- The delegate is called on the queue given to `setDelegate:queue:`, with `legibleOutput:didOutputAttributedStrings:nativeSampleBuffers:forItemTime:`.
  `nativeSampleBuffers` carries the sample when the output was created with a subtype list, and is empty otherwise.
- A backward jump of the item's time (a seek) moves the next cue to the first one that starts after the new time.

- The cues of the selected track are read on a background queue, never in the tick that delivers them. A read that fails (the
  reader cannot be created or started, or ends with an error) is not taken for a track without cues: the output retries it after
  0.5 s, then after twice the last delay, up to 32 s, so a movie the reader can never open (a remote one) costs little. A track
  without cues delivers nothing. A track selected while an older read still runs is read at once, and the older read is dropped.
- When the cues arrive after the item has passed some of them, the output delivers the cue active at the moment the cues arrive,
  once, as it does for a selection made at that time. The cues that already ended are not delivered. Measured on macOS: a selection at
  0.8 s inside a cue that starts at 0.5 s delivers that cue at 0.500; the backport does the same when the read is delayed.

## When it wakes up

The output does not poll at a fixed rate. After a delivery it arms one timer for the next cue: the wake-up is the cue's start
minus the advance interval, measured from the item's current time. If the item's time did not move since the last wake-up (the item
is paused, or waiting for data), it checks again in 0.5 s. When the last cue has been delivered it checks the selection every 2 s.
A cue that starts while the item is paused is delivered within 0.5 s of the item resuming.

## What is not the same as Apple's

| Apple | Backport |
| --- | --- |
| `suppressesPlayerRendering` stops the player from drawing the media | the property is kept; the player does not draw subtitles here either, so nothing changes |
| styles and positions from `tx3g` | the text only |
| a seek forward into a later cue | the cue active at the new time only, as in the table above | the same, for a move of more than one second; a smaller forward move while paused is treated as progression (not measured on macOS) |
| prompt delivery on resume | within 0.5 s of resuming, see above |
| the selection is observed by the system | read on each wake-up, so a change is seen within 2 s when no cue is pending |

The host cannot select an option of a subtitle-only asset: on macOS, selecting it makes the item fail (`AVFoundationErrorDomain
-11800`, underlying `-12710`). So the host suite checks that no callback arrives without a selection, and the delivery with a
selection is checked on the device (see the explanation page).

## Host suite

`frameworks/Backports/tests/avfoundation_legible_read_test.lua` runs `frameworks/Backports/tests/AVFoundation/legible_read_main.m`
natively on macOS and with the backport, whose read is replaced at compile time by one that fails the first time and holds a later read until the test
releases it. The deliveries of the two runs must be identical: a failed read is retried, and a late read delivers the cue active at its selection.

`frameworks/Backports/tests/avfoundation_legible_timing_test.lua` runs `frameworks/Backports/tests/AVFoundation/legible_timing_main.m`
natively on macOS and with the backport sources, and requires the delegate deliveries (with their item times) to be identical. Each case
starts from a ready item with the output attached and no option selected, and every select or seek is made at a known item time.

`frameworks/Backports/tests/avfoundation_legible_tracks_test.lua` runs `frameworks/Backports/tests/AVFoundation/legible_tracks_main.m`
with three subtitle tracks (`deu`, `eng`, `fra`), each with a normal and a forced option, and checks the option-to-track mapping.

`frameworks/Backports/tests/avfoundation_legible_output_test.lua` runs `frameworks/Backports/tests/AVFoundation/legible_output_main.m`
and requires:

| Check | Requirement | Before the fixes |
| --- | --- | --- |
| weak delegate | the delegate is deallocated after release and the output reports nil | 0 deallocations, delegate held |
| byte order mark | the UTF-16 big and little endian samples decode to `Héllo` | both empty |
| no selection | 0 callbacks while a subtitle-only item plays | 4 callbacks |
| wake-ups playing | fewer than 2 a second | 50 a second |
| wake-ups paused | fewer than 2 a second | 50 a second |
| option to track | each of six options (three subtitle tracks) delivers the text of its own track | every option delivers `Cue deu` |

The measured wake-ups on the host are 0.3 a second playing and 0.7 a second paused. The test writes its subtitle movie itself. Its track
language is `und`: with `eng`, the same movie fails to play on macOS (`-12710`), for a reason not found.

## Not implemented: AVPlayerItemMetadataOutput

`AVPlayerItem.timedMetadata` exists on iOS 6.1.3, so the metadata of an HTTP Live Streaming item can reach an application. The output
class is not implemented: no iOS 6 source of timed metadata was available to test with, and a class that delivers nothing in a test
would be a silent no-op.
