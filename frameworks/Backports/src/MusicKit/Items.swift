import Foundation

protocol RevenantCatalogResource {
    static var catalogName: String { get }
    static var filters: [(AnyKeyPath, String)] { get }
}

enum RevenantRawTable {

    static func decode<T: Equatable>(_ decoder: any Decoder, _ table: [(T, String)], _ name: String) throws -> T {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let value = table.first(where: { $0.1 == raw })?.0 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Cannot initialize \(name) from invalid String value \(raw)"))
        }
        return value
    }

    static func encode<T: Equatable>(_ value: T, _ table: [(T, String)], _ encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(table.first(where: { $0.0 == value })?.1 ?? "")
    }
}

public protocol MusicCatalogTopLevelResourceRequesting: MusicItem {}

public protocol SongFilter {
    var id: MusicItemID { get }
    var isrc: String? { get }
}

public protocol AlbumFilter {
    var id: MusicItemID { get }
    var upc: String? { get }
}

public protocol ArtistFilter {
    var id: MusicItemID { get }
}

public protocol PlaylistFilter {
    var id: MusicItemID { get }
}

public protocol MusicVideoFilter {
    var id: MusicItemID { get }
    var isrc: String? { get }
}

public protocol GenreFilter {
    var id: MusicItemID { get }
}

public protocol CuratorFilter {
    var id: MusicItemID { get }
}

public protocol StationFilter {
    var id: MusicItemID { get }
}

public protocol RadioShowFilter {
    var id: MusicItemID { get }
}

public protocol RecordLabelFilter {
    var id: MusicItemID { get }
}

struct SongAttributes: RevenantResourceAttributes {
    static var resourceType: String { "songs" }
    var name: String?
    var albumName: String?
    var artistName: String?
    var artistUrl: String?
    var artwork: ArtworkAttributes?
    var attribution: String?
    var audioVariants: [AudioVariant]?
    var composerName: String?
    var contentRating: ContentRating?
    var discNumber: Int?
    var durationInMillis: Int?
    var editorialNotes: EditorialNotes?
    var genreNames: [String]?
    var hasLyrics: Bool?
    var isAppleDigitalMaster: Bool?
    var isrc: String?
    var movementCount: Int?
    var movementName: String?
    var movementNumber: Int?
    var playParams: PlayParameters?
    var previews: [PreviewAsset]?
    var releaseDate: String?
    var trackNumber: Int?
    var url: String?
    var workName: String?
}

public struct Song: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = SongFilter

    let resource: RevenantResource<SongAttributes>

    init(resource: RevenantResource<SongAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: SongAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var title: String { attributes.name ?? "" }
    public var artistName: String { attributes.artistName ?? "" }
    public var albumTitle: String? { attributes.albumName }
    public var artistURL: URL? { RevenantDate.url(attributes.artistUrl) }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var attribution: String? { attributes.attribution }
    public var audioVariants: [AudioVariant]? { attributes.audioVariants }
    public var composerName: String? { attributes.composerName }
    public var contentRating: ContentRating? { attributes.contentRating }
    public var discNumber: Int? { attributes.discNumber }
    public var duration: TimeInterval? { attributes.durationInMillis.map { TimeInterval($0) / 1000 } }
    public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
    public var genreNames: [String] { attributes.genreNames ?? [] }
    public var hasLyrics: Bool { attributes.hasLyrics ?? false }
    public var isAppleDigitalMaster: Bool? { attributes.isAppleDigitalMaster }
    public var isrc: String? { attributes.isrc }
    public var movementCount: Int? { attributes.movementCount }
    public var movementName: String? { attributes.movementName }
    public var movementNumber: Int? { attributes.movementNumber }
    public var playParameters: PlayParameters? { attributes.playParams }
    public var previewAssets: [PreviewAsset]? { attributes.previews }
    public var releaseDate: Date? { RevenantDate.parse(attributes.releaseDate) }
    public var trackNumber: Int? { attributes.trackNumber }
    public var url: URL? { RevenantDate.url(attributes.url) }
    public var workName: String? { attributes.workName }
}

