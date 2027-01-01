# Custom video compositors on AVAssetExportSession on iOS 6

iOS 6.1.3 has no `AVVideoCompositing` protocol, no asynchronous composition request and no render context, and its
`AVAssetExportSession` ignores a compositor class. The Backports library supplies them, and `AVAssetExportSession` runs a
composition that names a compositor class through its own pipeline. The reasons for this design are in
[the services explanation](../../../explanation/backports/avfoundation-services.md).

## What an application gets

| Name | Where | What it does |
| --- | --- | --- |
| `AVVideoComposition.customVideoCompositorClass` | `src/AVFoundation/AVVideoComposition+CustomCompositor9.m` | the compositor class the composition names. The value survives `copy` of the composition, which `AVAssetExportSession` makes when it is assigned. |
| `AVAsynchronousVideoCompositionRequest` | `src/AVFoundation/AVAsynchronousVideoCompositionRequest9.m` | `renderContext`, `compositionTime`, `sourceTrackIDs`, `sourceFrameByTrackID:`, `sourceSampleBufferByTrackID:`, `videoCompositionInstruction`, `finishWithComposedVideoFrame:`, `finishWithError:`, `finishCancelledRequest`. `sourceSampleDataTrackIDs` is empty and `sourceTimedMetadataByTrackID:` is not implemented. |
| `AVVideoCompositionRenderContext` | `src/AVFoundation/AVVideoCompositionRenderContext9.m` | `size`, `renderScale`, `renderTransform` (the scale of `renderScale`), `pixelAspectRatio` (1:1), `edgeWidths` (zero), `highQualityRendering` (NO), `videoComposition`, and `newPixelBuffer`, which takes a buffer from the writer's pool. |
| `AVAssetExportSession` export | `src/AVFoundation/AVAssetExportSession+CustomCompositor9.m` | `exportAsynchronouslyWithCompletionHandler:` runs the pipeline when the composition names a compositor class, and the system export otherwise. `status`, `error` and `progress` report the pipeline's state in that case. |

The compositor protocol is the iOS 9 one: `sourcePixelBufferAttributes`, `requiredPixelBufferAttributesForRenderContext`,
`renderContextChanged:`, `startVideoCompositionRequest:` and `cancelAllPendingVideoCompositionRequests`. The export calls them in that order.

## What the export pipeline does

1. Source frames come from one `AVAssetReaderTrackOutput` per track the instructions name (`requiredSourceTrackIDs`, or the
   `layerInstructions` of the system instruction, or every video track when neither is present), in 32BGRA.
2. For each instruction in order, the time advances by the composition's `frameDuration` (30 fps when it is unset) from the
   instruction's start to its end, clipped to the export's `timeRange`. A `timeRange` with zero duration means the whole asset.
3. For each time, an `AVAsynchronousVideoCompositionRequest` carries the current source frame and sample of each track, and the
   compositor is called. The export waits for the request's finish call. A request finished with an error ends the export with that
   error. A cancelled request produces no frame.
4. The composed buffer is appended to an `AVAssetWriterInputPixelBufferAdaptor` at the time relative to the export's start. Its pool
   is the render context's pool, so no buffer is allocated per frame.
5. Audio tracks are passed through (reader output with nil settings, writer input with nil settings), interleaved with the frames by
   the pull model: one serial queue serves both inputs through `requestMediaDataWhenReadyOnQueue:usingBlock:`.
6. The output is H.264 Baseline at the composition's `renderSize`, with an average bit rate of `width * height * 2 * fps`, in the
   session's `outputFileType`.

An export that writes no frame fails with an error in the `RevenantCompositionErrorDomain`; it does not report completion.

## What is not supported, and what happens

| Case | Result |
| --- | --- |
| a compositor that asks for a source pixel format other than 32BGRA | the export fails with an error that names the format |
| `audioMix` | not applied; the export reports no error for it |
| the session's `presetName` | not used; the output is the H.264 encoding above |
| `sourceTimedMetadataByTrackID:` | not implemented; the pipeline carries video and audio only |
| a composition without a render size | the export fails with an error naming the render size |
| playback through `AVPlayerItem.videoComposition` | not implemented; see the explanation page |

## Measurements on an iPhone 4S (iOS 6.1.3)

The measurements used a standalone armv7 program that linked the four sources above, a compositor that copies each source frame into a
pool buffer with the colours inverted, and a generated 640x480 clip at 30 fps, 30 seconds long (900 frames):

| Measure | Value |
| --- | --- |
| compositor requests | 900 |
| time | 17.8 s, 50.5 frames per second |
| peak resident memory | 5.9 MB (2.0 MB before the export) |
| the output | completed; the first output frame of the 320x240 clip below is the inverse of the source's (mean per-byte error 0.8 of 255) |

A 320x240, 3-second clip at 30 fps ran at 80.9 frames per second with 3.5 MB peak resident memory.

The benchmark target `AVFoundationCompositingBenchmark` (`frameworks/Backports/tests/AVFoundation/compositing_benchmark.m`) runs the same
export on a 640x480, 300-frame generated clip, and prints its frames per second and peak resident memory in a `COMPOSITING_BENCH` line.

## Host test

`frameworks/Backports/tests/avfoundation_compositing_export_test.lua` builds `frameworks/Backports/tests/AVFoundation/compositing_export_main.m`
twice: against the AVFoundation framework of macOS, and with the four sources. It generates a 64x48 clip, exports it with both, and requires:

- the same compositor requests (times and sizes) and the same output samples (their times, sorted);
- for each export, the first output frame decoded to BGRA has a mean within 12 of `255 - source mean`.

A control with the inversion removed from the backport build gives a mean of 93.7 where `255 - source mean` is 167.7, and the test fails.
