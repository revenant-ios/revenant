# AVFoundation services that iOS 6.1.3 lacks: what the image has and what was measured

This page records the measurements behind the AVFoundation services in the Backports library (issue #397): the content information
of `AVAssetResourceLoader`, custom video compositing, and the legible and timed metadata outputs. It gives what iOS 6.1.3 offers,
what was measured on macOS, on the 6.1.3 emulator and on a real iPhone 4S (iOS 6.1.3), and what is still open.

## What the 6.1.3 image contains

The class names of the iOS 6.1.3 dyld shared cache (`rootfs/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7` in the
`iphoneos-firmware` package) were read with `strings`. This shows which class names occur in the cache; it does not list the methods
of each class.

| Present in the cache | Absent from the cache |
| --- | --- |
| `AVAssetResourceLoadingRequest`, `AVAssetResourceLoader` | `AVAssetResourceLoadingContentInformationRequest`, `AVAssetResourceLoadingDataRequest` |
| `AVVideoComposition`, `AVMutableVideoComposition`, `AVVideoCompositionInstruction`, `AVVideoCompositionLayerInstruction` | `AVVideoCompositing`, `AVAsynchronousVideoCompositionRequest`, `AVVideoCompositionRenderContext` |
| `AVAssetExportSession`, `AVAssetImageGenerator`, `AVAssetReaderVideoCompositionOutput` | the `customVideoCompositorClass` selector |
| `AVPlayerItemVideoOutput`, `AVPlayerItemOutput` (the base class is present at runtime), `AVSynchronizedLayer` | `AVPlayerItemLegibleOutput`, `AVPlayerItemMetadataOutput` (both absent at runtime) |
| `AVTimedMetadataGroup`, `AVMetadataItem`, `AVPlayerItem.timedMetadata` and the legible media selection group | |

The absent names are absent from the cache strings and, for the two outputs, from the runtime class list on the phone. The survey does
not prove that a name is unused by the image, so each absent class is implemented by the backports.

## The iOS 6 resource loader API

On iOS 6.1.3 the system `AVAssetResourceLoadingRequest` has `request` (the `NSURLRequest`, whose `Range` header names the bytes
wanted), `finishLoadingWithResponse:data:redirect:`, `finishLoadingWithError:` and `finishLoading`. It has no `dataRequest`, no
`contentInformationRequest` and no `respondWithData:`: these come from iOS 7 and later, and the repository's
`AVAssetResourceLoadingRequest+Data7.m` and `AVAssetResourceLoadingDataRequest7.m` supply them.

A correction to the earlier runs: the first emulator probes called `request.dataRequest`, which was the Backports category and not the
system. The device probes below use only the system API.

## Content information on macOS

On the macOS host, a loader delegate receives these requests for a custom scheme with generated media:

1. `bytes=0-1`, with a content information request and a data request. The content information starts with `contentType` nil,
   `contentLength` 0, `byteRangeAccessSupported` NO, `renewalDate` nil and `allowedContentTypes` nil.
2. `bytes=0-N`, with no content information request. The asset loads, and `duration` reports `loaded` (status 2) for a file with an `ftyp` and a `moov` box.

A second asset on the same URL gets the content information request again. Content information is therefore per loader, and the
request itself does not name its loader.

## Measurements on the emulator: the media path is the cause there

The emulator cannot load a real file's metadata at all. A runtime case, with no resource loader, loads `duration` and `tracks` of an
H.264 + AAC MP4 (52 KB, `moov` first, made with ffmpeg) over a file URL: status 3 (failed), `AVFoundationErrorDomain -11800` with
underlying `-12843`. The same happens with a synthetic MP4. The emulator's loader results therefore say nothing about iOS 6.

## Measurements on the iPhone 4S (iOS 6.1.3)

A standalone program (no Backports library, linked against the system AVFoundation only, minimum iOS 6.0) ran on the phone. The media
was the same 52 KB clip, served over HTTP from a Range-capable server on the Mac through a reverse tunnel, or read from the phone's
own file.

| Case | Result |
| --- | --- |
| file URL, no loader (after the holder folder was made readable to the media server) | `duration` and `tracks` loaded: 3 tracks |
| HTTP URL, no loader | `duration` loaded: 3.000 s, 2 tracks. The system requests `bytes=0-1`, then `bytes=0-52070` |
| custom scheme, loader, 206 with `Content-Range: bytes 0-1/52071` and 2 bytes (the public iOS 6 pattern) | one request (`bytes=0-1`), then `AVErrorServerIncorrectlyConfigured` (-11850, underlying -12939) |
| the same with a 200 and the full file, a 206 with the full body, other MIME types (`video/quicktime`, `application/octet-stream`), no `Accept-Ranges`, `Date`/`Server`/`ETag`/`Last-Modified` headers, HTTP/1.0 | one request in each case, then -12939 |
| `NSURLResponse` (not HTTP) with the resource length | -12939 |
| no response at all (the request left open) | no error for 30 s: the loader waits |
| `finishLoadingWithError:` | `NSURLErrorDomain` -1 and underlying -12935 |

So the loader accepts the request and rejects every finish with a response, whatever its headers and body; the HTTP path, given the
same bytes and headers, loads. The reason has not been found. `-11850` is `AVErrorServerIncorrectlyConfigured` (its text is in the
firmware's `AVError.strings`), and the loader does not name the field it rejects. The firmware's AVFoundation binary is in the
dyld shared cache, which is not extracted, so the finish path has not been read.

## Decode and encode on the iPhone 4S

`AVAssetReader` refuses an asset at a non-local URL ("Cannot initialize an instance of AVAssetReader with an asset at non-local URL"), so
the decode test reads the clip from a local file. `AVAssetWriter` could not create its output under `/var/root` while the holder folder was
private (`-12143`), so the holder folder was opened for the run and closed afterwards.

| Step | Result |
| --- | --- |
| `AVAssetReaderTrackOutput`, BGRA, 320x240, 30 fps, 90 frames | all 90 frames read |
| `AVAssetWriter`, H.264 Baseline 3.0, `AVAssetWriterInputPixelBufferAdaptor`, 90 frames | all 90 appended, no failures; output file 51.5 KB, readable |
| timing | 0.44 s for read and write (about 205 fps on this 3-second clip) |

This is the weakest assumption of the export design, and it holds on the device.

## Subtitles on the iPhone 4S

A clip with a `tx3g` (mov_text) subtitle track, made with ffmpeg from an SRT file, gives these results:

- the track is listed with media type `sbtl` and format `tx3g`;
- `AVAssetReaderTrackOutput` with nil output settings returns the samples with their times and durations: `First cue` at 0.5 s for
  1.0 s, `Second cue` at 1.8 s for 1.0 s, and empty filler samples in between; each sample's bytes are a 2-byte length and the UTF-8 text;
- `AVPlayerItem` responds to `timedMetadata`, and the asset has a legible media selection group.

## Content information: what is implemented

The content information class is implemented (`frameworks/Backports/src/AVFoundation/AVAssetResourceLoadingContentInformationRequest7.m`),
with the members of the macOS framework and its host suite. `AVAssetResourceLoadingRequest`'s `contentInformationRequest` still returns
`nil` on iOS 6.1.3: the loader refuses the responses above, so an object whose values could not reach the loader would be a no-op.

## Video compositing

See the section below for the design of the export path and its status.

## Video compositing: the export path

The export path is implemented as designed above: `AVAssetExportSession` runs the custom compositor through the backport's reader,
compositor and writer when the composition names a compositor class, and the system export otherwise. The API, its limits and the
measurements are in [the reference page](../../reference/backports/AVFoundation/AVAssetExportSessionCustomCompositor.md).

Two facts found while building it belong here:

- `AVAssetExportSession` copies the composition it is given, and an associated object does not survive a copy. The backport
  exchanges the composition's `copyWithZone:` so the compositor class follows the copy.
- Writing frames by polling `readyForMoreMediaData` from one loop deadlocked with audio: the writer waits for audio to reach the
  video time while the loop waits for audio to become ready. The export uses `requestMediaDataWhenReadyOnQueue:usingBlock:` on one
  serial queue for both inputs, so each input appends what it can and returns.

Playback through `AVPlayerItem.videoComposition` is the second step, and it is described in the section on playback below.

## Legible output

`AVPlayerItemLegibleOutput` is implemented for subtitle tracks, and the reference page lists the differences from Apple's output. The
cues are read with `AVAssetReader` (which reads `tx3g` on iOS 6.1.3, measured above). The output follows the item's selected legible
option, and the track is the one named by the option's own `trackID`; the cues are read from that track by id, never by the position
of the option. An option that names no track delivers nothing.

The selection is read with `selectedMediaOptionInMediaSelectionGroup:` on the item, which iOS 6 has. A change made with
`selectMediaOption:inMediaSelectionGroup:` or `selectMediaOptionAutomaticallyInMediaSelectionGroup:` runs a delivery check at once,
because the backport exchanges those two methods on `AVPlayerItem`. Any other change is seen at the output's next wake-up: 0.5 s
while paused, up to 2 s while playing with no cue due. Without that check, a cue that starts inside the gap after a selection is
late or lost. The host track test failed intermittently for that reason before the check was added.

Multi-track check on the iPhone 4S (iOS 6.1.3): a file with video, and three `tx3g` subtitle tracks (`deu`, `eng`, `fra`), each with a
normal and a forced option (six options). Each option was selected in turn and played for 2.5 s. Each option delivered the cue of its
own track (`Cue deu`, `Cue eng`, `Cue fra`), as on the host. The options came in file track order on this system, so the run does
not show a mapping by position; a different option order could not be produced. The program that ran on the phone was the host track
program with one extra step at start: it ran the library's load-phase entries (`__rv_load`) itself, after the constructor had run.
That step was a workaround for a load-order fault in the legible hooks. Their exchange sat in a `load` entry, which runs before
`attach` adds the library's categories, so the replacement method was not there yet: `class_getInstanceMethod` returned NULL and
the exchange was skipped without a message. Running the same entries later found the method. The exchanges are now in `start`
entries, which run after `attach`, and a failed exchange is reported by name (`revenant_exchange`,
`frameworks/Backports/src/revenant_exchange.h`). The hooks are checked in the ordinary app by `backports_runtime/hooks_installed`,
and `frameworks/Backports/tests/setup_phase_test.lua` fails when a `load` entry names a method of its own category. The phone check
above predates that fix and ran with the workaround.

On the phone the reader also returns the lead-in sample of a `tx3g` track as a zero-length text, which the host reader does not
return. So the phone run can deliver an empty text in addition to the cue. The macOS behaviour for that sample was not measured.

Measured on the iPhone 4S (iOS 6.1.3), with a file that has video, audio and an English `tx3g` track (the file AVPlayer selects a
legible option for on its own):

| Run | Callbacks in 3 s of playback | Wake-ups a second, playing | Wake-ups a second, paused |
| --- | --- | --- | --- |
| backport, before the fixes | 4 | 50.0 | 50.3 |
| backport, after the fixes | 3 (the cue at 0 s was delivered before the count began) | 1.3 to 1.7 | 0.7 to 2.0 |

The subtitle-only file, which has no video, does not play on the phone without a selection, and a selection on it makes the item fail
(status 2). So a selection check with delivery needs the video file. The host agrees: the same subtitle-only file fails when an option
is selected (`-12710`). The run without a selection on the video file still delivered callbacks, so a legible option was selected there without the probe
selecting it; that run is not a true no-selection case.

The UTF-16 byte order mark and the weak delegate were checked on the phone too: both decode and release as on the host, and the
pre-fix sources fail them.

## Video compositing during playback

iOS 6.1.3 applies a built-in `AVPlayerItem.videoComposition` during playback (measured on the iPhone 4S: the frames of the output
show the instructions' scale, and the black area outside it). It ignores `customVideoCompositorClass`: a custom composition plays
the unprocessed picture. The backport runs the application's compositor during playback. The design and the checks are in the
[reference page](../../reference/backports/AVFoundation/AVPlayerItemCustomCompositor.md); this section gives the reasons.

The system plays an identity composition the system understands, so the audio, the timing, the seeks, the rate and the pause stay
the system's. The frames come from a private `AVPlayerItemVideoOutput`. The compositor runs on a serial render queue, with at most two
requests in flight, one frame step ahead of the item's time; a request never blocks the main thread, and a result that arrives after
a seek is dropped. The result is the frame that the application's own `AVPlayerItemVideoOutput` returns for that time, and an overlay
of each `AVPlayerLayer` that shows the item displays it, refreshed by a display link in the common run-loop modes, so the frames keep
coming while the user scrolls.

The reason for the asynchronous design is the measurement of the synchronous version: a compositor that finishes on the main queue
deadlocked the application, a compositor that read the item from its own queue deadlocked on the engine's lock, and a cancel could not
reach a request that was running. On macOS, `copyPixelBufferForItemTime:` returns nil until the first frame is ready and then the
latest ready frame, and the backport does the same. The overlay is a sublayer, so the layer's transform, opacity and bounds apply to
it, and its gravity follows the layer's `videoGravity`.

Measured on macOS and on the iPhone 4S, the same compositor program gives the same results for a paused frame, for requests during
play and none during pause, for a seek that cancels the pending requests, for a replacement, and for a removed composition. A
composed frame is the inverse of the plain frame at the same time, byte for byte, in the host check.

Several video tracks: the system supplies one frame at a time. On the iPhone 4S, a composition of two video tracks, one red and one
blue, showed the two tracks composed into one frame (blue over red in the overlapping area, measured on the phone and on macOS).
Each track's own frame came only from a composition that named that track alone. So a compositor that needs two sources at once
cannot be given them on iOS 6: the item fails with an error (status failed, with the reason) and its layers are covered by a black overlay, so it does
not show the picture unprocessed; the layers' `hidden` values are left to the application.

Cost, measured on the iPhone 4S with the lock, for a 30 fps clip: the compositor path holds 29.5 to 30.0 frames a second at 640x360
and at 1280x720 for a copy, for a 4:2:0 copy and for a 4:2:0 per-pixel inversion. CPU rises from 11 % (no compositor) to 24 to 28 % at
640x360 and to 34 to 57 % at 1280x720. The 32BGRA per-pixel inversion at 1280x720 holds about 28 frames a second at 91 % CPU, where the synchronous
version held 29.5 at 84 %; the rest of the table holds the rate. The figures, the stage times and the probe are in the reference page.

Not done: a compositor on a player item that a composition of two sources needs, and the emulator's video playback, which the emulator
cannot decode.
