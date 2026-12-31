# PhotosUI on iOS 6

PhotosBackports provides `PHLivePhotoView`, the view that shows a Live Photo and plays its paired video.

A Live Photo is a still picture with a paired movie, a format of iOS 9.1. iOS 6 has no such pairs: the Photos backport
refuses `requestLivePhotoForAsset:` with a not-supported error, so no `PHLivePhoto` with a still or a movie is ever made on
iOS 6, and the view has nothing to show or to play. The class exists so that an application linked against it starts; the
answer for a view without a Live Photo is the answer Apple's view gives for a nil `livePhoto`.

- `livePhoto`, `delegate`, `muted` and `contentsRect` are stored and read back. `contentsRect` defaults to the whole view.
- `playbackGestureRecognizer` is a long-press recognizer that the view owns. It does nothing, since no video plays.
- `startPlaybackWithStyle:` and `stopPlayback` do nothing, and no delegate method is called, since no video exists to
  start or stop.
- `+livePhotoBadgeImageWithOptions:` returns a 36 by 18 point image for each option: a pill with `LIVE`, a translucent pill
  for `PHLivePhotoBadgeOptionsOverContent`, and `LIVE OFF` for `PHLivePhotoBadgeOptionsLiveOff`. Apple's badge is an
  asset of the PhotosUI framework that iOS 6 does not have, so this image is drawn with UIKit and differs from Apple's.

The view's `contentMode` is UIView's, because the iOS SDK declares that property only on macOS.

## What is open

Showing a Live Photo on iOS 6 needs a source of paired still and movie. AssetsLibrary on iOS 6 does not expose the paired
movie of a Live Photo, so the backport cannot build a `PHLivePhoto` from the library. Until a source exists, the view stays
empty and AVFoundation playback is not started.

## Tests

- `photos_live_photo_view` (runtime, emulator only): the class resolves, the stored properties read back, the playback
  gesture is a recognizer of the view, playback without a Live Photo changes nothing, and the three badge options give
  images of the badge size. Run with `REVENANT_RUNTIME_CASES=photos_live_photo_view xmake test -P . backports_runtime/photos_live_photo_view`
  in a `--tests=device` configuration, when no other emulator runs.

Status: the case is not passing yet. On the emulator its first six checks pass (the class, the stored properties, the
gesture, and playback that does nothing). The process then faults at 0x311150d6 while the badge image draws its text,
the same address at which the ContactsUI and Social cases fault. The cause is open; see the Social document.
