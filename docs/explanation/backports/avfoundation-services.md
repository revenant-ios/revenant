# AVFoundation services that iOS 6.1.3 lacks: what the image has and what was measured

This page records the measurements behind the AVFoundation services in the Backports library (issue #397): the content information
of `AVAssetResourceLoader`, custom video compositing, and the legible and timed metadata outputs. It says what iOS 6.1.3 offers,
what was measured on macOS and on the 6.1.3 emulator, and what is still open.

## What the 6.1.3 image contains

The class names of the iOS 6.1.3 dyld shared cache (`rootfs/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7` in the
`iphoneos-firmware` package) were read with `strings`. This shows which class names occur in the cache; it does not list the methods
of each class.

| Present in the cache | Absent from the cache |
| --- | --- |
| `AVAssetResourceLoadingRequest`, `AVAssetResourceLoader` | `AVAssetResourceLoadingContentInformationRequest` |
| `AVVideoComposition`, `AVMutableVideoComposition`, `AVVideoCompositionInstruction`, `AVVideoCompositionLayerInstruction` | `AVVideoCompositing` |
| `AVAssetExportSession`, `AVAssetImageGenerator`, `AVAssetReaderVideoCompositionOutput` | `AVAsynchronousVideoCompositionRequest`, `AVVideoCompositionRenderContext` |
| `AVPlayerItemVideoOutput`, `AVPlayerItemOutput` (its category methods), `AVSynchronizedLayer` | the `customVideoCompositorClass` selector |
| `AVTimedMetadataGroup`, `AVMetadataItem` | `AVPlayerItemLegibleOutput`, `AVPlayerItemMetadataOutput` |

The absent names are absent from the cache strings. The survey does not prove that a name is unused by the image, so each absent
class has to be treated as missing and implemented, which the backports do.

## Content information: what macOS sends

On the macOS host, a loader delegate receives these requests for a custom scheme with generated media:

1. `bytes=0-1`, with a content information request and a data request. The content information starts with `contentType` nil,
   `contentLength` 0, `byteRangeAccessSupported` NO, `renewalDate` nil and `allowedContentTypes` nil.
2. `bytes=0-N`, with no content information request. The asset loads, and `duration` reports `loaded` (status 2) for a file with an `ftyp` and a `moov` box.

A second asset on the same URL gets the content information request again. Content information is therefore per loader, and the
request itself does not name its loader.

## Content information: what iOS 6.1.3 sends and accepts

Each run below ran on the 6.1.3 emulator (`iPhone4,1`, 10B329) through a runtime case that installs a loader delegate for a custom
scheme and records each request. The content information request is absent on every run, because the class is absent.

| Run | Media | Responses tried | Result |
| --- | --- | --- | --- |
| 1 | 4096 bytes, zeros after an `ftyp` | 200 with `Content-Length` 4096, 2 bytes delivered | one request (`bytes=0-1`), then `duration` failed: `AVFoundationErrorDomain -11850`, underlying `-12939` ("The server is not correctly configured.") |
| 2 | the same | 206 with `Content-Range` | the same result |
| 3 | the same | 8 shapes: 200 and 206, `Content-Length` of the resource or of the part, `Content-Range`, `Accept-Ranges`; delivery by `finishLoadingWithResponse:data:redirect:`, by `setResponse:` with `respondWithData:` and `finishLoading`, and by `respondWithData:` with `finishLoadingWithResponse:data:nil` | one request in each case, then `-11850`, and `-1` for the last delivery path |
| 4 | a synthetic MP4 of 136 bytes: `ftyp`, and `moov` with an `mvhd` of duration 2 s (built by the test) | 5 shapes, as in run 3 | one request in each case, then `-11850`, and no duration |
| 5 | the same 4096 bytes | `NSURLResponse` (not an HTTP response) with the resource length; a finish after a 0.2 s delay | one request in each case; `-11850` for the `NSURLResponse`, `-1` for the delayed finish |

The macOS host loads the same 136-byte file with two requests and status 2. The iOS 6.1.3 loader therefore stops after the first
response in every shape tried, while the macOS loader continues. No run showed a second request, so the failure lies in how the
first response is accepted, and the cause is not known. Open: which response fields the loader reads, whether it expects the
MIME type in another form, and what the error path checks. The 6.1.3 AVFoundation binary is not in the firmware package as a file
(it is in the dyld shared cache), and no extractor is installed, so the loader's finish path has not been read.

The probe cases are kept out of the tree. They are reproducible from the notes above and from the runtime harness
(`frameworks/Backports/tests/runtime/`).

## Content information: what is implemented

The content information class is implemented (`frameworks/Backports/src/AVFoundation/AVAssetResourceLoadingContentInformationRequest7.m`),
with the members of the macOS framework and its host suite. `AVAssetResourceLoadingRequest`'s `contentInformationRequest` still returns `nil` on iOS 6.1.3:
until the loader accepts a response for a custom scheme, handing the application an object whose values cannot reach the loader would be a no-op.

## Video compositing and metadata outputs

Not started beyond the survey above. On iOS 6.1.3 the composition instructions and `AVPlayerItemVideoOutput` exist, but there is
no `AVVideoCompositing` protocol and no request or render context, so a custom compositor class cannot be attached through the system.
Decoding is also unverified on the emulator, which cannot decode video, so a compositing path must be tested on a device.
The legible and metadata outputs are absent entirely.
