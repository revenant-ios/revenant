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
- A composition set while another one plays replaces it once it is ready. Its compositor is made off the main thread, and a seek
  during that time does not drop it; only a newer composition or its removal does.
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
or to its end, counts the distinct frames the application's output delivers (`hasNewPixelBufferForItemTime:` then
`copyPixelBufferForItemTime:`) per second of playing time, and reads the CPU time of the process and its peak resident memory. The
probe has an `AVPlayerLayer` attached, so the overlay path is included. The output asks for 32BGRA for the BGRA modes and for 420v for
the 4:2:0 modes. The probe and its compositor are compiled at `-O3` for both builds, and both builds are release builds of the
same library flags. Each run was under the phone lock. The figures are from the current commit and from the last synchronous commit
(`6427caa73`, whose compositor ran on the main thread, one request at a time).

| Build and compositor | Size | Frames a second | CPU | Peak resident memory |
| --- | --- | --- | --- | --- |
| iOS 6 system, no library | 640x360 | 30.0 | 11 % | 2.2 MB |
| iOS 6 system, no library | 1280x720 | 29.8 | 11 % | 2.2 MB |
| library, no compositor | 640x360 | 30.0 | 11 % | 7.9 MB |
| library, no compositor | 1280x720 | 29.7 | 11 % | 7.9 MB |
| copy compositor, 32BGRA | 640x360 | 29.8 | 30 % | 11.5 MB |
| copy compositor, 32BGRA | 1280x720 | 29.1 | 57 % | 21.8 MB |
| copy compositor, 420v | 640x360 | 29.9 | 24 % | 9.3 MB |
| copy compositor, 420v | 1280x720 | 29.8 | 34 % | 13.0 MB |
| per-pixel inversion, 32BGRA | 640x360 | 29.8 | 38 % | 11.5 MB |
| per-pixel inversion, 32BGRA | 1280x720 | 29.5 (three runs: 29.5, 29.7, 29.4) | 91 to 92 % | 22.0 MB |
| per-pixel inversion, 420v | 640x360 | 29.8 | 26 % | 9.3 MB |
| per-pixel inversion, 420v | 1280x720 | 29.7 | 41 % | 13.2 MB |

The same probe on the last synchronous commit (`6427caa73`), with the 4:2:0 modes absent because that commit has no 4:2:0 support:

| Build and compositor | Size | Frames a second | CPU | Peak resident memory |
| --- | --- | --- | --- | --- |
| library, no compositor | 640x360 | 30.0 | 11 % | 9.4 MB |
| library, no compositor | 1280x720 | 29.8 | 11 % | 9.3 MB |
| copy compositor, 32BGRA | 640x360 | 29.9 | 28 % | 11.1 MB |
| copy compositor, 32BGRA | 1280x720 | 29.8 | 53 % | 16.5 MB |
| per-pixel inversion, 32BGRA | 640x360 | 30.0 | 34 % | 11.1 MB |
| per-pixel inversion, 32BGRA | 1280x720 | 29.5, 29.6, 29.5 | 84 % | 16.4 MB |

Where the per-pixel 32BGRA mode at 1280x720 stands:

- The figure of 7.8 frames a second in the earlier table was a probe artefact. The probe was then compiled at the rule's `-Oz`, which
  makes its per-byte inversion loop take 43 ms a frame. With `-O3` the loop takes 26 ms. The same `-Oz` probe on the last
  synchronous commit delivers 21.6 frames a second, and on the code before the half-step rule below 17.3.
- Under that overload the current code dropped frames that were rendered, because a frame had to lie within three steps of the item's
  time, and a two-deep queue delivers later than that. A frame is now offered when no pending frame covers the item's time. This
  is the commit after the asynchronous composition, and it is what lifts the overloaded case.
- At `-O3` the mode holds 29.4 to 29.7 frames a second at 91 to 92 % CPU, where the synchronous commit holds 29.5 to 29.6 at 84 %.
  The frame rate loss was a rule of this pipeline, found by measurement: with two frames in flight a newer frame that covered the
  current time held back an older ready frame, and the older frame was superseded before it was shown (147 to 148 frames rendered,
  138 shown, at 27.7 frames a second). The rule now holds only while the covering frame started less than half a frame step ago,
  which keeps the paused-seek check (its current time does not move, so the rule still holds there) and shows the older frame when
  the covering one is late. The remaining difference is CPU: the compositor's loop takes 25.9 ms a call here and 24.5 ms in the
  synchronous commit. Moving the render queue onto the main queue did not remove it (25.3 ms), so thread contention between the two
  cores is not its cause; the cause is not found, and the CPU difference is an open item.

Stage times measured on the phone (`-O3` probe, per call, milliseconds; the library's own stage counters did not reach the output, so
the library stages are not timed):

| Stage | Synchronous commit | Current commit |
| --- | --- | --- |
| compositor call, per-pixel 32BGRA, 1280x720 | 25.2 | 26.7 |
| of which the loop over the pixels | 24.5 | 25.9 |
| of which the lock and unlock of the two buffers | 0.6 | 0.8 |
| of which the pool's buffer | 0.04 | 0.05 |
| compositor call, per-pixel 32BGRA, 640x360 | 6.9 | 7.2 |
| compositor call, copy 32BGRA, 1280x720 | 13.2 | 14.1 |

Two of the stages asked about are ruled out by the numbers. The pool's buffer costs 0.05 ms, so the pool is not the cost. The frames
rendered and shown match: 148 renders and 137 to 141 shown per 5 s run at 1280x720, with the difference those frames the application
did not read in time. No conversion runs for 32BGRA, as the render format and the requested format are the same.

The CPU difference at 640x360 (38 % against 34 % for per-pixel 32BGRA) is not explained by the compositor's loop, which takes 7.2 ms
against 6.9 ms per call. It is probably the same cause as at 1280x720, the render thread and the main thread sharing the cores, and is
not measured.

Memory is higher than in the synchronous commit at 1280x720: 21.8 MB against 16.5 MB for copy, 22.0 MB against 16.4 MB for per-pixel.
The render pool holds the two in-flight frames and the two ready frames, and the application's copy holds one more. The library adds
about 7 MB of resident memory when loaded and no CPU without a compositor.

### Converting between 32BGRA and 4:2:0

A conversion runs when the compositor's format and the format an output asks for differ. It works on blocks with NEON, and its
bytes are those of the scalar formula, also for odd sizes (`avfoundation_playback_compositor` checks both). Mean time a frame in
three runs of 60 conversions, where "before" is commit `b13aba65a`:

| Conversion | Size | Before | After |
| --- | --- | --- | --- |
| 32BGRA to 420v | 1280x720 | 86.3 ms | 9.5 ms |
| 420v to 32BGRA | 1280x720 | 63.2 ms | 15.8 ms |
| 420f to 420v (not changed) | 1280x720 | 14.8 ms | 14.8 ms |
| 32BGRA to 420v | 640x360 | 21.7 ms | 2.4 ms |
| 420v to 32BGRA | 640x360 | 15.9 ms | 4.0 ms |
| 420f to 420v (not changed) | 640x360 | 3.8 ms | 3.8 ms |

Playback at 1280x720 with a compositor that renders 32BGRA and an output that asks for 420v went from 6.3 to 27.7 frames a second,
at 98 and 94 % CPU. No frame was shown out of order.

The overloaded case (the `-Oz` probe inverting 32BGRA at 1280x720) is unchanged within the spread of the runs: 21.2 frames a second
against 20.7, in three alternating runs each.
