# Custom video compositors during playback on iOS 6

iOS 6.1.3 plays a composition it understands, but it ignores `customVideoCompositorClass`: an `AVPlayerItem` given such a
composition plays the unprocessed picture (measured on the iPhone 4S). The Backports library runs the application's compositor during
playback. The compositor classes and requests are the ones of the export path (`AVAssetExportSession`, see
[the export page](AVAssetExportSessionCustomCompositor.md)); the shared helpers are in `src/AVFoundation/RevenantCompositing9.m`.

## What happens when a composition names a compositor class

1. The item's composition is read once its asset has loaded (`duration` and `tracks` are loaded with
   `AVAsynchronousKeyValueLoading`, on a background queue; the composition is applied on the main queue). Until then
   `item.videoComposition` already returns the application's composition. A composition set on an asset that is not loaded
   does not block the main thread.
2. The item plays an identity composition the system understands: one instruction over the asset, with one layer instruction for
   the video track the composition needs, at the track's natural size. The application's composition is kept for reads of
   `AVPlayerItem.videoComposition`.
3. A private `AVPlayerItemVideoOutput` is added to the item, in the source format the compositor asks for (32BGRA, 420v or 420f).
   `item.outputs` does not list it.
4. A frame request is made for the item's time: the source frame of that time is taken from the private output, and the
   compositor runs on one serial render queue, with at most two requests in flight. Each request is one frame step ahead of the
   item's time, so the frame is ready when playback reaches it. The compositor's output comes from the render context's pool, in
   the format the compositor asks for in `requiredPixelBufferAttributesForRenderContext` (32BGRA, 420v or 420f).
5. The overlay is a sublayer of each `AVPlayerLayer` that shows the item, named `revenant.playback.overlay`. A display link on the
   main run loop in the common modes refreshes it (see the next section). The overlay shows the latest composed frame at or before
   the item's time, as a BGRA image (a 420v or 420f frame is converted first).
6. `copyPixelBufferForItemTime:itemTimeForDisplay:` on an application's `AVPlayerItemVideoOutput` of the item returns a composed
   frame, with the frame's own item time as `itemTimeForDisplay`, in the pixel format the application asked for. A frame in another
   format is converted (32BGRA, 420v and 420f convert to each other). `hasNewPixelBufferForItemTime:` is YES once for each new frame.

The overlay is refreshed only while a composition is active and something uses it: a layer shows the item, or an application's
output read a frame during the last second. The display link is a `CADisplayLink` on iOS. The host has no `CADisplayLink`, so the
host build runs the same tick from a 60 Hz timer in the common modes, which is the scheduling the host test checks.

The overlay sets `contents`, `bounds`, `position`, `contentsGravity` and `backgroundColor` with `NSNull` actions, so a new frame does
not cross-fade. An application's own `hidden` value is never written.

## Which methods are exchanged, and when

| Class | Selector | When | Why |
| --- | --- | --- | --- |
| `AVPlayerItem` | `setVideoComposition:` | at start | keeps the composition the application sets, and starts a playback engine when it names a compositor class |
| `AVPlayerItem` | `videoComposition`, `status`, `error` | at the first custom composition | returns the application's composition, and a failed status and its error |
| `AVPlayerItemVideoOutput` | `copyPixelBufferForItemTime:itemTimeForDisplay:`, `hasNewPixelBufferForItemTime:` | at the first custom composition | returns composed frames for the item's output |
| `AVPlayerItemVideoOutput` | `initWithPixelBufferAttributes:` | at start | records the pixel format the application asked for |
| `AVPlayerLayer` | `setPlayer:` | at start | records the layer, so that an overlay can be added when the item gets a composition |
| `AVPlayerItem` | `addOutput:`, `outputs` (shared with the legible output) | at start | records the item of each video output; `outputs` hides the private output |

`+[AVPlayerLayer playerLayerWithPlayer:]` registers the layer on iOS 6.1.3: a layer made by the class method receives the overlay
of an item that fails (checked in `backports_runtime/playback_compositor` on the emulated iOS 6.1.3).

An item without a custom compositor takes the system's path: the composition setter forwards, and the output and status hooks
return the system's results.

