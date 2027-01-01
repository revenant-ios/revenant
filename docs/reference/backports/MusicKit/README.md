# MusicKit for iOS 6

A module named `MusicKit`, built for `armv7-apple-ios6.1.3`, whose declarations are those of Apple's `MusicKit.swiftinterface`,
so a program written against Apple's module compiles with it unchanged. The catalogue and the library are read from the Apple Music
API and from the device's media library; the players stand on `MPMusicPlayerController`. Tracked by
[#419](https://github.com/revenant-ios/revenant/issues/419).

## What is provided

| Area | Provided |
| --- | --- |
| Catalogue | `MusicCatalogSearchRequest` and its response (with top results); `MusicCatalogResourceRequest<T>` with `matching:equalTo:`, `matching:memberOf:`, `init()` for `Genre`, `properties`, `limit`; `MusicCatalogResourceResponse` with `items` and `item(for:)`; `MusicCatalogSearchSuggestionsRequest`; `MusicCatalogChartsRequest` and the charts |
| Relationships | every relationship and view property of Apple's interface (`Song.albums`, `Album.tracks`, `Artist.topSongs` and the rest), the extended attributes (`audioVariants`, `artistURL`), `MusicItem.with(_:)` and `with(_:preferredSource:)`; the parameters are `include=`, `views=` and `extend=` |
| Collections | `MusicItemCollection`: random access, `nextBatch(limit:)`, `hasNextBatch`, `title`, `+=`, Codable as `{"data":[...],"next":...}` |
| Items | `Song`, `Album`, `Artist`, `Playlist` (with `Playlist.Entry`), `MusicVideo`, `Station`, `Genre`, `Curator`, `RecordLabel`, `RadioShow`, `Track`; each with the properties of Apple's declarations, no public initialiser, and Codable over the resource object |
| Recently played and recommendations | `MusicRecentlyPlayedRequest` and `RecentlyPlayedMusicItem`; `MusicPersonalRecommendationsRequest` and its response |
| Library | `MusicLibraryRequest`, `MusicLibraryResponse`, `MusicLibrarySectionedRequest` (titled sections), `MusicLibrarySearchRequest`, the filter and sort protocols of each type, and the library-only attributes that the device has |
| Requests | `MusicDataRequest` and `MusicDataResponse`, with the error document mapped to `MusicDataRequest.Error` |
| Authorization | `MusicAuthorization`, `MusicSubscription` (and `subscriptionUpdates`), `MusicTokenRequestError`, `MusicTokenRequestOptions`, the token provider types |
| Players | `ApplicationMusicPlayer`, `SystemMusicPlayer`, `MusicPlayer` with `state` (an `ObservableObject`), `MusicPlayer.Queue` (an `ObservableObject`) and `MusicPlayer.Transition` |
| Library writes | `MusicLibrary.shared` with `add`, `createPlaylist` and `edit` |

## How the requests work

The token is the application's. `MusicDataRequest.tokenProvider` is Apple's public way to supply one: an application sets a
`MusicDeveloperTokenProvider` there, and every request carries its token as `Authorization: Bearer`. The default provider throws
`MusicTokenRequestError.developerTokenRequestFailed`, the error Apple gives when the developer token cannot be obtained, because
Apple's service issues it by the application's App ID and iOS 6 cannot reach that service.

Requests under `/v1/me/` carry the user token as `Music-User-Token`. `MusicUserTokenProvider.userToken(for:options:)` is not
overridable outside the module (Apple declares it non-`open`), so an application cannot supply one, and the default answer is
`MusicTokenRequestError.userNotSignedIn`, the answer for a device with no Apple Music account.

The storefront is the device's region (`NSLocale` country code, lower-cased). Apple's storefront comes from the account; with no
account on iOS 6, the region is the closest value the device holds. `MusicDataRequest.currentCountryCode` answers the same.

## Answers where iOS 6 lacks the service

- `MusicAuthorization.currentStatus` and `request()` answer `.restricted`: there is no Apple Music service to grant access to, and
  `request()` does not prompt.
- `MusicSubscription.current` answers a device with no subscription and no way to get one: the three flags are false.
- `MusicSubscription.subscriptionUpdates` is a sequence with no update to deliver, since nothing on iOS 6 can change a subscription.
- Playing a catalogue item (`Song`, `MusicVideo`) throws `MusicTokenRequestError.userNotSignedIn`, since the catalogue cannot be
  streamed without the account. An empty queue passes `play()` to the controller.
- `MusicLibrary.add`, `createPlaylist` and `edit` throw `MusicLibrary.Error.permissionDenied`: the Apple Music library cannot be
  written to.
- `ApplicationMusicPlayer` is `MPMusicPlayerController.applicationMusicPlayer` and `SystemMusicPlayer` is
  `MPMusicPlayerController.iPodMusicPlayer`; the state (`playbackStatus`, `repeatMode`, `shuffleMode`) reads and sets the controller,
  and the state publishes on the playback-state notification, the one change notification iOS 6 has for the controller.
- `ApplicationMusicPlayer.transition` is stored as set. iOS 6 has no crossfade, so it is not applied.

## The library

The library is read from `MPMediaQuery` with the property keys of iOS 3 and 4.2 only. The typed `MPMediaItem` accessors are iOS 7
and are not used. Per the iOS 6 headers:

- last played date and play count are read (`MPMediaItemPropertyLastPlayedDate`, `MPMediaItemPropertyPlayCount`);
- the date added is iOS 10 (`MPMediaItemPropertyDateAdded`) and is nil;
- the start and end times and the preview flag have no iOS 6 property and are nil and false;
- the track number (`MPMediaItemPropertyAlbumTrackNumber`) is iOS 7 and is nil;
- the downloaded filter is `MPMediaItemPropertyIsCloudItem` (iOS 6).

A filter on a related item (`filter(matching:contains:)` with a relation key path) is refused with `unsupportedRequest`: the device
library keeps no relations. The section filters and sort that apply to section types other than titled sections are not declared (see
the table below).

## What Apple's catalogue sends, and what the decoder reads

The keys were confirmed by decoding the same JSON with Apple's `MusicKit` on the Mac, and comparing the fields with ours:

- relationship names and kinds are the ones Apple's own property descriptions print (`Artist.topSongs` is the `top-songs` view,
  `Playlist.entries` reads `tracks`, `Playlist.radioShow` reads `curator`); a relation keeps only the elements of its own type;
