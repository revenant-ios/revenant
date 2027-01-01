# MusicKit for iOS 6

A module named `MusicKit`, built for `armv7-apple-ios6.1.3`, whose declarations are the ones of Apple's `MusicKit.swiftinterface`
for the types listed below, so a program written against Apple's module compiles with it unchanged. Its catalogue requests are
requests to `api.music.apple.com` over the Apple Music API, and its players stand on `MPMusicPlayerController`. It is
tracked by [#419](https://github.com/revenant-ios/revenant/issues/419).

## What is provided

| | |
| --- | --- |
| `MusicCatalogSearchRequest`, `MusicCatalogSearchResponse` | search over the catalogue, with `limit`, `offset` and `includeTopResults`; the response's songs, albums, artists, playlists, music videos, curators, radio shows, record labels, stations and top results |
| `MusicCatalogResourceRequest<T>` | `init(matching:equalTo:)`, `init(matching:memberOf:)` and `init()` for a `MusicCatalogTopLevelResourceRequesting` type (`Genre`); `limit`; `response()` |
| `MusicCatalogResourceResponse<T>` | `items`, `item(for:)` |
| `MusicItemCollection<T>` | a random-access collection, with `nextBatch(limit:)`, `hasNextBatch`, `title`, `+=`, and Codable as `{"data":[…],"next":…}` |
| `Song`, `Album`, `Artist`, `Playlist`, `MusicVideo`, `Station`, `Genre`, `Curator`, `RecordLabel`, `RadioShow`, `Track` | the listed properties, computed from the resource's `attributes` as the Apple Music API sends them; Codable over the resource object; no public initialiser |
| `Artwork`, `EditorialNotes`, `PreviewAsset`, `PlayParameters`, `ContentRating`, `AudioVariant` | the support types; `Artwork.url(width:height:)` fills `{w}` and `{h}`, and percent-encodes the braces of any other placeholder as Apple's does |
| `MusicDataRequest`, `MusicDataResponse`, `MusicDataRequest.Error` | a request to any URL with the developer token, a response with its data and HTTP response, and the API's error document as `Error` |
| `MusicAuthorization`, `MusicSubscription`, `MusicTokenRequestError`, `MusicTokenRequestOptions`, `MusicUserTokenProvider`, `MusicDeveloperTokenProvider`, `DefaultMusicTokenProvider` | the types of Apple's authorization and token API |
| `ApplicationMusicPlayer`, `SystemMusicPlayer`, `MusicPlayer`, `MusicPlayer.Queue` | see below |
| `MusicLibrary` | see below |

## The answers, and why

- **Authorization.** There is no Apple Music service on an iOS 6 device: no Music app to grant through and no account to sign in to. So
  `MusicAuthorization.currentStatus` and `request()` answer `.restricted`, the status Apple gives for an application the device does
  not let use the service, and `request()` does not prompt.
- **Subscription.** `MusicSubscription.current` answers a device with no subscription and no way to get one: the three flags are false.
- **User token.** `MusicUserTokenProvider.userToken(for:options:)` throws `MusicTokenRequestError.userNotSignedIn`, because no account
  exists on the device.
- **Library.** `MusicLibrary.add`, `createPlaylist` and `edit` throw `MusicLibrary.Error.permissionDenied`: no library exists that an
  application can write to.
- **Playback.** A queue holds catalogue items (`Song`, `MusicVideo`). Those cannot be played on iOS 6, so `prepareToPlay()` and `play()`
  throw `MusicTokenRequestError.userNotSignedIn` while the queue holds an entry. An empty queue passes the call to the controller.
  `SystemMusicPlayer` is the `MPMusicPlayerController.iPodMusicPlayer` and `ApplicationMusicPlayer` is
  `MPMusicPlayerController.applicationMusicPlayer`, so pause, stop, seek, skip and the playback time are the iOS 6 calls.
- **Storefront.** The Apple Music API needs a storefront. The release has no account to read one from, so it is the device's region
  (`NSLocale` `countryCode`, lower-cased). `MusicDataRequest.currentCountryCode` answers the same.
- **Developer token.** Apple's service supplies it to an application. Here the application supplies it: the Info.plist key
  `MusicKitDeveloperToken`, a JWT the application's team minted. Without it, requests throw
  `MusicTokenRequestError.developerTokenRequestFailed`. The module carries no private key, so none is placed in the bundle.

## Not provided

Each is absent from the module, so a program that uses one does not compile:

- relationships and loading them (`with(_:)`, the `MusicRelationshipProperty` and `MusicAttributeProperty` families, and the
  relationship properties such as `Song.albums`), and `MusicCatalogResourceRequest.properties`;
- charts (`MusicCatalogChartsRequest`), recently played, personal recommendations, search suggestions;
- the library queries (`MusicLibraryRequest`, `MusicLibrarySearchRequest`, the sectioned requests) and the library-only attributes
  (`libraryAddedDate`, `lastPlayedDate`, `playCount`, `startTime`, `endTime`, `isPreview`), which come from the library, not from the
  catalogue a request reads;
- `MusicSubscription.subscriptionUpdates`, `MusicPlayer.state` and `MusicPlayer.Queue`'s `ObservableObject` conformance (Combine),
  `ApplicationMusicPlayer.transition`, the queue's `Entry` start and end times and `currentEntry` (no catalogue entry can be the one
  playing, so it is nil), and the `startingAt:` arguments, which are accepted and not used;
- `Artwork.alternateText`, and `RadioShow.hostName`, whose JSON key was not confirmed against Apple's decoder;
- `Curator.Kind`: Apple's decoder refused the values tried in the sample, so the raw values were not confirmed. This module reads
  `editorial` and `external`, and a curator without `kind` is `.external`, which Apple's decoder also gives.

## How it is checked

The host suite `musickit_test` (in `tests/toolchain`) builds the module for macOS from `frameworks/Backports/src/MusicKit`, leaving out
`Player.swift` because `MediaPlayer` is not on macOS, and compiles one client, `frameworks/Backports/tests/MusicKit/Client/main.swift`,
against it and against Apple's `MusicKit` from the macOS SDK. Both clients decode the same JSON samples in `frameworks/Backports/tests/MusicKit`
and print the fields of each type, and the suite requires the two outputs to be equal. The client also type-checks the request calls of
the interface (`response()` is not run: it needs the network and a token).

Run by hand on the Mac, both compile, both run, and the outputs of the two clients are identical (76 lines, one fixture per type, the
collection, the search, the resource response, a sparse song, and a song without `id` that both refuse).

The module type-checks for `armv7-apple-ios6.0` with the swift-runtime and iOS 26.2 SDK of the shared store, `Player.swift` included,
with warnings only: `URL` and `URLRequest` are not `Sendable` in that release, so the `Sendable` conformances warn. This is a type-check,
not a build or a link, and no client has been built for armv7.

Not verified: the link and run on iOS 6, the `MPMusicPlayerController` calls on a device, the requests over the network, `nextBatch`,
and the Lua suite (its syntax was not checked by a Lua interpreter, and the host suite was not run through xmake: the steps it runs
were run by hand). The token is not tested.