## Failures

- A composition whose instructions need more than one source track at a time fails the item. The system supplies one video frame
  at a time, so the two sources cannot be given to the compositor together. The item's status is `AVPlayerItemStatusFailed`, its
  `error` has the domain `RevenantCompositionErrorDomain` and the reason "an instruction needs more than one source track at a time,
  and the system supplies one video frame at a time". macOS plays the same composition (measured on macOS: ready, no error).
- A composition without a video track to composite, or without a render size, fails the item the same way.
- A compositor that asks for a source or render pixel format other than 32BGRA, 420v or 420f fails the item with an error that names
  the format. A 4:2:2 format is refused, as the export path refuses it.
- A compositor request finished with an error fails the item with that error.
- On a failed item the overlays of the item's layers are attached and painted opaque black, so no unprocessed picture shows. The
  layers' `hidden` values are untouched.

## Seeks, replacement and cancellation

- A seek is a move of the item's time backwards, or forwards by more than two frame steps between two calls. The pending requests
  are cancelled: `cancelAllPendingVideoCompositionRequests` is dispatched to the render queue. Results of the earlier seek are dropped
  when they arrive. A move backwards by less than half a frame step is not a seek (the item's time can jitter between calls).
- An item whose player replaces or advances its item loses the overlay of a layer that no longer shows it, on the next display tick.
- Setting a composition calls `renderContextChanged:` on the new compositor with the new render context. A change of render size makes
  the pool and the context again.
- Setting a new composition cancels the old compositor's pending requests and creates a new compositor instance.

## Checked against macOS

`frameworks/Backports/tests/avfoundation_playback_compositor_test.lua` builds each check program natively on macOS and with the
backport sources, and requires the same `CHECK` lines:

- `playback_compositor_main.m` (13 checks): the composition is installed and keeps its class; the context is delivered on set and on a
  render-size change; the paused frame and a seeked frame equal the inverse of the plain frame at the same time; requests arrive while
  playing and stop when paused; a seek cancels pending requests; a replacement uses its own compositor; a removed composition gives the
  plain frame.
- `playback_async_main.m` (9 checks): a copy does not wait for the compositor; before the first frame a copy is nil; the frame is shown
  when it is finished; `hasNew` is NO after a copy; while a later frame is pending a copy returns the latest ready frame; a compositor
  that finishes on the main queue, or reads the item from its own queue, does not hang; a cancel reaches a running request. Both
  builds print the same lines. The watchdog (150 s) turns a deadlock into a failed check.
- `playback_formats_main.m` (6 checks): a 420v source and render reproduce the inverted luma; a 420f source to a BGRA render gives the
  luma; a 420v render shown as BGRA matches macOS's decode within a mean of 3 levels (the remaining difference is Apple's chroma
  interpolation at colour edges).

Checked on the backport only:

- `playback_tracks_main.m`: the two-track failure.
- `playback_layer_main.m` and `playback_overlay_main.m` (14 checks): the overlay is attached, holds a composed frame, follows bounds and
  video gravity, is removed when the layer gets another player, and when its item is replaced or advanced; the application's hidden
  values survive a stop and a failure; the overlay has no implicit animation; an application sees only its own outputs; a composition
  set on an asset that is not loaded returns at once and the slow accessors never run on the main thread; a composition set from a
  background queue shows frames; frames advance while the run loop is in a mode other than the default one; a 4:2:0 render is shown
  as BGRA; in-flight requests are at most two; a late frame is not shown after a seek.
- `playback_formats_main.m` also checks the backport's 32BGRA-to-4:2:0 encode against the plain 4:2:0 frame (mean within 2 levels).
  macOS's own round trip differs from the plain frame by 11 levels, so this check is not in the shared set.

`backports_runtime/playback_compositor` runs in an ordinary app on the emulated iOS 6.1.3: the playback hooks are the library's, a custom
compositor on an item without a video track fails the item with an error, a plain composition is not failed, a layer made by the class
method gets the overlay of a failed item, and the failure leaves `hidden` alone. The emulator cannot decode video, so no frame is played
there, and the private output cannot be checked there (it is added only once the item has a video track).

## Differences from macOS

