import Foundation

extension Album: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Album, b: Album) -> Bool { a.resource == b.resource }
    public var description: String { "Album(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension Artist: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Artist, b: Artist) -> Bool { a.resource == b.resource }
    public var description: String { "Artist(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension Curator: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Curator, b: Curator) -> Bool { a.resource == b.resource }
    public var description: String { "Curator(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension Genre: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Genre, b: Genre) -> Bool { a.resource == b.resource }
    public var description: String { "Genre(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension MusicVideo: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: MusicVideo, b: MusicVideo) -> Bool { a.resource == b.resource }
    public var description: String { "MusicVideo(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension Playlist: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Playlist, b: Playlist) -> Bool { a.resource == b.resource }
    public var description: String { "Playlist(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension RadioShow: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: RadioShow, b: RadioShow) -> Bool { a.resource == b.resource }
    public var description: String { "RadioShow(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension RecordLabel: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: RecordLabel, b: RecordLabel) -> Bool { a.resource == b.resource }
    public var description: String { "RecordLabel(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension Song: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Song, b: Song) -> Bool { a.resource == b.resource }
    public var description: String { "Song(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension Station: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Station, b: Station) -> Bool { a.resource == b.resource }
    public var description: String { "Station(id: \(id.rawValue), name: \(name))" }
    public var debugDescription: String { description }
}

extension Track: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Track, b: Track) -> Bool {
        switch (a, b) {
        case let (.song(x), .song(y)): return x == y
        case let (.musicVideo(x), .musicVideo(y)): return x == y
        default: return false
        }
    }
    public var description: String { "Track(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension TitledSection {
    public static func == (a: TitledSection, b: TitledSection) -> Bool { a.title == b.title }
}

extension Artwork: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: Artwork, b: Artwork) -> Bool { a.attributes == b.attributes }
    public var description: String { "Artwork(\(maximumWidth)x\(maximumHeight))" }
    public var debugDescription: String { description }
}

extension EditorialNotes {
    public static func == (a: EditorialNotes, b: EditorialNotes) -> Bool {
        a.short == b.short && a.standard == b.standard && a.name == b.name && a.tagline == b.tagline
    }
}

extension PreviewAsset {
    public static func == (a: PreviewAsset, b: PreviewAsset) -> Bool {
        a.artwork == b.artwork && a.url == b.url && a.hlsURL == b.hlsURL
    }
}

extension PlayParameters {
    public static func == (a: PlayParameters, b: PlayParameters) -> Bool {
        a.id == b.id && a.kind == b.kind && a.isLibrary == b.isLibrary && a.catalogID == b.catalogID
            && a.libraryID == b.libraryID && a.deviceLocalID == b.deviceLocalID
    }
}

extension AudioVariant {
    public static func == (a: AudioVariant, b: AudioVariant) -> Bool { a.description == b.description }
}

extension ContentRating {
    public static func == (a: ContentRating, b: ContentRating) -> Bool { String(describing: a) == String(describing: b) }
}

extension Curator.Kind {
    public static func == (a: Curator.Kind, b: Curator.Kind) -> Bool { String(describing: a) == String(describing: b) }
}

extension Playlist.Kind {
    public static func == (a: Playlist.Kind, b: Playlist.Kind) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicPropertySource {
    public static func == (a: MusicPropertySource, b: MusicPropertySource) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicCatalogChartKind {
    public static func == (a: MusicCatalogChartKind, b: MusicCatalogChartKind) -> Bool { String(describing: a) == String(describing: b) }
}

extension MusicCatalogChartsResponse {
    public static func == (a: MusicCatalogChartsResponse, b: MusicCatalogChartsResponse) -> Bool {
        a.albumCharts == b.albumCharts && a.musicVideoCharts == b.musicVideoCharts && a.playlistCharts == b.playlistCharts && a.songCharts == b.songCharts
    }
}

extension MusicCatalogSearchResponse {
    public static func == (a: MusicCatalogSearchResponse, b: MusicCatalogSearchResponse) -> Bool {
        a.albums == b.albums && a.artists == b.artists && a.curators == b.curators && a.musicVideos == b.musicVideos
            && a.playlists == b.playlists && a.radioShows == b.radioShows && a.recordLabels == b.recordLabels
            && a.songs == b.songs && a.stations == b.stations && a.topResults == b.topResults
    }
}

extension MusicCatalogSearchResponse.TopResult: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: MusicCatalogSearchResponse.TopResult, b: MusicCatalogSearchResponse.TopResult) -> Bool {
        switch (a, b) {
        case let (.album(x), .album(y)): return x == y
        case let (.artist(x), .artist(y)): return x == y
        case let (.curator(x), .curator(y)): return x == y
        case let (.musicVideo(x), .musicVideo(y)): return x == y
        case let (.playlist(x), .playlist(y)): return x == y
        case let (.radioShow(x), .radioShow(y)): return x == y
        case let (.recordLabel(x), .recordLabel(y)): return x == y
        case let (.song(x), .song(y)): return x == y
        case let (.station(x), .station(y)): return x == y
        default: return false
        }
    }
    public var description: String { "TopResult(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension MusicCatalogSearchSuggestionsResponse {
    public static func == (a: MusicCatalogSearchSuggestionsResponse, b: MusicCatalogSearchSuggestionsResponse) -> Bool {
        a.suggestions == b.suggestions && a.topResults == b.topResults
    }
}

extension MusicCatalogSearchSuggestionsResponse.Suggestion {
    public static func == (a: MusicCatalogSearchSuggestionsResponse.Suggestion, b: MusicCatalogSearchSuggestionsResponse.Suggestion) -> Bool {
        a.searchTerm == b.searchTerm && a.displayTerm == b.displayTerm
    }
}

extension MusicLibraryResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicLibraryResponse(\(items.count) items)" }
    public var debugDescription: String { description }
}

extension MusicLibrarySearchResponse {
    public static func == (a: MusicLibrarySearchResponse, b: MusicLibrarySearchResponse) -> Bool {
        a.albums == b.albums && a.artists == b.artists && a.musicVideos == b.musicVideos && a.playlists == b.playlists
            && a.songs == b.songs && a.topResults == b.topResults
    }
    public var description: String { "MusicLibrarySearchResponse(songs: \(songs.count), albums: \(albums.count))" }
    public var debugDescription: String { description }
}

extension MusicLibrarySearchResponse.TopResult: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "TopResult(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension MusicLibrarySection: Equatable where SectionType: Equatable, MusicItemType: Equatable {
    public static func == (a: MusicLibrarySection<SectionType, MusicItemType>, b: MusicLibrarySection<SectionType, MusicItemType>) -> Bool {
        a.items == b.items && a.section == b.section
    }
}

extension MusicLibrarySection: Hashable where SectionType: Hashable, MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(items)
        hasher.combine(section)
    }
}

extension MusicLibrarySection: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicLibrarySection(\(items.count) items)" }
    public var debugDescription: String { description }
}

extension MusicLibrarySectionedResponse: Equatable where SectionType: Equatable, MusicItemType: Equatable {
    public static func == (a: MusicLibrarySectionedResponse<SectionType, MusicItemType>, b: MusicLibrarySectionedResponse<SectionType, MusicItemType>) -> Bool {
        a.sections == b.sections
    }
}

extension MusicLibrarySectionedResponse: Hashable where SectionType: Hashable, MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(sections)
    }
}

