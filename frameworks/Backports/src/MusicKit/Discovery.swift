import Foundation

public protocol MusicCatalogChartRequestable: MusicItem {}

public enum MusicCatalogChartKind: CaseIterable, Equatable, Hashable, Sendable, Codable, CustomStringConvertible {
    case mostPlayed
    case cityTop
    case dailyGlobalTop

    private static let names: [(MusicCatalogChartKind, String)] = [
        (.mostPlayed, "most-played"), (.cityTop, "city-top"), (.dailyGlobalTop, "daily-global-top"),
    ]

    static var rawName: (MusicCatalogChartKind) -> String {
        { kind in names.first(where: { $0.0 == kind })?.1 ?? "" }
    }

    public init(from decoder: any Decoder) throws {
        self = try RevenantRawTable.decode(decoder, MusicCatalogChartKind.names, "MusicCatalogChartKind")
    }

    public func encode(to encoder: any Encoder) throws {
        try RevenantRawTable.encode(self, MusicCatalogChartKind.names, encoder)
    }

    public var description: String {
        switch self {
        case .mostPlayed: return ".mostPlayed"
        case .cityTop: return ".cityTop"
        case .dailyGlobalTop: return ".dailyGlobalTop"
        }
    }
}

public struct MusicCatalogChart<MusicItemType>: Identifiable, Sendable where MusicItemType: MusicCatalogChartRequestable {

    public let id: String
    public let kind: MusicCatalogChartKind
    public let title: String
    public let items: MusicItemCollection<MusicItemType>

    public typealias ID = String

    private enum Keys: String, CodingKey {
        case chart, name
    }

    public var description: String {
        "MusicCatalogChart(id: \(id), kind: \(kind), title: \(title), items: \(items.count))"
    }

    public var debugDescription: String {
        description
    }
}

extension MusicCatalogChart: Equatable where MusicItemType: Equatable {
    public static func == (a: MusicCatalogChart<MusicItemType>, b: MusicCatalogChart<MusicItemType>) -> Bool {
        a.id == b.id && a.kind == b.kind && a.title == b.title && a.items == b.items
    }
}

extension MusicCatalogChart: Hashable where MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(kind)
        hasher.combine(title)
        hasher.combine(items)
    }
}

extension MusicCatalogChart: Decodable where MusicItemType: Decodable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        let kind = try container.decode(MusicCatalogChartKind.self, forKey: .chart)
        self.kind = kind
        id = MusicCatalogChartKind.rawName(kind)
        title = try container.decode(String.self, forKey: .name)
        items = try MusicItemCollection(from: decoder)
    }
}

extension MusicCatalogChart: Encodable where MusicItemType: Encodable {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(kind, forKey: .chart)
        try container.encode(title, forKey: .name)
        try items.encode(to: encoder)
    }
}

public struct MusicCatalogChartsRequest: Equatable, Hashable, Sendable {

    public var genre: Genre?
    public var kinds: [MusicCatalogChartKind]
    public var limit: Int?
    public var offset: Int?
    public var types: [any MusicCatalogChartRequestable.Type]

    public init(genre: Genre? = nil, kinds: [MusicCatalogChartKind] = [.mostPlayed], types: [any MusicCatalogChartRequestable.Type]) {
        self.genre = genre
        self.kinds = kinds
        self.types = types
    }

    public static func == (a: MusicCatalogChartsRequest, b: MusicCatalogChartsRequest) -> Bool {
        a.genre == b.genre && a.kinds == b.kinds && a.limit == b.limit && a.offset == b.offset && a.typeNames == b.typeNames
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(genre)
        hasher.combine(kinds)
        hasher.combine(limit)
        hasher.combine(offset)
        hasher.combine(typeNames)
    }

    private var typeNames: [String] {
        types.compactMap { ($0 as? RevenantCatalogResource.Type)?.catalogName }
    }