- Requests stop after a pause only once the item time has settled: a frame at the pause time can be composed once more.
- macOS's copy can return a frame newer than the requested time while the requested one is pending; the backport does the same.
- The compositor runs on a background render queue, one request at a time; at most two requests are in flight.
- Two video tracks needed at once fail the item (see above). One track per composition works.
- `finishWithError:` is propagated to the item's status and error.
- Sources and render buffers are 32BGRA, 420v or 420f. A compositor that asks for another format fails the item with an error that names
  the format.
- The conversion from 4:2:0 to BGRA uses nearest-neighbour chroma; macOS interpolates chroma. The difference is at colour edges, with a
  mean of 1.9 levels on a test clip.

## Measurements on the iPhone 4S (iOS 6.1.3)

Source: a 150-frame H.264 movie at 30 fps (5 s) at 640x360 and at 1280x720, generated on the host. A probe plays the movie for 8 s
or to its end, counts the distinct frames an application's output delivers (`hasNewPixelBufferForItemTime:` then
`copyPixelBufferForItemTime:`) per second of playing time, and reads the CPU time of the process and its peak resident memory. The
probe has an `AVPlayerLayer` attached, so the overlay path is included. The application's output asks for 32BGRA for the BGRA modes
and 420v for the 4:2:0 modes. Each run was under the phone lock.

| Build and compositor | Size | Frames a second | CPU | Peak resident memory |
| --- | --- | --- | --- | --- |
| iOS 6 system, no library | 640x360 | 30.0 | 11 % | 2.2 MB |
| iOS 6 system, no library | 1280x720 | 29.8 | 11 % | 2.2 MB |
| library, no compositor | 640x360 | 30.0 | 11 % | 9.4 MB |
| library, no compositor | 1280x720 | 29.8 | 11 % | 9.4 MB |
| library, copy compositor, 32BGRA | 640x360 | 30.0 | 28 % | 12.9 MB |
| library, copy compositor, 32BGRA | 1280x720 | 29.5 | 57 % | 23.5 MB |
| library, copy compositor, 420v | 640x360 | 29.8 | 24 % | 10.8 MB |
| library, copy compositor, 420v | 1280x720 | 29.7 | 34 % | 14.5 MB |
| library, per-pixel inversion, 32BGRA | 640x360 | 29.6 | 47 % | 12.9 MB |
| library, per-pixel inversion, 32BGRA | 1280x720 | 7.8 | 105 % | 23.5 MB |
| library, per-pixel inversion, 420v | 640x360 | 30.0 | 28 % | 10.7 MB |
| library, per-pixel inversion, 420v | 1280x720 | 29.6 | 49 % | 14.7 MB |

Before the asynchronous composition (the synchronous version, measured earlier on the same phone and movies with the previous probe, which ran the 32BGRA modes only): copy 32BGRA 640x360 29.8
frames a second, 33 % CPU, 11.1 MB; copy 1280x720 29.6, 57 %, 16.3 MB; per-pixel 640x360 29.9, 33 %, 11.1 MB; per-pixel 1280x720 29.6,
57 %, 19.9 MB.

Compared with that:

- Every mode holds the source frame rate except per-pixel 32BGRA at 1280x720, which is a regression: 7.8 frames a second at 105 % CPU
  instead of 29.6 at 57 %. The cause is not isolated. The per-pixel loop is the same in both measurements, so the cost is in the
  asynchronous path: the compositor's work on the render queue and the main thread's tick run on both cores together. This mode is not
  fixed on the device; the 4:2:0 per-pixel mode at 1280x720 holds 29.6 frames a second.
- Per-pixel 32BGRA at 640x360 holds the frame rate at 47 % CPU instead of 33 %. The additional CPU is not explained.
- Copy 32BGRA at 640x360 uses less CPU (28 % instead of 33 %) and more memory (12.9 MB instead of 11.1 MB): the pool holds the two
  in-flight frames, the two ready frames and the application's copy.
- The 4:2:0 modes cost less CPU than the 32BGRA modes at the same size, because the compositor moves a third of the bytes and the
  overlay conversion is the only extra work.

The library adds about 7 MB of resident memory when loaded, and no CPU without a compositor.