extension Song: RevenantCatalogResource {
    static var catalogName: String { "songs" }
    static var filters: [(AnyKeyPath, String)] {
        [(\SongFilter.id as AnyKeyPath, "ids"), (\SongFilter.isrc as AnyKeyPath, "filter[isrc]")]
    }
}

struct AlbumAttributes: RevenantResourceAttributes {
    static var resourceType: String { "albums" }
    var name: String?
    var artistName: String?
    var artistUrl: String?
    var artwork: ArtworkAttributes?
    var audioVariants: [AudioVariant]?
    var contentRating: ContentRating?
    var copyright: String?
    var editorialNotes: EditorialNotes?
    var genreNames: [String]?
    var isAppleDigitalMaster: Bool?
    var isCompilation: Bool?
    var isComplete: Bool?
    var isSingle: Bool?
    var playParams: PlayParameters?
    var recordLabel: String?
    var releaseDate: String?
    var trackCount: Int?
    var upc: String?
    var url: String?
}

public struct Album: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = AlbumFilter

    let resource: RevenantResource<AlbumAttributes>

    init(resource: RevenantResource<AlbumAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: AlbumAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var title: String { attributes.name ?? "" }
    public var artistName: String { attributes.artistName ?? "" }
    public var artistURL: URL? { RevenantDate.url(attributes.artistUrl) }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var audioVariants: [AudioVariant]? { attributes.audioVariants }
    public var contentRating: ContentRating? { attributes.contentRating }
    public var copyright: String? { attributes.copyright }
    public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
    public var genreNames: [String] { attributes.genreNames ?? [] }
    public var isAppleDigitalMaster: Bool? { attributes.isAppleDigitalMaster }
    public var isCompilation: Bool? { attributes.isCompilation }
    public var isComplete: Bool? { attributes.isComplete }
    public var isSingle: Bool? { attributes.isSingle }
    public var playParameters: PlayParameters? { attributes.playParams }
    public var recordLabelName: String? { attributes.recordLabel }
    public var releaseDate: Date? { RevenantDate.parse(attributes.releaseDate) }
    public var trackCount: Int { attributes.trackCount ?? 0 }
    public var upc: String? { attributes.upc }
    public var url: URL? { RevenantDate.url(attributes.url) }
}

extension Album: RevenantCatalogResource {
    static var catalogName: String { "albums" }
    static var filters: [(AnyKeyPath, String)] {
        [(\AlbumFilter.id as AnyKeyPath, "ids"), (\AlbumFilter.upc as AnyKeyPath, "filter[upc]")]
    }
}

struct ArtistAttributes: RevenantResourceAttributes {
    static var resourceType: String { "artists" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var genreNames: [String]?
    var url: String?
}

public struct Artist: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = ArtistFilter

    let resource: RevenantResource<ArtistAttributes>

    init(resource: RevenantResource<ArtistAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: ArtistAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var name: String { attributes.name ?? "" }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
    public var genreNames: [String]? { attributes.genreNames }
    public var url: URL? { RevenantDate.url(attributes.url) }
}

extension Artist: RevenantCatalogResource {
    static var catalogName: String { "artists" }
    static var filters: [(AnyKeyPath, String)] {
        [(\ArtistFilter.id as AnyKeyPath, "ids")]
    }
}

struct PlaylistAttributes: RevenantResourceAttributes {
    static var resourceType: String { "playlists" }
    var name: String?
    var artwork: ArtworkAttributes?
    var curatorName: String?
    var isChart: Bool?
    var playlistType: Playlist.Kind?
    var lastModifiedDate: String?
    var playParams: PlayParameters?
    var url: String?
    var playlistDescription: EditorialNotes?

    private enum CodingKeys: String, CodingKey {
        case name, artwork, curatorName, isChart, playlistType, lastModifiedDate, playParams, url
        case playlistDescription = "description"
    }
}

public struct Playlist: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = PlaylistFilter