    public func response() async throws -> MusicCatalogChartsResponse {
        let names = typeNames
        guard names.count == types.count else { throw RevenantMusicError.unsupportedRequest }
        var query = [URLQueryItem(name: "types", value: names.joined(separator: ",")),
                     URLQueryItem(name: "chart", value: kinds.map { MusicCatalogChartKind.rawName($0) }.joined(separator: ","))]
        if let genre { query.append(URLQueryItem(name: "genre", value: genre.id.rawValue)) }
        if let limit { query.append(URLQueryItem(name: "limit", value: String(limit))) }
        if let offset { query.append(URLQueryItem(name: "offset", value: String(offset))) }
        let path = RevenantMusicTransport.catalogPath("charts", storefront: try RevenantMusicTransport.storefront())
        let data = try await RevenantMusicTransport.fetch(path: path, query: query)
        return try JSONDecoder().decode(MusicCatalogChartsResponse.self, from: data)
    }
}

public struct MusicCatalogChartsResponse: Equatable, Hashable, Codable, Sendable {

    public let albumCharts: [MusicCatalogChart<Album>]
    public let musicVideoCharts: [MusicCatalogChart<MusicVideo>]
    public let playlistCharts: [MusicCatalogChart<Playlist>]
    public let songCharts: [MusicCatalogChart<Song>]

    private struct Results: Codable {
        var albums: [MusicCatalogChart<Album>]?
        var musicVideos: [MusicCatalogChart<MusicVideo>]?
        var playlists: [MusicCatalogChart<Playlist>]?
        var songs: [MusicCatalogChart<Song>]?

        private enum CodingKeys: String, CodingKey {
            case albums, playlists, songs
            case musicVideos = "music-videos"
        }
    }

    private enum RootKeys: String, CodingKey {
        case results
    }

    public init(from decoder: any Decoder) throws {
        let results = try decoder.container(keyedBy: RootKeys.self).decode(Results.self, forKey: .results)
        albumCharts = results.albums ?? []
        musicVideoCharts = results.musicVideos ?? []
        playlistCharts = results.playlists ?? []
        songCharts = results.songs ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        let results = Results(albums: albumCharts, musicVideos: musicVideoCharts, playlists: playlistCharts, songs: songCharts)
        var container = encoder.container(keyedBy: RootKeys.self)
        try container.encode(results, forKey: .results)
    }
}

extension Album: MusicCatalogChartRequestable {}
extension MusicVideo: MusicCatalogChartRequestable {}
extension Playlist: MusicCatalogChartRequestable {}
extension Song: MusicCatalogChartRequestable {}

public protocol MusicRecentlyPlayedRequestable: MusicItem {}

public typealias MusicRecentlyPlayedContainerRequest = MusicRecentlyPlayedRequest<RecentlyPlayedMusicItem>
public typealias MusicRecentlyPlayedContainerResponse = MusicRecentlyPlayedResponse<RecentlyPlayedMusicItem>

public struct MusicRecentlyPlayedRequest<MusicItemType>: Sendable where MusicItemType: MusicRecentlyPlayedRequestable & Decodable {

    public var limit: Int?
    public var offset: Int?

    public init() {}

    public func response() async throws -> MusicRecentlyPlayedResponse<MusicItemType> {
        var query: [URLQueryItem] = []
        if let limit { query.append(URLQueryItem(name: "limit", value: String(limit))) }
        if let offset { query.append(URLQueryItem(name: "offset", value: String(offset))) }
        let data = try await RevenantMusicTransport.fetch(path: "/v1/me/recent/played", query: query, account: true)
        return try JSONDecoder().decode(MusicRecentlyPlayedResponse<MusicItemType>.self, from: data)
    }
}

public struct MusicRecentlyPlayedResponse<MusicItemType>: Sendable where MusicItemType: MusicRecentlyPlayedRequestable {

    public let items: MusicItemCollection<MusicItemType>

