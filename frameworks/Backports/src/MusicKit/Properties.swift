import Foundation

enum RevenantPropertyParameter: Hashable, Sendable {
    case none
    case include
    case views
    case extend
}

enum MusicRelationshipPropertyKind: Sendable {
    case model
    case association
}

public class AnyMusicProperty: Equatable, Hashable, @unchecked Sendable {

    let name: String
    let parameter: RevenantPropertyParameter

    init(name: String, parameter: RevenantPropertyParameter) {
        self.name = name
        self.parameter = parameter
    }

    public static func == (left: AnyMusicProperty, right: AnyMusicProperty) -> Bool {
        left.name == right.name && left.parameter == right.parameter
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(parameter)
    }
}

public class PartialMusicProperty<Root>: AnyMusicProperty, @unchecked Sendable {}

public class PartialMusicAsyncProperty<Root>: PartialMusicProperty<Root>, @unchecked Sendable {}

@_inheritsConvenienceInitializers public class MusicAttributeProperty<Root, Value>: PartialMusicProperty<Root>, CustomStringConvertible, @unchecked Sendable where Value: Decodable {

    init(_ name: String) {
        super.init(name: name, parameter: .none)
    }

    public var description: String {
        "MusicAttributeProperty<\(Root.self), \(Value.self)>(\"\(name)\")"
    }
}

@_inheritsConvenienceInitializers public class MusicExtendedAttributeProperty<Root, Value>: PartialMusicAsyncProperty<Root>, CustomStringConvertible, @unchecked Sendable where Value: Decodable {

    init(_ name: String) {
        super.init(name: name, parameter: .extend)
    }

    public var description: String {
        "MusicExtendedAttributeProperty<\(Root.self), \(Value.self)>(\"\(name)\")"
    }
}

@_inheritsConvenienceInitializers public class MusicRelationshipProperty<Root, RelatedMusicItemType>: PartialMusicAsyncProperty<Root>, CustomStringConvertible, @unchecked Sendable where RelatedMusicItemType: MusicItem & Decodable {

    let kind: MusicRelationshipPropertyKind

    init(_ name: String, kind: MusicRelationshipPropertyKind = .model) {
        self.kind = kind
        super.init(name: name, parameter: kind == .model ? .include : .views)
    }

    public var description: String {
        let suffix = kind == .association ? ", kind: .association" : ""
        return "MusicRelationshipProperty<\(Root.self), \(RelatedMusicItemType.self)>(\"\(name)\"\(suffix))"
    }
}

public enum MusicPropertySource: CaseIterable, Codable, Equatable, Hashable, Sendable {
    case catalog
    case library

    public static var allCases: [MusicPropertySource] {
        [.catalog, .library]
    }

    private static let names: [(MusicPropertySource, String)] = [(.catalog, "catalog"), (.library, "library")]

    public init(from decoder: any Decoder) throws {
        self = try RevenantRawTable.decode(decoder, MusicPropertySource.names, "MusicPropertySource")
    }

    public func encode(to encoder: any Encoder) throws {
        try RevenantRawTable.encode(self, MusicPropertySource.names, encoder)
    }
}

public protocol MusicPropertyContainer {
    func with(_ properties: [PartialMusicAsyncProperty<Self>]) async throws -> Self
    func with(_ properties: [PartialMusicAsyncProperty<Self>], preferredSource: MusicPropertySource) async throws -> Self
    func with(_ properties: PartialMusicAsyncProperty<Self>..., preferredSource: MusicPropertySource) async throws -> Self
}

extension MusicPropertyContainer {

    public func with(_ properties: PartialMusicAsyncProperty<Self>...) async throws -> Self {
        try await with(properties)
    }
}

extension MusicItem where Self: MusicPropertyContainer & Decodable {

    public func with(_ properties: [PartialMusicAsyncProperty<Self>]) async throws -> Self {
        try await with(properties, preferredSource: .catalog)
    }

    public func with(_ properties: [PartialMusicAsyncProperty<Self>], preferredSource: MusicPropertySource) async throws -> Self {
        let properties = properties.map { $0 as AnyMusicProperty }
        return try await RevenantPropertyLoader.load(self, properties: properties, source: preferredSource)
    }

