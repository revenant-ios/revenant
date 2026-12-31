# Photos on iOS 6

PhotosBackports maps the PhotoKit asset and image APIs to AssetsLibrary.

Authorization uses ALAssetsLibrary.authorizationStatus; library changes use ALAssetsLibraryChangedNotification.
Asset and collection fetches map saved photos, iTunes imports, albums, events, faces, and Photo Stream groups to
PHAsset, PHAssetCollection, and PHFetchResult. PHFetchOptions applies its predicate, sort descriptors, and fetch
limit to the fetched objects.

Image requests select the smallest available representation that meets the requested pixel size: aspectRatioThumbnail,
then fullScreenImage, then fullResolutionImage when the request exceeds the screen representation or asks for the
maximum size. A finite thumbnail request does not touch fullResolutionImage when a smaller representation is adequate.
requestImageData reads the selected asset representation in chunks. PHCachingImageManager prefetches through the same
request path and shares a 12 MiB least-recently-used decoded-image cache with PHImageManager; memory warnings clear it.

PHAssetResource exposes the default AssetsLibrary representation and reports whether that representation exists through
the locallyAvailable key. An iCloud-only Photo Stream asset cannot be downloaded by AssetsLibrary on
iOS 6. Image, image-data, video, and resource-data requests return an error when the local representation is absent.
The Photos change APIs refuse unsupported edits with a change error, including asset deletion, favorites, hidden state,
and asset metadata changes that AssetsLibrary cannot perform. Resource creation accepts one primary photo or video;
adjustment data and Live Photo pairings are unavailable.

requestLivePhotoForAsset fails with PHPhotosErrorRequestNotSupportedForAsset: a Live Photo needs iOS 9.1. cancelImageRequest
stops delivery of a request that has not yet been delivered, and the result carries PHImageCancelledKey.

PHAdjustmentData is the value an editing app keeps with an edit. It copies the format identifier and the format version when
it is initialized and keeps the data object itself, so a later change to the data is visible through it. Nil arguments are
stored as nil without an exception. The object has no setters and does not copy itself. The library of iOS 6 has no
adjustment data to deliver, and a change request still refuses to write it.

PHContentEditingOutput gives an edit the file it renders into. Its renderedContentURL is a new file, `render.<UUID>`, in a
PhotosEditing folder of the application's temporary directory; the folder is created when the output is initialized and the
file is not written until the application writes it. Each output has its own file in the same folder. A nil content editing
input raises NSInternalInconsistencyException, as the Photos framework does. The adjustmentData property is the value
set on it, nil at first. The iOS 17 members (defaultRenderedContentType, supportedRenderedContentTypes and
renderedContentURLForType:error:) are not implemented: they name UTType, a type iOS 6 does not have.

## Tests

The host tests cover representation selection and the cache's byte limit, eviction order, oversized objects and recency
on a hit. `frameworks/Backports/tests/photos_adjustment_test.lua` runs one program against the macOS Photos framework and
against the backport: the values, the copy of the strings, the shared data, the nil arguments and the plain initializer
must print the same lines. `frameworks/Backports/tests/photos_content_editing_output_test.lua` does the same for
PHContentEditingOutput: the file it names, its folder, the nil input and the adjustment data.

The runtime test `frameworks/Backports/tests/runtime/cases/photos_assets.m` creates and fetches a photo, checks its
local-availability result, requests a thumbnail, and verifies that a change observer can refetch its result. On the emulator
it fails at its first step: the guest does not reach assetsd, so AssetsLibrary grants no access.