    let resource: RevenantResource<PlaylistAttributes>

    init(resource: RevenantResource<PlaylistAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: PlaylistAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var name: String { attributes.name ?? "" }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var curatorName: String? { attributes.curatorName }
    public var isChart: Bool? { attributes.isChart }
    public var kind: Kind? { attributes.playlistType }
    public var lastModifiedDate: Date? { RevenantDate.parse(attributes.lastModifiedDate) }
    public var playParameters: PlayParameters? { attributes.playParams }
    public var shortDescription: String? { attributes.playlistDescription?.short }
    public var standardDescription: String? { attributes.playlistDescription?.standard }
    public var url: URL? { RevenantDate.url(attributes.url) }

    public enum Kind: Equatable, Hashable, Sendable, Codable {
        case editorial
        case external
        case personalMix
        case replay
        case userShared

        private static let names: [(Kind, String)] = [
            (.editorial, "editorial"), (.external, "external"), (.personalMix, "personal-mix"),
            (.replay, "replay"), (.userShared, "user-shared"),
        ]

        public init(from decoder: any Decoder) throws {
            self = try RevenantRawTable.decode(decoder, Kind.names, "Playlist.Kind")
        }

        public func encode(to encoder: any Encoder) throws {
            try RevenantRawTable.encode(self, Kind.names, encoder)
        }
    }
}

extension Playlist: RevenantCatalogResource {
    static var catalogName: String { "playlists" }
    static var filters: [(AnyKeyPath, String)] {
        [(\PlaylistFilter.id as AnyKeyPath, "ids")]
    }
}

struct MusicVideoAttributes: RevenantResourceAttributes {
    static var resourceType: String { "music-videos" }
    var name: String?
    var artistName: String?
    var artistUrl: String?
    var albumName: String?
    var artwork: ArtworkAttributes?
    var contentRating: ContentRating?
    var durationInMillis: Int?
    var editorialNotes: EditorialNotes?
    var genreNames: [String]?
    var has4K: Bool?
    var hasHDR: Bool?
    var isrc: String?
    var playParams: PlayParameters?
    var previews: [PreviewAsset]?
    var releaseDate: String?
    var trackNumber: Int?
    var url: String?
    var workName: String?
}

public struct MusicVideo: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = MusicVideoFilter

    let resource: RevenantResource<MusicVideoAttributes>

    init(resource: RevenantResource<MusicVideoAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: MusicVideoAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var title: String { attributes.name ?? "" }
    public var artistName: String { attributes.artistName ?? "" }
    public var artistURL: URL? { RevenantDate.url(attributes.artistUrl) }
    public var albumTitle: String? { attributes.albumName }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var contentRating: ContentRating? { attributes.contentRating }
    public var duration: TimeInterval? { attributes.durationInMillis.map { TimeInterval($0) / 1000 } }
    public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
    public var genreNames: [String] { attributes.genreNames ?? [] }
    public var has4K: Bool? { attributes.has4K }
    public var hasHDR: Bool? { attributes.hasHDR }
    public var isrc: String? { attributes.isrc }
    public var playParameters: PlayParameters? { attributes.playParams }
    public var previewAssets: [PreviewAsset]? { attributes.previews }
    public var releaseDate: Date? { RevenantDate.parse(attributes.releaseDate) }
    public var trackNumber: Int? { attributes.trackNumber }
    public var url: URL? { RevenantDate.url(attributes.url) }
    public var workName: String? { attributes.workName }
}

extension MusicVideo: RevenantCatalogResource {
    static var catalogName: String { "music-videos" }
    static var filters: [(AnyKeyPath, String)] {
        [(\MusicVideoFilter.id as AnyKeyPath, "ids"), (\MusicVideoFilter.isrc as AnyKeyPath, "filter[isrc]")]
    }
}

struct StationAttributes: RevenantResourceAttributes {
    static var resourceType: String { "stations" }
    var name: String?
    var artwork: ArtworkAttributes?
    var contentRating: ContentRating?
    var durationInMillis: Int?
    var editorialNotes: EditorialNotes?
    var episodeNumber: Int?
    var isLive: Bool?
    var playParams: PlayParameters?
    var stationProviderName: String?
    var url: String?
}

public struct Station: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = StationFilter

