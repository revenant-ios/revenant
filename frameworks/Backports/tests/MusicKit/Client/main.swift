import Foundation
import CoreGraphics
import MusicKit

func text(_ value: String?) -> String { value ?? "nil" }

func text<T>(_ value: T?) -> String {
    guard let value else { return "nil" }
    return "\(value)"
}

func text(_ value: URL?) -> String { value?.absoluteString ?? "nil" }

func text(_ value: Date?) -> String {
    guard let value else { return "nil" }
    return "\(value)"
}

func text(_ value: CGColor?) -> String {
    guard let value else { return "nil" }
    return "\(value.components ?? [])"
}

func text(_ value: Artwork?) -> String {
    guard let artwork = value else { return "nil" }
    return "width=\(artwork.maximumWidth) height=\(artwork.maximumHeight) "
        + "bg=\(text(artwork.backgroundColor)) t1=\(text(artwork.primaryTextColor)) "
        + "t2=\(text(artwork.secondaryTextColor)) t3=\(text(artwork.tertiaryTextColor)) t4=\(text(artwork.quaternaryTextColor)) "
        + "url=\(text(artwork.url(width: 10, height: 20)))"
}

func text(_ notes: EditorialNotes?) -> String {
    guard let notes else { return "nil" }
    return "short=\(text(notes.short)) standard=\(text(notes.standard)) name=\(text(notes.name)) tagline=\(text(notes.tagline))"
}

func text(_ previews: [PreviewAsset]?) -> String {
    guard let previews else { return "nil" }
    return previews.map { "url=\(text($0.url)) hls=\(text($0.hlsURL))" }.joined(separator: "; ")
}

func text(_ variants: [AudioVariant]?) -> String {
    guard let variants else { return "nil" }
    return variants.map { "\($0)" }.joined(separator: ",")
}

func text(_ rating: ContentRating?) -> String {
    guard let rating else { return "nil" }
    return "\(rating)"
}

func show(_ song: Song) {
    print("title=\(song.title) artist=\(song.artistName) album=\(text(song.albumTitle)) artistURL=\(text(song.artistURL))")
    print("  artwork: \(text(song.artwork))")
    print("  attribution=\(text(song.attribution)) variants=\(text(song.audioVariants)) composer=\(text(song.composerName))")
    print("  rating=\(text(song.contentRating)) disc=\(text(song.discNumber)) duration=\(text(song.duration))")
    print("  notes: \(text(song.editorialNotes))")
    print("  genres=\(song.genreNames) hasLyrics=\(song.hasLyrics) adm=\(text(song.isAppleDigitalMaster)) isrc=\(text(song.isrc))")
    print("  movement count=\(text(song.movementCount)) name=\(text(song.movementName)) number=\(text(song.movementNumber))")
    print("  play: \(song.playParameters != nil)")
    print("  previews: \(text(song.previewAssets))")
    print("  release=\(text(song.releaseDate)) track=\(text(song.trackNumber)) url=\(text(song.url)) work=\(text(song.workName))")
}

func show(_ album: Album) {
    print("title=\(album.title) artist=\(album.artistName) artistURL=\(text(album.artistURL))")
    print("  artwork: \(text(album.artwork))")
    print("  variants=\(text(album.audioVariants)) rating=\(text(album.contentRating)) copyright=\(text(album.copyright))")
    print("  notes: \(text(album.editorialNotes))")
    print("  genres=\(album.genreNames) adm=\(text(album.isAppleDigitalMaster)) compilation=\(text(album.isCompilation)) complete=\(text(album.isComplete)) single=\(text(album.isSingle))")
    print("  play: \(album.playParameters != nil)")
    print("  label=\(text(album.recordLabelName)) release=\(text(album.releaseDate)) tracks=\(album.trackCount) upc=\(text(album.upc)) url=\(text(album.url))")
}

func show(_ artist: Artist) {
    print("name=\(artist.name) genres=\(text(artist.genreNames)) url=\(text(artist.url))")
    print("  artwork: \(text(artist.artwork))")
    print("  notes: \(text(artist.editorialNotes))")
}

func show(_ playlist: Playlist) {
    print("name=\(playlist.name) curator=\(text(playlist.curatorName)) chart=\(text(playlist.isChart)) kind=\(text(playlist.kind))")
    print("  short=\(text(playlist.shortDescription)) standard=\(text(playlist.standardDescription)) modified=\(text(playlist.lastModifiedDate))")
    print("  play: \(playlist.playParameters != nil)")
    print("  artwork: \(text(playlist.artwork)) url=\(text(playlist.url))")
}

