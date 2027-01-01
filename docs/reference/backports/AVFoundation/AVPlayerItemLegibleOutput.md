# AVPlayerItemLegibleOutput on iOS 6

iOS 6.1.3 has no `AVPlayerItemLegibleOutput` class (it is an iOS 7 API, and the class name is not in the 6.1.3 runtime). The Backports
library defines it, and adds the `AVPlayerItem` methods that attach it. Sources:

| File | What it does |
| --- | --- |
| `src/AVFoundation/AVPlayerItemLegibleOutput7.m` | the class: `initWithMediaSubtypesForNativeRepresentation:`, `setDelegate:queue:`, `advanceIntervalForDelegateInvocation`, `suppressesPlayerRendering`; the timer that delivers the cues |
| `src/AVFoundation/AVPlayerItemLegibleCues7.m` | reads the cues of the asset's first subtitle track with `AVAssetReader` (nil output settings) |
| `src/AVFoundation/AVPlayerItem+LegibleOutput7.m` | exchanges `addOutput:`, `removeOutput:` and `outputs` on `AVPlayerItem`; other outputs go to the system |
| `src/AVFoundation/RevenantLegibleOutput.h` | the cue type and the internal methods the three files share |

## What is delivered

- The cues are the subtitle samples of the asset's first subtitle track. A `tx3g` sample is a 2-byte big-endian length and its UTF-8
  text; the sample's style records are not applied.
- A cue is delivered when the item's time reaches its start, and the message's `itemTime` is that start. The delivery is early by
  `advanceIntervalForDelegateInvocation`.
- A sample is delivered only when its text differs from the previous delivered text, so a run of empty samples gives one message.
  The first sample is always delivered, even when empty.
- The delegate is called on the queue given to `setDelegate:queue:`, with `legibleOutput:didOutputAttributedStrings:nativeSampleBuffers:forItemTime:`.
  `nativeSampleBuffers` carries the sample when the output was created with a subtype list, and is empty otherwise.
- A backward jump of the item's time (a seek) moves the next cue to the first one that starts after the new time.

## What is not the same as Apple's

| Apple | Backport |
| --- | --- |
| messages only for the selected legible option | messages for the first subtitle track of the asset, whatever the selection |
| `suppressesPlayerRendering` stops the player from drawing the media | the property is kept; the player does not draw subtitles here either, so nothing changes |
| styles and positions from `tx3g` | the text only |
| the flush on a seek | not verified; the backport delivers nothing for the cues it passed |

The selection difference is forced by the host: on macOS, selecting a legible option of a subtitle-only asset makes the item fail
(`AVFoundationErrorDomain -11800`, underlying `-12710`), so the host test cannot select, and the backport does not read the selection.

## Measurements and the host test

The recorded sequence comes from `AVPlayerItemLegibleOutput` on macOS, playing a clip that has video, audio and a `tx3g` track made
with ffmpeg from an SRT file (`First cue` 0.5 to 1.5 s, `Second cue` 1.8 to 2.8 s, the empty samples between them):

```
callback at 0.000 strings []
callback at 0.500 strings [First cue]
callback at 1.500 strings []
callback at 1.800 strings [Second cue]
callback at 2.800 strings []
```

`frameworks/Backports/tests/avfoundation_legible_output_test.lua` writes the same cue structure as a subtitle-only MP4 with
`frameworks/Backports/tests/AVFoundation/legible_output_main.m` (the movie is written by the test), plays it with `AVPlayer` and
requires the same five callbacks. A build without the `AVPlayerItem` hook delivers none, and the test fails.

The language of the track is `und` in the test: with `eng` the same movie fails to play on macOS (`-12710`), for a reason not found.

## Not implemented: AVPlayerItemMetadataOutput

`AVPlayerItem.timedMetadata` exists on iOS 6.1.3, so the metadata of an HTTP Live Streaming item can reach an application. The output
class is not implemented: no iOS 6 source of timed metadata was available to test with, and a class that delivers nothing in a test
would be a silent no-op.