- `Playlist.Entry` ids are the track id with an occurrence suffix (`5_0`, `5_1`), and positions are the array indices;
- `Artwork.alternateText` is the `alt` key; `Artwork.url(width:height:)` fills `{w}` and `{h}`, and leaves the other braces encoded as
  `%7B` and `%7D`, as Apple's does;
- the search response is `results`, its top results are `results.topResults`; `includeTopResults` defaults to false;
- suggestions take their top results from the `topResults` elements of the suggestion list, and keep the `terms` ones as suggestions;
- charts read the chart kinds `most-played`, `city-top` and `daily-global-top`, and the chart id is the kind's raw value;
- recently played subtitles: an album's artist, a playlist's curator, none for a station;
- recommendations read `title` and `reason` as `stringForDisplay`, `nextUpdateDate` as the refresh date, and `contents` as items.

Not confirmed:

- `RadioShow.hostName`: none of twenty-one candidate keys decoded on Apple's side, so the module reads `hostName` and it is unverified.
- `Curator.Kind`: Apple's decoder refused every string tried (`editorial`, `external`, `curator`, `personal`, and others), and accepts
  a curator with no `kind` as `.external`. The module reads `editorial` and `external`, which Apple refuses, so the two decoders differ
  on a curator whose kind is one of those strings.

## The interface, checked against Apple's

The host suite builds the module for iPhoneOS, dumps Apple's iOS `MusicKit` and ours with `swift-api-digester`, and diagnoses ours
against it. It fails on a difference that `frameworks/Backports/tests/MusicKit/api-gaps.txt` does not name, and on a name there that
the check no longer reports. These are the differences that remain:

| Difference | Reason |
| --- | --- |
| `Func MusicItemCollection.nextBatch(limit:) has generic signature change from <MusicItemType where MusicItemType : MusicKit.MusicItem> to <MusicItemType where MusicItemType : MusicKit.MusicItem, MusicItemType : Swift.Decodable>` | iOS 16 signature: MusicItemCollection.nextBatch is also declared for items that are not Decodable. Every catalogue item here is Decodable, so a page decodes from JSON; the unconstrained form would have no JSON to decode. |
| `Accessor MusicPlayer.State.playbackRate.Set() has been removed` | iOS 6 rate control: MPMusicPlayerController on iOS 6 has no playback rate to set, so the setter has nothing to apply; the getter reads play or pause. |
| `Constructor ApplicationMusicPlayer.Queue.init(album:startingAt:) has been removed` | iOS 16.4 initialiser: it takes the tracks or entries of an album or playlist that a with(_:) request loaded, with a start track; iOS 6 has no playback to start from that track. |
| `Constructor ApplicationMusicPlayer.Queue.init(playlist:startingAt:) has been removed` | iOS 16.4 initialiser: it takes the tracks or entries of an album or playlist that a with(_:) request loaded, with a start track; iOS 6 has no playback to start from that track. |
| `Constructor MusicPlayer.Queue.init(album:startingAt:) has been removed` | iOS 16.4 initialiser: it takes the tracks or entries of an album or playlist that a with(_:) request loaded, with a start track; iOS 6 has no playback to start from that track. |
| `Constructor MusicPlayer.Queue.init(playlist:startingAt:) has been removed` | iOS 16.4 initialiser: it takes the tracks or entries of an album or playlist that a with(_:) request loaded, with a start track; iOS 6 has no playback to start from that track. |
| `Func MusicLibrarySectionedRequest.filterSections(matching:contains:) has been removed` | Sections of library types (Album, Artist, and the rest) are not built from the device library; only titled sections are provided, so the section filters and sort that apply to those types are not declared. |
| `Func MusicLibrarySectionedRequest.filterSections(matching:equalTo:) has been removed` | Sections of library types (Album, Artist, and the rest) are not built from the device library; only titled sections are provided, so the section filters and sort that apply to those types are not declared. |
| `Func MusicLibrarySectionedRequest.filterSections(matching:memberOf:) has been removed` | Sections of library types (Album, Artist, and the rest) are not built from the device library; only titled sections are provided, so the section filters and sort that apply to those types are not declared. |
| `Func MusicLibrarySectionedRequest.filterSections(text:) has been removed` | Sections of library types (Album, Artist, and the rest) are not built from the device library; only titled sections are provided, so the section filters and sort that apply to those types are not declared. |
| `Func MusicLibrarySectionedRequest.sortSections(by:ascending:) has been removed` | Sections of library types (Album, Artist, and the rest) are not built from the device library; only titled sections are provided, so the section filters and sort that apply to those types are not declared. |
| `Struct MusicCatalogResourceRequestOption has been removed` | iOS 26.4 catalogue option: the API option this value names is not documented in the sources used here, so no option is sent. |
| `Var MusicCatalogResourceRequest.options has been removed` | iOS 26.4 catalogue option: the API option this value names is not documented in the sources used here, so no option is sent. |
| `Var MusicPlayer.Queue.affectsListeningHistory has been removed` | iOS 26.4 playback property: iOS 6 keeps no listening history the flag could affect. |
| `Class ApplicationMusicPlayer.Queue has removed conformance to Observable` | iOS 26.4 Observation: the Observation module is not on iOS 6, so the types conform to ObservableObject only. |
| `Class MusicPlayer.Queue has removed conformance to Observable` | iOS 26.4 Observation: the Observation module is not on iOS 6, so the types conform to ObservableObject only. |
| `Class MusicPlayer.State has removed conformance to Observable` | iOS 26.4 Observation: the Observation module is not on iOS 6, so the types conform to ObservableObject only. |

## Checks

The host suite `musickit_test` (in `tests/toolchain`) runs four things on the Mac:

- the comparison: one client (`frameworks/Backports/tests/MusicKit/Client/main.swift`) compiled against our module and against Apple's,
  decoding the same samples; the outputs must be equal;
- the requests: `frameworks/Backports/tests/MusicKit/Requests/main.swift` runs the real request paths against a stub `URLProtocol`
  that answers from the samples, with no network: paths, queries, headers, decoding, `nextBatch`, the error mapping and the token
  errors; its output is `Requests/expected.txt`;
- the library logic: `Library/main.swift` (built with testing enabled) runs the filter, sort and paging rules on synthetic songs;
  its output is `Library/expected.txt`;
- the interface: the digester check above.

The host suite runs through xmake only once the default store holds the packages its configuration asks for; see the report for the
packages that were missing. The module compiles for the host without the iOS-only files (`Player.swift`, `PlayerWitnesses.swift`, `LibraryMedia.swift`), which
need MediaPlayer and Combine on iOS.

## Not verified

- The armv7 link for iOS 6 and any run on a device. The whole module type-checks for `armv7-apple-ios6.0` with the store's
  swift-runtime, iOS 26.2 SDK and Combine (`-I` on its `iphoneos` folder and its `CombineHelpers` include), with only the `Sendable`
  warnings above; the iOS-only code is type-checked, not run.
- The library on a device and the player's notifications and controller calls.
- Requests over the network (the stub answers every request in the checks).
- `nextBatch` against the live service, and the token: no token is issued by a service here.