func show(_ video: MusicVideo) {
    print("title=\(video.title) artist=\(video.artistName) album=\(text(video.albumTitle)) artistURL=\(text(video.artistURL))")
    print("  artwork: \(text(video.artwork))")
    print("  rating=\(text(video.contentRating)) duration=\(text(video.duration)) notes: \(text(video.editorialNotes))")
    print("  genres=\(video.genreNames) 4k=\(text(video.has4K)) hdr=\(text(video.hasHDR)) isrc=\(text(video.isrc))")
    print("  previews: \(text(video.previewAssets)) release=\(text(video.releaseDate)) track=\(text(video.trackNumber))")
    print("  url=\(text(video.url)) work=\(text(video.workName))")
}

func show(_ station: Station) {
    print("name=\(station.name) duration=\(text(station.duration)) live=\(station.isLive) url=\(text(station.url))")
    print("  notes: \(text(station.editorialNotes)) episode=\(text(station.episodeNumber)) provider=\(text(station.stationProviderName))")
    print("  play: \(station.playParameters != nil) artwork: \(text(station.artwork))")
}

func show(_ genre: Genre) {
    print("name=\(genre.name) parent=\(text(genre.parent.map { "\($0.id) \($0.name)" }))")
}

func show(_ curator: Curator) {
    print("name=\(curator.name) url=\(text(curator.url)) notes: \(text(curator.editorialNotes))")
    print("  artwork: \(text(curator.artwork))")
}

func show(_ label: RecordLabel) {
    print("name=\(label.name) url=\(text(label.url)) short=\(text(label.shortDescription)) standard=\(text(label.standardDescription))")
    print("  artwork: \(text(label.artwork))")
}

func show(_ radio: RadioShow) {
    print("name=\(radio.name) url=\(text(radio.url)) notes: \(text(radio.editorialNotes))")
    print("  artwork: \(text(radio.artwork))")
}

func load<T: Decodable>(_ directory: String, _ name: String, _ type: T.Type) -> T? {
    let url = URL(fileURLWithPath: directory).appendingPathComponent(name + ".json")
    do {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(type, from: data)
    } catch {
        print("\(name): decoding failed")
        return nil
    }
}

func showRelations(_ directory: String) {
    if let song = load(directory, "relations_song", Song.self) {
        print("relations song: albums=\(text(song.albums?.map { $0.title })) artists=\(text(song.artists?.map { $0.name })) station=\(text(song.station?.name)) composers=\(text(song.composers?.count)) videos=\(text(song.musicVideos?.count))")
    }
    if let artist = load(directory, "relations_artist", Artist.self) {
        print("relations artist: topSongs=\(text(artist.topSongs?.map { $0.title })) latest=\(text(artist.latestRelease?.title)) similar=\(text(artist.similarArtists?.map { $0.name })) albums=\(text(artist.albums?.map { $0.title })) singles=\(text(artist.singles?.count))")
    }
    if let playlist = load(directory, "relations_playlist", Playlist.self) {
        print("relations playlist: tracks=\(text(playlist.tracks?.map { $0.title })) curator=\(text(playlist.curator?.name)) radio=\(text(playlist.radioShow?.name)) featured=\(text(playlist.featuredArtists?.map { $0.name }))")
        for entry in playlist.entries ?? [] {
            print("  entry id=\(entry.id) position=\(entry.position) title=\(entry.title) artist=\(entry.artistName) duration=\(text(entry.duration)) item=\(entry.item.map { "\($0.id)" } ?? "nil")")
        }
    }
    if let label = load(directory, "relations_label", RecordLabel.self) {
        print("relations label: latest=\(text(label.latestReleases?.map { $0.title })) top=\(text(label.topReleases?.count))")
    }
    if let video = load(directory, "relations_video", MusicVideo.self) {
        print("relations video: songs=\(text(video.songs?.map { $0.title })) albums=\(text(video.albums?.count)) moreInGenre=\(text(video.moreInGenre?.map { $0.title }))")
    }
}

func showDiscovery(_ directory: String) {
    if let charts = load(directory, "charts", MusicCatalogChartsResponse.self) {
        print("charts: songs=\(charts.songCharts.count) albums=\(charts.albumCharts.count) videos=\(charts.musicVideoCharts.count) playlists=\(charts.playlistCharts.count)")
        for chart in charts.songCharts { print("  song chart id=\(chart.id) kind=\(chart.kind) title=\(chart.title) items=\(chart.items.map { $0.title })") }
        for chart in charts.albumCharts { print("  album chart id=\(chart.id) kind=\(chart.kind) title=\(chart.title) items=\(chart.items.map { $0.title })") }
        for chart in charts.musicVideoCharts { print("  video chart id=\(chart.id) kind=\(chart.kind) title=\(chart.title) items=\(chart.items.map { $0.title })") }
        for chart in charts.playlistCharts { print("  playlist chart id=\(chart.id) kind=\(chart.kind) title=\(chart.title) items=\(chart.items.map { $0.name })") }
    }
    if let recent = load(directory, "recent", MusicRecentlyPlayedResponse<RecentlyPlayedMusicItem>.self) {
        for item in recent.items { print("recent id=\(item.id) title=\(item.title) subtitle=\(text(item.subtitle)) artwork=\(text(item.artwork?.maximumWidth))") }
    }
    if let recommendations = load(directory, "recommendations", MusicPersonalRecommendationsResponse.self) {
        for recommendation in recommendations.recommendations {
            print("recommendation id=\(recommendation.id) title=\(text(recommendation.title)) reason=\(text(recommendation.reason)) refresh=\(text(recommendation.nextRefreshDate))")
            print("  albums=\(recommendation.albums.map { $0.title }) playlists=\(recommendation.playlists.count) stations=\(recommendation.stations.map { $0.name }) items=\(recommendation.items.map { $0.id })")
            print("  types=\(recommendation.types.count)")
        }
    }
    if let suggestions = load(directory, "suggestions", MusicCatalogSearchSuggestionsResponse.self) {
        print("suggestions: \(suggestions.suggestions.map { "\($0.searchTerm)|\($0.displayTerm)|\($0.id)" }) top=\(suggestions.topResults.map { $0.title })")
    }
}

