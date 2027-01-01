import Foundation

public protocol MusicCatalogSearchable: MusicItem {}

enum RevenantMusicError: Swift.Error {
    case unsupportedRequest
    case notFound

    static func filterText(_ value: Any) -> String {
        if let text = value as? String { return text }
        if let id = value as? MusicItemID { return id.rawValue }
        return String(describing: value)
    }
}

public struct MusicCatalogSearchRequest {

    public let term: String
    public var types: [any MusicCatalogSearchable.Type]
    public var limit: Int?
    public var offset: Int?
    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, visionOS 1.0, *)
    public var includeTopResults: Bool

    public init(term: String, types: [any MusicCatalogSearchable.Type]) {
        self.term = term
        self.types = types
        self.limit = nil
        self.offset = nil
        self.includeTopResults = false
    }

    public func response() async throws -> MusicCatalogSearchResponse {
        let names = types.compactMap { ($0 as? RevenantCatalogResource.Type)?.catalogName }
        guard names.count == types.count else { throw RevenantMusicError.unsupportedRequest }
        var query = [URLQueryItem(name: "term", value: term), URLQueryItem(name: "types", value: names.joined(separator: ","))]
        if let limit { query.append(URLQueryItem(name: "limit", value: String(limit))) }
        if let offset { query.append(URLQueryItem(name: "offset", value: String(offset))) }
        if includeTopResults { query.append(URLQueryItem(name: "with", value: "topResults")) }
        let path = RevenantMusicTransport.catalogPath("search", storefront: try RevenantMusicTransport.storefront())
        let data = try await RevenantMusicTransport.fetch(path: path, query: query)
        return try JSONDecoder().decode(MusicCatalogSearchResponse.self, from: data)
    }
}

public struct MusicCatalogSearchResponse: Equatable, Hashable, Codable {

    public let albums: MusicItemCollection<Album>
    public let artists: MusicItemCollection<Artist>
    @available(iOS 15.4, macOS 12.3, tvOS 15.4, watchOS 9.0, visionOS 1.0, *)
    public let curators: MusicItemCollection<Curator>
    @available(iOS 15.4, macOS 12.3, tvOS 15.4, watchOS 9.0, visionOS 1.0, *)
    public let musicVideos: MusicItemCollection<MusicVideo>
    public let playlists: MusicItemCollection<Playlist>
    @available(iOS 15.4, macOS 12.3, tvOS 15.4, watchOS 9.0, visionOS 1.0, *)
    public let radioShows: MusicItemCollection<RadioShow>
    public let recordLabels: MusicItemCollection<RecordLabel>
    public let songs: MusicItemCollection<Song>
    public let stations: MusicItemCollection<Station>
    @available(iOS 16.0, macOS 13.0, tvOS 16.0, watchOS 9.0, visionOS 1.0, *)
    public let topResults: MusicItemCollection<MusicCatalogSearchResponse.TopResult>

    private struct Results: Codable {
        var albums: MusicItemCollection<Album>?
        var artists: MusicItemCollection<Artist>?
        var curators: MusicItemCollection<Curator>?
        var musicVideos: MusicItemCollection<MusicVideo>?
        var playlists: MusicItemCollection<Playlist>?
        var radioShows: MusicItemCollection<RadioShow>?
        var recordLabels: MusicItemCollection<RecordLabel>?
        var songs: MusicItemCollection<Song>?
        var stations: MusicItemCollection<Station>?
        var topResults: MusicItemCollection<MusicCatalogSearchResponse.TopResult>?

        private enum CodingKeys: String, CodingKey {
            case albums, artists, curators, playlists, songs, stations, topResults
            case musicVideos = "music-videos"
            case radioShows = "radio-shows"
            case recordLabels = "record-labels"
        }
    }

    private enum RootKeys: String, CodingKey {
        case results
    }

    public init(from decoder: any Decoder) throws {
        let results = try decoder.container(keyedBy: RootKeys.self).decode(Results.self, forKey: .results)
        albums = results.albums ?? []
        artists = results.artists ?? []
        curators = results.curators ?? []
        musicVideos = results.musicVideos ?? []
        playlists = results.playlists ?? []
        radioShows = results.radioShows ?? []
        recordLabels = results.recordLabels ?? []
        songs = results.songs ?? []
        stations = results.stations ?? []
        topResults = results.topResults ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        let results = Results(albums: albums, artists: artists, curators: curators, musicVideos: musicVideos,
                              playlists: playlists, radioShows: radioShows, recordLabels: recordLabels,
                              songs: songs, stations: stations, topResults: topResults)
        var container = encoder.container(keyedBy: RootKeys.self)
        try container.encode(results, forKey: .results)
    }

    public enum TopResult: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable {
        case album(Album)
        case artist(Artist)
        case curator(Curator)
        case musicVideo(MusicVideo)
        case playlist(Playlist)
        case radioShow(RadioShow)
        case recordLabel(RecordLabel)
        case song(Song)
        case station(Station)

        public typealias ID = MusicItemID

        public var id: MusicItemID {
            switch self {
            case .album(let item): return item.id
            case .artist(let item): return item.id
            case .curator(let item): return item.id
            case .musicVideo(let item): return item.id
            case .playlist(let item): return item.id
            case .radioShow(let item): return item.id
            case .recordLabel(let item): return item.id
            case .song(let item): return item.id
            case .station(let item): return item.id
            }
        }

        public var artwork: Artwork? {
            switch self {
            case .album(let item): return item.artwork
            case .artist(let item): return item.artwork
            case .curator(let item): return item.artwork
            case .musicVideo(let item): return item.artwork
            case .playlist(let item): return item.artwork
            case .radioShow(let item): return item.artwork
            case .recordLabel(let item): return item.artwork
            case .song(let item): return item.artwork
            case .station(let item): return item.artwork
            }
        }