    public init(items: MusicItemCollection<MusicItemType>) {
        self.items = items
    }
}

extension MusicRecentlyPlayedResponse: Equatable where MusicItemType: Equatable {
    public static func == (a: MusicRecentlyPlayedResponse<MusicItemType>, b: MusicRecentlyPlayedResponse<MusicItemType>) -> Bool {
        a.items == b.items
    }
}

extension MusicRecentlyPlayedResponse: Hashable where MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(items)
    }
}

private enum RevenantDataKeys: String, CodingKey {
    case data
}

extension MusicRecentlyPlayedResponse: Decodable where MusicItemType: Decodable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: RevenantDataKeys.self)
        items = MusicItemCollection(try container.decode([MusicItemType].self, forKey: .data))
    }
}

extension MusicRecentlyPlayedResponse: Encodable where MusicItemType: Encodable {
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: RevenantDataKeys.self)
        try container.encode(Array(items), forKey: .data)
    }
}

public enum RecentlyPlayedMusicItem: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, MusicRecentlyPlayedRequestable {
    case album(Album)
    case playlist(Playlist)
    case station(Station)

    public typealias ID = MusicItemID

    public var id: MusicItemID {
        switch self {
        case .album(let item): return item.id
        case .playlist(let item): return item.id
        case .station(let item): return item.id
        }
    }

    public var artwork: Artwork? {
        switch self {
        case .album(let item): return item.artwork
        case .playlist(let item): return item.artwork
        case .station(let item): return item.artwork
        }
    }

    public var playParameters: PlayParameters? {
        switch self {
        case .album(let item): return item.playParameters
        case .playlist(let item): return item.playParameters
        case .station(let item): return item.playParameters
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

    private enum TypeKey: String, CodingKey {
        case type
    }

    public init(from decoder: any Decoder) throws {
        let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
        switch type {
        case "albums": self = .album(try Album(from: decoder))
        case "playlists": self = .playlist(try Playlist(from: decoder))
        case "stations": self = .station(try Station(from: decoder))
        default:
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "RecentlyPlayedMusicItem cannot be decoded from type \(type)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .album(let item): try item.encode(to: encoder)
        case .playlist(let item): try item.encode(to: encoder)
        case .station(let item): try item.encode(to: encoder)
        }
    }
}

extension Album: MusicRecentlyPlayedRequestable {}
extension Playlist: MusicRecentlyPlayedRequestable {}
extension Station: MusicRecentlyPlayedRequestable {}

public protocol MusicPersonalRecommendationItem: MusicItem {}

extension Album: MusicPersonalRecommendationItem {}
extension Playlist: MusicPersonalRecommendationItem {}
extension Station: MusicPersonalRecommendationItem {}

struct RevenantLocalizedText: Codable, Hashable, Sendable {
    var stringForDisplay: String?
}

struct RevenantRecommendationAttributes: RevenantResourceAttributes {
    static var resourceType: String { "personal-recommendation" }
    var title: RevenantLocalizedText?
    var reason: RevenantLocalizedText?
    var nextUpdateDate: String?
}

struct RevenantRecommendationLinks: RevenantResourceLinks {
    var contents: MusicItemCollection<MusicPersonalRecommendation.Item>?

    init() {}

    init(from decoder: any Decoder) throws {
        contents = try RevenantLinkReader(decoder).relations("contents", MusicPersonalRecommendation.Item.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("contents", contents)], views: [], to: encoder)
    }
}

public struct MusicPersonalRecommendation: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable {

    public typealias ID = MusicItemID

    let resource: RevenantResource<RevenantRecommendationAttributes, RevenantRecommendationLinks>

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    public var id: MusicItemID { resource.id }
    public var title: String? { resource.attributes.title?.stringForDisplay }
    public var reason: String? { resource.attributes.reason?.stringForDisplay }
    public var nextRefreshDate: Date? { RevenantDate.parse(resource.attributes.nextUpdateDate) }
    public var types: [any MusicPersonalRecommendationItem.Type] { [] }