func run(_ directory: String) {
    showDiscovery(directory)
    showRelations(directory)
    if let song = load(directory, "song", Song.self) { print("song:"); show(song) }
    if let song = load(directory, "song_sparse", Song.self) { print("song_sparse:"); show(song) }
    if load(directory, "song_no_id", Song.self) != nil { print("song_no_id: decoded") } else { print("song_no_id: refused") }
    if let album = load(directory, "album", Album.self) { print("album:"); show(album) }
    if let artist = load(directory, "artist", Artist.self) { print("artist:"); show(artist) }
    if let playlist = load(directory, "playlist", Playlist.self) { print("playlist:"); show(playlist) }
    if let video = load(directory, "music_video", MusicVideo.self) { print("music_video:"); show(video) }
    if let station = load(directory, "station", Station.self) { print("station:"); show(station) }
    if let genre = load(directory, "genre", Genre.self) { print("genre:"); show(genre) }
    if let curator = load(directory, "curator", Curator.self) { print("curator:"); show(curator) }
    if let label = load(directory, "record_label", RecordLabel.self) { print("record_label:"); show(label) }
    if let radio = load(directory, "radio_show", RadioShow.self) { print("radio_show:"); show(radio) }
    if let collection = load(directory, "song_collection", MusicItemCollection<Song>.self) {
        print("song_collection: count=\(collection.count) hasNextBatch=\(collection.hasNextBatch) title=\(text(collection.title))")
        for song in collection { print("  \(song.id) \(song.title)") }
        print("  first=\(text(collection.first?.title)) last=\(text(collection.last?.title)) index1=\(text(collection[1].title))")
    }
    if let search = load(directory, "search", MusicCatalogSearchResponse.self) {
        print("search: songs=\(search.songs.count) albums=\(search.albums.count) artists=\(search.artists.count) playlists=\(search.playlists.count) videos=\(search.musicVideos.count) top=\(search.topResults.count)")
        for song in search.songs { print("  song \(song.title)") }
        for album in search.albums { print("  album \(album.title)") }
        for video in search.musicVideos { print("  video \(video.title)") }
        for top in search.topResults { print("  top \(top.title) \(top.id)") }
    }
    if let search = load(directory, "search_empty", MusicCatalogSearchResponse.self) {
        print("search_empty: songs=\(search.songs.count) top=\(search.topResults.count) hasNextBatch=\(search.songs.hasNextBatch)")
    }
    if let resource = load(directory, "resource", MusicCatalogResourceResponse<Song>.self) {
        print("resource: count=\(resource.items.count) first=\(text(resource.items.first?.title))")
    }
}

func compileOnly() async throws {
    var request = MusicCatalogSearchRequest(term: "x", types: [Song.self, Album.self])
    request.limit = 5
    request.offset = 1
    request.includeTopResults = true
    let response = try await request.response()
    for song in response.songs {
        print(song.title, song.artwork?.url(width: 10, height: 10) as Any)
    }
    let one = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID("1"))
    _ = try await one.response().items.first
    let byISRC = MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: "USABC1234567")
    _ = try await byISRC.response()
    let many = MusicCatalogResourceRequest<Album>(matching: \.id, memberOf: [MusicItemID("1"), MusicItemID("2")])
    _ = try await many.response()
    var next = try await response.songs.nextBatch(limit: 2)
    next = try await next?.nextBatch()
    _ = next?.count
    let status: MusicAuthorization.Status = await MusicAuthorization.request()
    _ = status
    _ = MusicAuthorization.currentStatus
    let subscription = try await MusicSubscription.current
    _ = subscription.canPlayCatalogContent
    _ = try await MusicDataRequest(urlRequest: URLRequest(url: URL(string: "https://example.com")!)).response().data
}

let arguments = CommandLine.arguments
if arguments.count > 1 {
    run(arguments[1])
}
