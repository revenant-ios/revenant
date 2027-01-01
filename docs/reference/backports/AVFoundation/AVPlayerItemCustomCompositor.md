# Custom video compositors during playback on iOS 6

iOS 6.1.3 plays a composition it understands, but it ignores `customVideoCompositorClass`: an `AVPlayerItem` given such a
composition plays the unprocessed picture (measured on the iPhone 4S). The Backports library runs the application's compositor during
playback. The compositor classes and requests are the ones of the export path (`AVAssetExportSession`, see
[the export page](AVAssetExportSessionCustomCompositor.md)); the shared helpers are in `src/AVFoundation/RevenantCompositing9.m`.

## What happens when a composition names a compositor class

1. The item plays an identity composition the system understands: one instruction over the asset, with one layer instruction for
   the video track the composition needs, at the track's natural size. The application's composition is kept for reads of
   `AVPlayerItem.videoComposition`.
2. A private `AVPlayerItemVideoOutput` (32BGRA) is added to the item. Its frames are the source frames.
3. A timer on the main run loop, 60 times a second, reads the item's current time. When the time has moved since the last composed
   frame, it asks for the frame of that time, runs the compositor on it, and keeps the result. Each overlay of an `AVPlayerLayer`
   that shows the item gets that result.
4. `copyPixelBufferForItemTime:itemTimeForDisplay:` on an application's `AVPlayerItemVideoOutput` of the item returns the composed
   frame for the requested time, with the composed frame's own item time as `itemTimeForDisplay`. `hasNewPixelBufferForItemTime:`
   answers from the same frame.
5. The compositor runs synchronously on the thread that asks for the frame, and its output comes from the render context's pool.

The overlay is a sublayer of the `AVPlayerLayer`, named `revenant.playback.overlay`. Its frame is the layer's bounds, and its
`contentsGravity` follows the layer's `videoGravity` (resize aspect, resize aspect fill, or resize). Because it is a sublayer, the
layer's transform and opacity apply to it. The overlay is refreshed on every timer tick, because iOS 6 has no autoresizing for
`CALayer`.

## Which methods are exchanged, and when

| Class | Selector | When | Why |
| --- | --- | --- | --- |
| `AVPlayerItem` | `setVideoComposition:` | at start | keeps the composition the application sets, and starts a playback engine when it names a compositor class |
| `AVPlayerItem` | `videoComposition`, `status`, `error` | at the first custom composition | returns the application's composition, and a failed status and its error |
| `AVPlayerItemVideoOutput` | `copyPixelBufferForItemTime:itemTimeForDisplay:`, `hasNewPixelBufferForItemTime:` | at the first custom composition | returns composed frames for the item's output |
| `AVPlayerLayer` | `setPlayer:` | at start | records the layer, so that an overlay can be added when the item gets a composition |
| `AVPlayerItem` | `addOutput:` (shared with the legible output) | at start | records the item of each video output, as a weak reference |

An item without a custom compositor takes the system's path: the composition setter forwards, and the output and status hooks
return the system's results. The per-call cost for such items is one class check in `addOutput:` and one pointer check in the
composition setter, and a weak-table insertion when a layer is given a player. No per-frame code runs for them.

## Failures

- A composition whose instructions need more than one source track at a time fails the item. The system supplies one video frame
  at a time, so the two sources cannot be given to the compositor together. The item's status is `AVPlayerItemStatusFailed`, its
  `error` has the domain `RevenantCompositionErrorDomain` and the reason "an instruction needs more than one source track at a time,
  and the system supplies one video frame at a time", and the overlays of the item's layers are hidden so that no unprocessed
  picture is shown. macOS plays the same composition (measured on macOS: ready, no error).
- A composition without a video track to composite, or without a render size, fails the item the same way.
- A compositor request finished with an error fails the item with that error. The status and error are read by the application.
- A compositor that asks for a source or render pixel format other than 32BGRA fails the item with an error that names the format.
- A composition replaced by one without a compositor class stops the engine, removes the overlays, removes the private output,
  and gives the system's own composition back.