    public var items: MusicItemCollection<Item> {
        resource.links.contents ?? []
    }

    public var albums: MusicItemCollection<Album> {
        MusicItemCollection(items.compactMap { if case .album(let album) = $0 { return album } else { return nil } })
    }

    public var playlists: MusicItemCollection<Playlist> {
        MusicItemCollection(items.compactMap { if case .playlist(let playlist) = $0 { return playlist } else { return nil } })
    }

    public var stations: MusicItemCollection<Station> {
        MusicItemCollection(items.compactMap { if case .station(let station) = $0 { return station } else { return nil } })
    }

    public enum Item: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, RevenantRelatable {
        case album(Album)
        case playlist(Playlist)
        case station(Station)

        public typealias ID = MusicItemID

        static func accepts(_ type: String) -> Bool {
            type == "albums" || type == "playlists" || type == "stations"
        }

        public var id: MusicItemID {
            switch self {
            case .album(let item): return item.id
            case .playlist(let item): return item.id
            case .station(let item): return item.id
            }
        }

        public var artwork: Artwork? {
            switch self {
            case .album(let item): return item.artwork
            case .playlist(let item): return item.artwork
            case .station(let item): return item.artwork
            }
        }

        private enum TypeKey: String, CodingKey {
            case type
        }

        public init(from decoder: any Decoder) throws {
            let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
            switch type {
            case "albums": self = .album(try Album(from: decoder))
            case "playlists": self = .playlist(try Playlist(from: decoder))
            case "stations": self = .station(try Station(from: decoder))
            default:
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Item cannot be decoded from type \(type)"))
            }
        }

        public func encode(to encoder: any Encoder) throws {
            switch self {
            case .album(let item): try item.encode(to: encoder)
            case .playlist(let item): try item.encode(to: encoder)
            case .station(let item): try item.encode(to: encoder)
            }
        }
    }
}

public struct MusicPersonalRecommendationsRequest: Equatable, Hashable, Sendable {

    public var limit: Int?
    public var offset: Int?
    private var ids: [String]

    public init() {
        ids = []
    }

    public init<S>(refreshing recommendations: S) where S: Sequence, S.Element == MusicPersonalRecommendation {
        ids = recommendations.map { $0.id.rawValue }
    }

    public func response() async throws -> MusicPersonalRecommendationsResponse {
        var query: [URLQueryItem] = []
        if !ids.isEmpty { query.append(URLQueryItem(name: "ids", value: ids.joined(separator: ","))) }
        if let limit { query.append(URLQueryItem(name: "limit", value: String(limit))) }
        if let offset { query.append(URLQueryItem(name: "offset", value: String(offset))) }
        let data = try await RevenantMusicTransport.fetch(path: "/v1/me/recommendations", query: query, account: true)
        return try JSONDecoder().decode(MusicPersonalRecommendationsResponse.self, from: data)
    }
}

public struct MusicPersonalRecommendationsResponse: Equatable, Hashable, Sendable, Codable {

    public let recommendations: MusicItemCollection<MusicPersonalRecommendation>

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: RevenantDataKeys.self)
        recommendations = MusicItemCollection(try container.decode([MusicPersonalRecommendation].self, forKey: .data))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: RevenantDataKeys.self)
        try container.encode(Array(recommendations), forKey: .data)
    }
}

public struct MusicCatalogSearchSuggestionsRequest {

    public let term: String
    public var typesForTopResults: [any MusicCatalogSearchable.Type]
    public var limit: Int?

    public init(term: String, includingTopResultsOfTypes types: [any MusicCatalogSearchable.Type] = []) {
        self.term = term
        self.typesForTopResults = types
        self.limit = nil
    }

