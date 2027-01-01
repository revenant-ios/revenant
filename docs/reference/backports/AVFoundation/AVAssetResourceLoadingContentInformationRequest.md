# AVAssetResourceLoadingContentInformationRequest

A class of iOS 7 and later. iOS 6.1.3 has no such class: the name does not occur in the class names of its dyld shared cache. The Backports library
defines it in `frameworks/Backports/src/AVFoundation/AVAssetResourceLoadingContentInformationRequest7.m`, so an application
compiled against the iOS 7 SDK can create and fill one on iOS 6.1.3.

## Members

| Selector | Type encoding | Behaviour |
| --- | --- | --- |
| `contentType`, `setContentType:` | `@` | a copy of the UTI set, `nil` by default |
| `contentLength`, `setContentLength:` | `q` | a `long long`, `0` by default |
| `isByteRangeAccessSupported`, `setByteRangeAccessSupported:` | `B` | `NO` by default |
| `allowedContentTypes` | `@` | `nil` |
| `renewalDate`, `setRenewalDate:` | `@` | a copy of the date set, `nil` by default |
| `isEntireLengthAvailableOnDemand`, `setEntireLengthAvailableOnDemand:` | `B` | `NO` by default; an iOS 16 member, stored as set |

The encodings are those of the AVFoundation framework on macOS. `allowedContentTypes` is `nil` for a plain request on macOS (measured), and
iOS 6.1.3 has no content key session that narrows the accepted types, so `nil` is the answer there.

## What the macOS framework does

Measured with a loader delegate on the macOS host (a custom scheme with generated media):

- The first request of a loader carries a content information request, with the data request `bytes=0-1`.
  The default values are: `contentType` nil, `contentLength` 0, `byteRangeAccessSupported` NO, `renewalDate` nil, `allowedContentTypes` nil.
- A later request of the same loader carries no content information request and a data request such as `bytes=0-4095`.
- A second asset with the same URL gets a content information request on its first request again: the request is per loader.
- A content information object that is not given by a loader (created with `alloc` and `init`) ignores its setters and answers
  `nil` or `0`. The backport stores the values on the object it creates, so this is a difference from the system for a standalone object.

## Status

- The class is defined and its members have the encodings of the macOS framework. The host suite checks that:
  `frameworks/Backports/tests/avfoundation_content_information_test.lua` runs `frameworks/Backports/tests/AVFoundation/content_information_main.m`
  against the AVFoundation framework and against the backport source, and requires the same lines. It runs in `xmake test -P .` as `backports/avfoundation_content_information`.
- A mismatched return type (`- (int)contentLength` in place of `long long`) makes the lines differ, which the suite reports.
- `AVAssetResourceLoadingRequest`'s `contentInformationRequest` still returns `nil` on iOS 6.1.3, so an application does not receive
  a content information request through its loader yet. The reason is in [the services explanation](../../../explanation/backports/avfoundation-services.md):
  the iOS 6.1.3 loader refused every response shape tried for a custom scheme.