## Seeks, replacement and cancellation

- When the composed time moves back, or forward by more than two frame steps between two composed frames, the compositor's
  `cancelAllPendingVideoCompositionRequests` is called before the next request. macOS calls it on a seek (measured).
- Setting a composition calls `renderContextChanged:` on the new compositor with the new render context. macOS does so too
  (measured). A change of render size makes the pool and the context again.
- Setting a new composition cancels the old compositor's pending requests and creates a new compositor instance.

## Checked against macOS

`frameworks/Backports/tests/avfoundation_playback_compositor_test.lua` runs `frameworks/Backports/tests/AVFoundation/playback_compositor_main.m`
twice: natively on macOS, and with the backport sources. Both must print the same 13 `CHECK` lines, all `yes`:
the composition is installed and keeps its class; the context is delivered on set and on a render-size change; the paused frame and a
seeked frame equal the inverse of the plain frame at the same time; requests arrive while playing and stop when paused (after a
0.25 s settle, see below); a seek cancels pending requests; a replacement uses its own compositor and its output has the new render
size; and a removed composition gives the plain frame.

`playback_tracks_main.m` checks the two-track failure (macOS: ready with no error; backport: failed with the reason above).
`playback_layer_main.m` checks the overlay (attached, holds a composed frame, follows bounds, follows a change of video gravity, removed
when the layer gets another player). It runs only with the backport.

`backports_runtime/playback_compositor` runs in an ordinary app on the emulated iOS 6.1.3: the two playback hooks are the library's,
an item with a custom compositor but no video track fails with an error, and an item with a plain composition is not failed. The
negative control fails. The emulator cannot decode video, so no frame is played there.

## Differences from macOS

- Requests stop after a pause only once the item time has settled: the timer can compose the frame at the time the pause lands, so
  one or two requests follow a pause. The host check allows a 0.25 s settle.
- The compositor runs on the main thread, synchronously, from the timer or from a copy call.
- Two video tracks needed at once fail the item (see above). One track per composition works.
- `finishWithError:` is propagated to the item's status and error. macOS's status for the same case was not measured.
- Sources and render buffers are 32BGRA. A compositor that asks for another format fails the item with an error that names the
  format, as the export path does for formats it does not supply.

## Measurements on the iPhone 4S (iOS 6.1.3)

Source: a 150-frame H.264 movie at 30 fps (5 s), generated on the host because the phone's encoder failed with -12143. The probe
plays the movie for 8 s or to its end, pulls the frame of each display tick (60 times a second), counts distinct frames per second of
playing time, and reads the CPU time of the process and its peak resident memory. The probe has an `AVPlayerLayer` attached, so the
overlay path is included. Each run was under the phone lock.

| Build and compositor | Size | Frames a second | CPU | Peak resident memory |
| --- | --- | --- | --- | --- |
| iOS 6 system, no library | 640x360 | 29.9 | 11 % | 2.2 MB |
| iOS 6 system, no library | 1280x720 | 29.7 | 11 % | 2.2 MB |
| library, no compositor | 640x360 | 29.9 | 11 % | 9.3 MB |
| library, no compositor | 1280x720 | 29.6 | 11 % | 9.3 MB |
| library, copy compositor | 640x360 | 29.8 | 33 % | 11.1 MB |
| library, copy compositor | 1280x720 | 29.6 | 57 % | 16.3 MB |
| library, per-pixel inversion | 640x360 | 29.9 | 33 % | 11.1 MB |
| library, per-pixel inversion | 1280x720 | 29.6 | 57 % | 19.9 MB |

The library adds about 7 MB of resident memory when loaded, and no CPU without a compositor. The compositor path holds the source
frame rate at both sizes. Its CPU cost is the same for a copy and for the inversion, so it is set by the frame path (the output
copy, the composed buffer, and the overlay image), not by the per-pixel work. At 1280x720 the path uses 46 percentage points more
CPU than no compositor; the A5 has no spare headroom above 30 fps for a heavier compositor at that size, and that was not measured.