    public func response() async throws -> MusicCatalogSearchSuggestionsResponse {
        let names = typesForTopResults.compactMap { ($0 as? RevenantCatalogResource.Type)?.catalogName }
        guard names.count == typesForTopResults.count else { throw RevenantMusicError.unsupportedRequest }
        var query = [URLQueryItem(name: "term", value: term)]
        query.append(URLQueryItem(name: "kinds", value: names.isEmpty ? "terms" : "terms,topResults"))
        if !names.isEmpty { query.append(URLQueryItem(name: "types", value: names.joined(separator: ","))) }
        if let limit { query.append(URLQueryItem(name: "limit", value: String(limit))) }
        let path = RevenantMusicTransport.catalogPath("search/suggestions", storefront: try RevenantMusicTransport.storefront())
        let data = try await RevenantMusicTransport.fetch(path: path, query: query)
        return try JSONDecoder().decode(MusicCatalogSearchSuggestionsResponse.self, from: data)
    }
}

public struct MusicCatalogSearchSuggestionsResponse: Equatable, Hashable, Sendable, Codable {

    public typealias TopResult = MusicCatalogSearchResponse.TopResult

    public let suggestions: [MusicCatalogSearchSuggestionsResponse.Suggestion]
    public let topResults: MusicItemCollection<MusicCatalogSearchSuggestionsResponse.TopResult>

    public struct Suggestion: Codable, Equatable, Hashable, Identifiable, Sendable {

        public let displayTerm: String
        public let searchTerm: String

        public var id: String { searchTerm }

        public typealias ID = String

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Keys.self)
            displayTerm = try container.decode(String.self, forKey: .displayTerm)
            searchTerm = try container.decode(String.self, forKey: .searchTerm)
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: Keys.self)
            try container.encode("terms", forKey: .kind)
            try container.encode(searchTerm, forKey: .searchTerm)
            try container.encode(displayTerm, forKey: .displayTerm)
        }

        init(displayTerm: String, searchTerm: String) {
            self.displayTerm = displayTerm
            self.searchTerm = searchTerm
        }

        private enum Keys: String, CodingKey {
            case kind, displayTerm, searchTerm
        }

        public var description: String {
            "Suggestion(searchTerm: \(searchTerm), displayTerm: \(displayTerm))"
        }

        public var debugDescription: String {
            description
        }
    }

    private struct Element: Decodable {
        let kind: String
        let displayTerm: String?
        let searchTerm: String?
        let content: MusicCatalogSearchResponse.TopResult?
    }

    private enum RootKeys: String, CodingKey {
        case results
    }

    public init(from decoder: any Decoder) throws {
        let results = try decoder.container(keyedBy: RootKeys.self).decode(ResultsDecoding.self, forKey: .results)
        suggestions = results.suggestions
        topResults = results.topResults
    }

    private struct ResultsDecoding: Decodable {
        var suggestions: [MusicCatalogSearchSuggestionsResponse.Suggestion]
        var topResults: MusicItemCollection<MusicCatalogSearchSuggestionsResponse.TopResult>

        private enum CodingKeys: String, CodingKey {
            case suggestions
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let elements = try container.decodeIfPresent([Element].self, forKey: .suggestions) ?? []
            suggestions = elements.compactMap { element in
                guard element.kind == "terms", let searchTerm = element.searchTerm, let displayTerm = element.displayTerm else { return nil }
                return Suggestion(displayTerm: displayTerm, searchTerm: searchTerm)
            }
            topResults = MusicItemCollection(elements.compactMap { element in
                element.kind == "topResults" ? element.content : nil
            })
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var root = encoder.container(keyedBy: RootKeys.self)
        try root.encode(ResultsEncoding(suggestions: suggestions, topResults: topResults), forKey: .results)
    }

    private struct ResultsEncoding: Encodable {
        let suggestions: [Suggestion]
        let topResults: MusicItemCollection<MusicCatalogSearchSuggestionsResponse.TopResult>

        enum CodingKeys: String, CodingKey {
            case suggestions, topResults
        }
    }
}