    let resource: RevenantResource<StationAttributes>

    init(resource: RevenantResource<StationAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    private var attributes: StationAttributes { resource.attributes }

    public var id: MusicItemID { resource.id }
    public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
    public var contentRating: ContentRating? { attributes.contentRating }
    public var duration: TimeInterval? { attributes.durationInMillis.map { TimeInterval($0) / 1000 } }
    public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
    public var episodeNumber: Int? { attributes.episodeNumber }
    public var isLive: Bool { attributes.isLive ?? false }
    public var name: String { attributes.name ?? "" }
    public var playParameters: PlayParameters? { attributes.playParams }
    public var stationProviderName: String? { attributes.stationProviderName }
    public var url: URL? { RevenantDate.url(attributes.url) }
}

extension Station: RevenantCatalogResource {
    static var catalogName: String { "stations" }
    static var filters: [(AnyKeyPath, String)] {
        [(\StationFilter.id as AnyKeyPath, "ids")]
    }
}

struct GenreAttributes: RevenantResourceAttributes {
    static var resourceType: String { "genres" }
    var name: String?
    var parentId: String?
    var parentName: String?
}

public struct Genre: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicCatalogTopLevelResourceRequesting {

    public typealias ID = MusicItemID
    public typealias FilterType = GenreFilter

    let resource: RevenantResource<GenreAttributes>

    init(resource: RevenantResource<GenreAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    public var id: MusicItemID { resource.id }
    public var name: String { resource.attributes.name ?? "" }
    public var parent: Genre? {
        guard let parentId = resource.attributes.parentId else { return nil }
        return Genre(resource: RevenantResource(id: MusicItemID(parentId),
                                                attributes: GenreAttributes(name: resource.attributes.parentName)))
    }
}

extension Genre: RevenantCatalogResource {
    static var catalogName: String { "genres" }
    static var filters: [(AnyKeyPath, String)] {
        [(\GenreFilter.id as AnyKeyPath, "ids")]
    }
}

struct CuratorAttributes: RevenantResourceAttributes {
    static var resourceType: String { "curators" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var kind: Curator.Kind?
    var url: String?
}

public struct Curator: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = CuratorFilter

    let resource: RevenantResource<CuratorAttributes>

    init(resource: RevenantResource<CuratorAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    public var id: MusicItemID { resource.id }
    public var artwork: Artwork? { resource.attributes.artwork.map { Artwork(attributes: $0) } }
    public var editorialNotes: EditorialNotes? { resource.attributes.editorialNotes }
    public var kind: Kind { resource.attributes.kind ?? .external }
    public var name: String { resource.attributes.name ?? "" }
    public var url: URL? { RevenantDate.url(resource.attributes.url) }

    public enum Kind: Equatable, Hashable, Sendable, Codable {
        case editorial
        case external

        private static let names: [(Kind, String)] = [(.editorial, "editorial"), (.external, "external")]

        public init(from decoder: any Decoder) throws {
            self = try RevenantRawTable.decode(decoder, Kind.names, "Curator.Kind")
        }

        public func encode(to encoder: any Encoder) throws {
            try RevenantRawTable.encode(self, Kind.names, encoder)
        }
    }
}

extension Curator: RevenantCatalogResource {
    static var catalogName: String { "curators" }
    static var filters: [(AnyKeyPath, String)] {
        [(\CuratorFilter.id as AnyKeyPath, "ids")]
    }
}

struct RecordLabelAttributes: RevenantResourceAttributes {
    static var resourceType: String { "record-labels" }
    var name: String?
    var artwork: ArtworkAttributes?
    var recordLabelDescription: EditorialNotes?
    var url: String?