    public func with(_ properties: PartialMusicAsyncProperty<Self>..., preferredSource: MusicPropertySource) async throws -> Self {
        try await with(properties, preferredSource: preferredSource)
    }
}

enum RevenantPropertyLoader {

    static func load<Item: MusicItem & Decodable>(_ item: Item, properties: [AnyMusicProperty], source: MusicPropertySource) async throws -> Item {
        guard let catalog = Item.self as? RevenantCatalogResource.Type else { throw RevenantMusicError.unsupportedRequest }
        let query = RevenantPropertyLoader.query(properties)
        let data: Data
        switch source {
        case .catalog:
            let path = RevenantMusicTransport.catalogPath("\(catalog.catalogName)/\(item.id.rawValue)", storefront: try RevenantMusicTransport.storefront())
            data = try await RevenantMusicTransport.fetch(path: path, query: query)
        case .library:
            data = try await RevenantMusicTransport.fetch(path: "/v1/me/library/\(catalog.catalogName)/\(item.id.rawValue)", query: query, account: true)
        }
        guard let loaded = try JSONDecoder().decode(MusicCatalogResourceResponse<Item>.self, from: data).items.first else {
            throw RevenantMusicError.notFound
        }
        return loaded
    }

    static func query(_ properties: [AnyMusicProperty]) -> [URLQueryItem] {
        var include: [String] = []
        var views: [String] = []
        var extend: [String] = []
        for property in properties {
            switch property.parameter {
            case .none: break
            case .include: include.append(property.name)
            case .views: views.append(property.name)
            case .extend: extend.append(property.name)
            }
        }
        var items: [URLQueryItem] = []
        if !include.isEmpty { items.append(URLQueryItem(name: "include", value: include.joined(separator: ","))) }
        if !views.isEmpty { items.append(URLQueryItem(name: "views", value: views.joined(separator: ","))) }
        if !extend.isEmpty { items.append(URLQueryItem(name: "extend", value: extend.joined(separator: ","))) }
        return items
    }
}

extension PartialMusicProperty where Root == Album {
    public static var artists: MusicRelationshipProperty<Album, Artist> { MusicRelationshipProperty("artists") }
    public static var genres: MusicRelationshipProperty<Album, Genre> { MusicRelationshipProperty("genres") }
    public static var tracks: MusicRelationshipProperty<Album, Track> { MusicRelationshipProperty("tracks") }
    public static var recordLabels: MusicRelationshipProperty<Album, RecordLabel> { MusicRelationshipProperty("record-labels") }
    public static var appearsOn: MusicRelationshipProperty<Album, Playlist> { MusicRelationshipProperty("appears-on", kind: .association) }
    public static var otherVersions: MusicRelationshipProperty<Album, Album> { MusicRelationshipProperty("other-versions", kind: .association) }
    public static var relatedAlbums: MusicRelationshipProperty<Album, Album> { MusicRelationshipProperty("related-albums", kind: .association) }
    public static var relatedVideos: MusicRelationshipProperty<Album, MusicVideo> { MusicRelationshipProperty("related-videos", kind: .association) }
    public static var audioVariants: MusicExtendedAttributeProperty<Album, [AudioVariant]> { MusicExtendedAttributeProperty("audioVariants") }
    public static var artistURL: MusicExtendedAttributeProperty<Album, URL> { MusicExtendedAttributeProperty("artistUrl") }
}

extension PartialMusicProperty where Root == Artist {
    public static var albums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("albums") }
    public static var genres: MusicRelationshipProperty<Artist, Genre> { MusicRelationshipProperty("genres") }
    public static var musicVideos: MusicRelationshipProperty<Artist, MusicVideo> { MusicRelationshipProperty("music-videos") }
    public static var playlists: MusicRelationshipProperty<Artist, Playlist> { MusicRelationshipProperty("playlists") }
    public static var station: MusicRelationshipProperty<Artist, Station> { MusicRelationshipProperty("station") }
    public static var appearsOnAlbums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("appears-on-albums", kind: .association) }
    public static var compilationAlbums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("compilation-albums", kind: .association) }
    public static var featuredAlbums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("featured-albums", kind: .association) }
    public static var featuredPlaylists: MusicRelationshipProperty<Artist, Playlist> { MusicRelationshipProperty("featured-playlists", kind: .association) }
    public static var fullAlbums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("full-albums", kind: .association) }
    public static var latestRelease: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("latest-release", kind: .association) }
    public static var liveAlbums: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("live-albums", kind: .association) }
    public static var similarArtists: MusicRelationshipProperty<Artist, Artist> { MusicRelationshipProperty("similar-artists", kind: .association) }
    public static var singles: MusicRelationshipProperty<Artist, Album> { MusicRelationshipProperty("singles", kind: .association) }
    public static var topMusicVideos: MusicRelationshipProperty<Artist, MusicVideo> { MusicRelationshipProperty("top-music-videos", kind: .association) }
    public static var topSongs: MusicRelationshipProperty<Artist, Song> { MusicRelationshipProperty("top-songs", kind: .association) }
}