extension MusicLibrarySectionedResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicLibrarySectionedResponse(\(sections.count) sections)" }
    public var debugDescription: String { description }
}

extension MusicPersonalRecommendation: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: MusicPersonalRecommendation, b: MusicPersonalRecommendation) -> Bool { a.resource == b.resource }
    public var description: String { "MusicPersonalRecommendation(id: \(id.rawValue))" }
    public var debugDescription: String { description }
}

extension MusicPersonalRecommendation.Item: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: MusicPersonalRecommendation.Item, b: MusicPersonalRecommendation.Item) -> Bool {
        switch (a, b) {
        case let (.album(x), .album(y)): return x == y
        case let (.playlist(x), .playlist(y)): return x == y
        case let (.station(x), .station(y)): return x == y
        default: return false
        }
    }
    public var title: String {
        switch self {
        case .album(let item): return item.title
        case .playlist(let item): return item.name
        case .station(let item): return item.name
        }
    }
    public var subtitle: String? {
        switch self {
        case .album(let item): return item.artistName
        case .playlist(let item): return item.curatorName
        case .station: return nil
        }
    }
    public var description: String { "Item(id: \(id.rawValue))" }
    public var debugDescription: String { description }
}

extension MusicPersonalRecommendationsRequest {
    public static func == (a: MusicPersonalRecommendationsRequest, b: MusicPersonalRecommendationsRequest) -> Bool {
        a.limit == b.limit && a.offset == b.offset && a.ids == b.ids
    }
}

extension MusicPersonalRecommendationsResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public static func == (a: MusicPersonalRecommendationsResponse, b: MusicPersonalRecommendationsResponse) -> Bool {
        a.recommendations == b.recommendations
    }
    public var description: String { "MusicPersonalRecommendationsResponse(\(recommendations.count))" }
    public var debugDescription: String { description }
}

extension MusicRecentlyPlayedResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicRecentlyPlayedResponse(\(items.count) items)" }
    public var debugDescription: String { description }
}

extension MusicSubscription {
    public static func == (a: MusicSubscription, b: MusicSubscription) -> Bool {
        a.canPlayCatalogContent == b.canPlayCatalogContent && a.canBecomeSubscriber == b.canBecomeSubscriber
            && a.hasCloudLibraryEnabled == b.hasCloudLibraryEnabled
    }
}

extension MusicSubscription.Error: CustomStringConvertible {
    public var description: String { rawValue }
}

extension MusicTokenRequestError {
    public static func == (a: MusicTokenRequestError, b: MusicTokenRequestError) -> Bool { a.rawValue == b.rawValue }
}

extension Playlist.Entry {
    public static func == (a: Playlist.Entry, b: Playlist.Entry) -> Bool {
        a.trackID == b.trackID && a.occurrence == b.occurrence && a.placement == b.placement && a.attributes == b.attributes && a.item == b.item
    }
    public var description: String { "Entry(id: \(id.rawValue), position: \(position))" }
    public var debugDescription: String { description }
}

