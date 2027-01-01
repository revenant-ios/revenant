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
| `AVAssetExportSession` export | `src/AVFoundation/AVAssetExportSession+CustomCompositor9.m` | `exportAsynchronouslyWithCompletionHandler:` runs the pipeline when the composition names a compositor class, and the system export otherwise. `status`, `error`, `progress` and `cancelExport` act on the pipeline in that case. |

The compositor protocol is the iOS 9 one: `sourcePixelBufferAttributes`, `requiredPixelBufferAttributesForRenderContext`,
`renderContextChanged:`, `startVideoCompositionRequest:` and `cancelAllPendingVideoCompositionRequests`.

## Lifetime, cancel and the handler

- The export keeps its session until the completion handler has run, so a caller that drops the session right after the export call
  still gets the handler. macOS does the same (measured).
- `cancelExport` on a running export calls the compositor's `cancelAllPendingVideoCompositionRequests`, finishes the pending request
  as cancelled, stops the reader and the writer, removes the output file, sets the status to Cancelled with no error, and calls the
  handler once. This matches macOS (measured: status 5, no error, one handler call, the compositor notified, no output file).
- A cancel after the export has finished changes nothing.

## What the export pipeline does

1. Source frames come from one `AVAssetReaderTrackOutput` per track the instructions name (`requiredSourceTrackIDs`, or the
   `layerInstructions` of the system instruction, or every video track when neither is present). The pixel format is the one the
   compositor asks for in `sourcePixelBufferAttributes`, and it defaults to 32BGRA.
2. For each instruction in order, the time advances by the composition's `frameDuration` (30 fps when it is unset) from the
   instruction's start to its end, clipped to the export's `timeRange`. A `timeRange` with zero duration means the whole asset.
3. For each time, an `AVAsynchronousVideoCompositionRequest` carries the current source frame and sample of each track, and the
   compositor is called. The export waits for the request's finish call. A request finished with an error ends the export with that
   error. A cancelled request produces no frame.
4. The composed buffer is appended to an `AVAssetWriterInputPixelBufferAdaptor` at the time relative to the export's start. The
   adaptor's pool is the render context's pool, so no buffer is allocated per frame. Its pixel format is the compositor's
   `requiredPixelBufferAttributesForRenderContext` format, which defaults to 32BGRA.
5. Audio: with one audio track and no `audioMix`, the samples pass through (reader and writer with nil settings). With an
   `audioMix`, or with more than one audio track, the reader uses an `AVAssetReaderAudioMixOutput` with the session's mix (or a mix
   that gives every track unit volume), and the writer encodes MPEG-4 AAC at 44.1 kHz, stereo, 128 kbit/s.
6. The reader's status is checked at each end of data: a reader that fails before the end fails the export with the reader's error,
   and the track outputs are drained before the final status check.
7. The output is H.264 Baseline at the composition's `renderSize`, with an average bit rate of `width * height * 2 * fps`, in the
   session's `outputFileType`. The session's `shouldOptimizeForNetworkUse` and `metadata` are copied to the writer (measured on macOS:
   the metadata is carried and `moov` comes before `mdat`).

An export that writes no frame fails with an error in the `RevenantCompositionErrorDomain`; it does not report completion.

## Formats

| Format | Source frames | Render (output) frames |
| --- | --- | --- |
| 32BGRA | yes | yes |
| 420v (`kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange`) | yes (measured: the compositor receives 420v) | yes |
| 420f (`kCVPixelFormatType_420YpCbCr8BiPlanarFullRange`) | yes | yes |

Any other format the compositor asks for fails the export with an error that names the format.

## What is not supported, and what happens

| Case | Result |
| --- | --- |
| a source or render format other than the three above | the export fails with an error that names the format |
| `presetName` | not used: the size comes from `renderSize`, and the bit rate and codec are the ones in step 7. Apple's preset-specific settings are not reproduced. |
| the output file already exists | the writer refuses it (`-11823`, Cannot Save), as macOS does |
| `sourceTimedMetadataByTrackID:` | not implemented; the pipeline carries video and audio only |
| a composition without a render size | the export fails with an error naming the render size |
| audio output format | always AAC stereo 44.1 kHz in the mix case; the channel count and rate of the source are not kept |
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

A 320x240, 3-second clip at 30 fps ran at 80.9 frames per second with 3.5 MB peak resident memory. These figures predate the fixes above,
and have not been measured again.

The benchmark target `AVFoundationCompositingBenchmark` (`frameworks/Backports/tests/AVFoundation/compositing_benchmark.m`) runs the same
export on a 640x480, 300-frame generated clip, and prints its frames per second and peak resident memory in a `COMPOSITING_BENCH` line.

## Host tests

- `avfoundation_compositing_export` builds `frameworks/Backports/tests/AVFoundation/compositing_export_main.m` twice, against the
  AVFoundation framework of macOS and with the four sources. It generates a 64x48 clip, exports it with both, and requires the same
  compositor requests, the same output samples, and a first frame that is the inverse of the source.
- `avfoundation_compositing_export_defects` runs `frameworks/Backports/tests/AVFoundation/compositing_export_defects_main.m` and
  requires the values recorded by the same program against the macOS framework: the dropped session's handler runs, the cancel
  outcome, a truncated input fails and leaves no file, a 420v compositor is served, a zero-volume mix is silent, two audio tracks come
  out as one track carrying the audible one, and metadata and `moov`-first survive. Against the sources before these fixes the same
  program fails seven checks: the handler never runs, the cancel does nothing, the truncated export completes, 420v is refused, the mix
  is ignored, the two-track export is wrong, and the metadata is lost.