extension PartialMusicProperty where Root == Curator {
    public static var playlists: MusicRelationshipProperty<Curator, Playlist> { MusicRelationshipProperty("playlists") }
}

extension PartialMusicProperty where Root == MusicVideo {
    public static var albums: MusicRelationshipProperty<MusicVideo, Album> { MusicRelationshipProperty("albums") }
    public static var artists: MusicRelationshipProperty<MusicVideo, Artist> { MusicRelationshipProperty("artists") }
    public static var genres: MusicRelationshipProperty<MusicVideo, Genre> { MusicRelationshipProperty("genres") }
    public static var songs: MusicRelationshipProperty<MusicVideo, Song> { MusicRelationshipProperty("songs") }
    public static var moreByArtist: MusicRelationshipProperty<MusicVideo, MusicVideo> { MusicRelationshipProperty("more-by-artist", kind: .association) }
    public static var moreInGenre: MusicRelationshipProperty<MusicVideo, MusicVideo> { MusicRelationshipProperty("more-in-genre", kind: .association) }
    public static var artistURL: MusicExtendedAttributeProperty<MusicVideo, URL> { MusicExtendedAttributeProperty("artistUrl") }
}

extension PartialMusicProperty where Root == Playlist {
    public static var tracks: MusicRelationshipProperty<Playlist, Track> { MusicRelationshipProperty("tracks") }
    public static var featuredArtists: MusicRelationshipProperty<Playlist, Artist> { MusicRelationshipProperty("featured-artists", kind: .association) }
    public static var moreByCurator: MusicRelationshipProperty<Playlist, Playlist> { MusicRelationshipProperty("more-by-curator", kind: .association) }
    public static var curator: MusicRelationshipProperty<Playlist, Curator> { MusicRelationshipProperty("curator") }
    public static var entries: MusicRelationshipProperty<Playlist, Playlist.Entry> { MusicRelationshipProperty("tracks") }
    public static var radioShow: MusicRelationshipProperty<Playlist, RadioShow> { MusicRelationshipProperty("curator") }
}

extension PartialMusicProperty where Root == RadioShow {
    public static var playlists: MusicRelationshipProperty<RadioShow, Playlist> { MusicRelationshipProperty("playlists") }
}

extension PartialMusicProperty where Root == RecordLabel {
    public static var latestReleases: MusicRelationshipProperty<RecordLabel, Album> { MusicRelationshipProperty("latest-releases", kind: .association) }
    public static var topReleases: MusicRelationshipProperty<RecordLabel, Album> { MusicRelationshipProperty("top-releases", kind: .association) }
}

extension PartialMusicProperty where Root == Song {
    public static var albums: MusicRelationshipProperty<Song, Album> { MusicRelationshipProperty("albums") }
    public static var artists: MusicRelationshipProperty<Song, Artist> { MusicRelationshipProperty("artists") }
    public static var genres: MusicRelationshipProperty<Song, Genre> { MusicRelationshipProperty("genres") }
    public static var station: MusicRelationshipProperty<Song, Station> { MusicRelationshipProperty("station") }
    public static var composers: MusicRelationshipProperty<Song, Artist> { MusicRelationshipProperty("composers") }
    public static var musicVideos: MusicRelationshipProperty<Song, MusicVideo> { MusicRelationshipProperty("music-videos") }
    public static var audioVariants: MusicExtendedAttributeProperty<Song, [AudioVariant]> { MusicExtendedAttributeProperty("audioVariants") }
    public static var artistURL: MusicExtendedAttributeProperty<Song, URL> { MusicExtendedAttributeProperty("artistUrl") }
}