extension Playlist.Entry.Item {
    public static func == (a: Playlist.Entry.Item, b: Playlist.Entry.Item) -> Bool {
        switch (a, b) {
        case let (.song(x), .song(y)): return x == y
        case let (.musicVideo(x), .musicVideo(y)): return x == y
        default: return false
        }
    }
    public var description: String { "Item(id: \(id.rawValue))" }
    public var debugDescription: String { description }
}

extension RecentlyPlayedMusicItem {
    public static func == (a: RecentlyPlayedMusicItem, b: RecentlyPlayedMusicItem) -> Bool {
        switch (a, b) {
        case let (.album(x), .album(y)): return x == y
        case let (.playlist(x), .playlist(y)): return x == y
        case let (.station(x), .station(y)): return x == y
        default: return false
        }
    }
    public var description: String { "RecentlyPlayedMusicItem(id: \(id.rawValue), title: \(title))" }
    public var debugDescription: String { description }
}

extension MusicLibrarySearchResponse.TopResult: Codable {

    private enum TypeKey: String, CodingKey {
        case type
    }

    public init(from decoder: any Decoder) throws {
        let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
        switch type {
        case "albums": self = .album(try Album(from: decoder))
        case "artists": self = .artist(try Artist(from: decoder))
        case "music-videos": self = .musicVideo(try MusicVideo(from: decoder))
        case "playlists": self = .playlist(try Playlist(from: decoder))
        case "songs": self = .song(try Song(from: decoder))
        default:
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "TopResult cannot be decoded from type \(type)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .album(let item): try item.encode(to: encoder)
        case .artist(let item): try item.encode(to: encoder)
        case .musicVideo(let item): try item.encode(to: encoder)
        case .playlist(let item): try item.encode(to: encoder)
        case .song(let item): try item.encode(to: encoder)
        }
    }
}

extension Album: MusicLibrarySectionRequestable {}

extension Playlist: MusicLibraryAddable, MusicPlaylistAddable, MusicLibrarySectionRequestable {}

extension Song: MusicRecentlyPlayedRequestable {}

extension MusicVideo: MusicRecentlyPlayedRequestable, MusicLibraryAddable, MusicPlaylistAddable {}

extension Station: MusicPropertyContainer {}

extension Playlist.Entry: MusicLibraryAddable, MusicPlaylistAddable {}

extension Playlist.Entry: CustomDebugStringConvertible {}

extension PreviewAsset: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "PreviewAsset(url: \(url?.absoluteString ?? "nil"))" }
    public var debugDescription: String { description }
}

extension EditorialNotes: CustomStringConvertible, CustomDebugStringConvertible {
    public var debugDescription: String { description }
}

extension MusicCatalogChartsResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicCatalogChartsResponse(songs: \(songCharts.count), albums: \(albumCharts.count))" }
    public var debugDescription: String { description }
}

extension MusicCatalogResourceResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicCatalogResourceResponse(\(items.count) items)" }
    public var debugDescription: String { description }
}

extension MusicCatalogSearchResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicCatalogSearchResponse(songs: \(songs.count), albums: \(albums.count))" }
    public var debugDescription: String { description }
}

extension MusicCatalogSearchSuggestionsResponse: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "MusicCatalogSearchSuggestionsResponse(\(suggestions.count) suggestions)" }
    public var debugDescription: String { description }
}

extension MusicCatalogSearchSuggestionsResponse.Suggestion: CustomStringConvertible, CustomDebugStringConvertible {}

extension MusicLibrarySearchResponse: CustomStringConvertible, CustomDebugStringConvertible {}


extension MusicLibrarySearchResponse.TopResult {
    public static func == (a: MusicLibrarySearchResponse.TopResult, b: MusicLibrarySearchResponse.TopResult) -> Bool {
        switch (a, b) {
        case let (.album(x), .album(y)): return x == y
        case let (.artist(x), .artist(y)): return x == y
        case let (.musicVideo(x), .musicVideo(y)): return x == y
        case let (.playlist(x), .playlist(y)): return x == y
        case let (.song(x), .song(y)): return x == y
        default: return false
        }
    }
}

extension Album: MusicLibraryAddable, MusicPlaylistAddable {}

extension Artist: MusicLibrarySectionRequestable {}

extension Genre: MusicLibrarySectionRequestable, MusicPropertyContainer {}

extension Track: MusicLibraryAddable, MusicPlaylistAddable, MusicPropertyContainer, MusicRecentlyPlayedRequestable, PlayableMusicItem {}

extension RecentlyPlayedMusicItem: PlayableMusicItem {}

extension MusicCatalogChart: CustomStringConvertible, CustomDebugStringConvertible {}

extension Playlist.Entry: CustomStringConvertible {}

extension Playlist.Entry.Item: CustomStringConvertible, CustomDebugStringConvertible, MusicPropertyContainer {}

extension RecentlyPlayedMusicItem: CustomDebugStringConvertible {}

extension RecentlyPlayedMusicItem: CustomStringConvertible {}