    private enum CodingKeys: String, CodingKey {
        case name, artwork, url
        case recordLabelDescription = "description"
    }
}

public struct RecordLabel: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = RecordLabelFilter

    let resource: RevenantResource<RecordLabelAttributes>

    init(resource: RevenantResource<RecordLabelAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    public var id: MusicItemID { resource.id }
    public var artwork: Artwork? { resource.attributes.artwork.map { Artwork(attributes: $0) } }
    public var shortDescription: String? { resource.attributes.recordLabelDescription?.short }
    public var standardDescription: String? { resource.attributes.recordLabelDescription?.standard }
    public var name: String { resource.attributes.name ?? "" }
    public var url: URL? { RevenantDate.url(resource.attributes.url) }
}

extension RecordLabel: RevenantCatalogResource {
    static var catalogName: String { "record-labels" }
    static var filters: [(AnyKeyPath, String)] {
        [(\RecordLabelFilter.id as AnyKeyPath, "ids")]
    }
}

struct RadioShowAttributes: RevenantResourceAttributes {
    static var resourceType: String { "radio-shows" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var hostName: String?
    var url: String?
}

public struct RadioShow: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable {

    public typealias ID = MusicItemID
    public typealias FilterType = RadioShowFilter

    let resource: RevenantResource<RadioShowAttributes>

    init(resource: RevenantResource<RadioShowAttributes>) {
        self.resource = resource
    }

    public init(from decoder: any Decoder) throws {
        resource = try RevenantResource(from: decoder)
    }

    public func encode(to encoder: any Encoder) throws {
        try resource.encode(to: encoder)
    }

    public var id: MusicItemID { resource.id }
    public var artwork: Artwork? { resource.attributes.artwork.map { Artwork(attributes: $0) } }
    public var editorialNotes: EditorialNotes? { resource.attributes.editorialNotes }
    public var hostName: String? { resource.attributes.hostName }
    public var name: String { resource.attributes.name ?? "" }
    public var url: URL? { RevenantDate.url(resource.attributes.url) }
}

extension RadioShow: RevenantCatalogResource {
    static var catalogName: String { "radio-shows" }
    static var filters: [(AnyKeyPath, String)] {
        [(\RadioShowFilter.id as AnyKeyPath, "ids")]
    }
}

public enum Track: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable {
    case song(Song)
    case musicVideo(MusicVideo)

    public var id: MusicItemID {
        switch self {
        case .song(let song): return song.id
        case .musicVideo(let video): return video.id
        }
    }

    public var artwork: Artwork? {
        switch self {
        case .song(let song): return song.artwork
        case .musicVideo(let video): return video.artwork
        }
    }

    public var title: String {
        switch self {
        case .song(let song): return song.title
        case .musicVideo(let video): return video.title
        }
    }

    public var artistName: String {
        switch self {
        case .song(let song): return song.artistName
        case .musicVideo(let video): return video.artistName
        }
    }

    public var albumTitle: String? {
        switch self {
        case .song(let song): return song.albumTitle
        case .musicVideo(let video): return video.albumTitle
        }
    }

    public var duration: TimeInterval? {
        switch self {
        case .song(let song): return song.duration
        case .musicVideo(let video): return video.duration
        }
    }

    public var url: URL? {
        switch self {
        case .song(let song): return song.url
        case .musicVideo(let video): return video.url
        }
    }

    public var playParameters: PlayParameters? {
        switch self {
        case .song(let song): return song.playParameters
        case .musicVideo(let video): return video.playParameters
        }
    }

    private enum TypeKey: String, CodingKey {
        case type
    }

    public init(from decoder: any Decoder) throws {
        let type = try decoder.container(keyedBy: TypeKey.self).decode(String.self, forKey: .type)
        switch type {
        case "songs": self = .song(try Song(from: decoder))
        case "music-videos": self = .musicVideo(try MusicVideo(from: decoder))
        default:
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Track cannot be decoded from type \(type)"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .song(let song): try song.encode(to: encoder)
        case .musicVideo(let video): try video.encode(to: encoder)
        }
    }
}