        public var title: String {
            switch self {
            case .album(let item): return item.title
            case .artist(let item): return item.name
            case .curator(let item): return item.name
            case .musicVideo(let item): return item.title
            case .playlist(let item): return item.name
            case .radioShow(let item): return item.name
            case .recordLabel(let item): return item.name
            case .song(let item): return item.title
            case .station(let item): return item.name
            }
        }

        private enum TypeKey: String, CodingKey {
            case type
        }

        public init(from decoder: any Decoder) throws {
            let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
            switch type {
            case "albums": self = .album(try Album(from: decoder))
            case "artists": self = .artist(try Artist(from: decoder))
            case "curators": self = .curator(try Curator(from: decoder))
            case "music-videos": self = .musicVideo(try MusicVideo(from: decoder))
            case "playlists": self = .playlist(try Playlist(from: decoder))
            case "radio-shows": self = .radioShow(try RadioShow(from: decoder))
            case "record-labels": self = .recordLabel(try RecordLabel(from: decoder))
            case "songs": self = .song(try Song(from: decoder))
            case "stations": self = .station(try Station(from: decoder))
            default:
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "TopResult cannot be decoded from type \(type)"))
            }
        }

        public func encode(to encoder: any Encoder) throws {
            switch self {
            case .album(let item): try item.encode(to: encoder)
            case .artist(let item): try item.encode(to: encoder)
            case .curator(let item): try item.encode(to: encoder)
            case .musicVideo(let item): try item.encode(to: encoder)
            case .playlist(let item): try item.encode(to: encoder)
            case .radioShow(let item): try item.encode(to: encoder)
            case .recordLabel(let item): try item.encode(to: encoder)
            case .song(let item): try item.encode(to: encoder)
            case .station(let item): try item.encode(to: encoder)
            }
        }
    }
}

public struct MusicCatalogResourceRequest<MusicItemType>: Sendable where MusicItemType: MusicItem & Decodable {

    public var limit: Int?
    public var properties: [PartialMusicAsyncProperty<MusicItemType>] = []

    private let resourceName: String?
    private let filterName: String?
    private let filterValues: [String]
    private let supported: Bool

    public init() where MusicItemType: MusicCatalogTopLevelResourceRequesting {
        let catalog = MusicItemType.self as? RevenantCatalogResource.Type
        resourceName = catalog?.catalogName
        filterName = nil
        filterValues = []
        supported = catalog != nil
    }

    public init<Value>(matching keyPath: KeyPath<MusicItemType.FilterType, Value>, equalTo value: Value) where MusicItemType: FilterableMusicItem {
        self.init(keyPath: keyPath as AnyKeyPath, values: [RevenantMusicError.filterText(value)])
    }

    public init<Value>(matching keyPath: KeyPath<MusicItemType.FilterType, Value>, memberOf values: [Value]) where MusicItemType: FilterableMusicItem {
        self.init(keyPath: keyPath as AnyKeyPath, values: values.map { RevenantMusicError.filterText($0) })
    }

    private init(keyPath: AnyKeyPath, values: [String]) {
        let catalog = MusicItemType.self as? RevenantCatalogResource.Type
        let match = catalog?.filters.first(where: { $0.0 == keyPath })
        resourceName = catalog?.catalogName
        filterName = match?.1
        filterValues = values
        supported = match != nil
    }

    public func response() async throws -> MusicCatalogResourceResponse<MusicItemType> {
        guard supported, let resourceName else { throw RevenantMusicError.unsupportedRequest }
        var query: [URLQueryItem] = []
        if let filterName {
            query.append(URLQueryItem(name: filterName, value: filterValues.joined(separator: ",")))
        }
        if let limit {
            query.append(URLQueryItem(name: "limit", value: String(limit)))
        }
        query += RevenantPropertyLoader.query(properties.map { $0 as AnyMusicProperty })
        let path = RevenantMusicTransport.catalogPath(resourceName, storefront: try RevenantMusicTransport.storefront())
        let data = try await RevenantMusicTransport.fetch(path: path, query: query)
        return try JSONDecoder().decode(MusicCatalogResourceResponse<MusicItemType>.self, from: data)
    }
}

public struct MusicCatalogResourceResponse<MusicItemType> where MusicItemType: MusicItem {

    public let items: MusicItemCollection<MusicItemType>

    @available(iOS 27.0, macOS 27.0, tvOS 27.0, watchOS 27.0, visionOS 27.0, *)
    public func item(for id: MusicItemID) -> MusicItemType? {
        items.first { $0.id == id }
    }
}

extension MusicCatalogResourceResponse: Equatable where MusicItemType: Equatable {
    public static func == (a: MusicCatalogResourceResponse<MusicItemType>, b: MusicCatalogResourceResponse<MusicItemType>) -> Bool {
        a.items == b.items
    }
}

extension MusicCatalogResourceResponse: Hashable where MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(items)
    }
}

private enum CatalogResourceKeys: String, CodingKey {
    case data
}

extension MusicCatalogResourceResponse: Decodable where MusicItemType: Decodable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CatalogResourceKeys.self)
        items = MusicItemCollection(try container.decode([MusicItemType].self, forKey: .data))
    }
}

extension MusicCatalogResourceResponse: Encodable where MusicItemType: Encodable {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CatalogResourceKeys.self)
        try container.encode(Array(items), forKey: .data)
    }
}

extension MusicCatalogResourceResponse: Sendable where MusicItemType: Sendable {}
