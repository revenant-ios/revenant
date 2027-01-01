import Foundation

protocol RevenantCatalogResource: RevenantRelatable {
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

protocol RevenantRelatable {
    static func accepts(_ type: String) -> Bool
}

extension RevenantCatalogResource {
    static func accepts(_ type: String) -> Bool { type == catalogName }
}

struct RevenantTypedElement<T: RevenantRelatable & Decodable>: Decodable {

    let value: T?

    private enum TypeKey: String, CodingKey {
        case type
    }

    init(from decoder: any Decoder) throws {
        let type = try decoder.container(keyedBy: TypeKey.self).decodeIfPresent(String.self, forKey: .type)
        value = try type.flatMap { T.accepts($0) ? try T(from: decoder) : nil }
    }
}

struct RevenantRelation<T: RevenantRelatable & Decodable>: Decodable {

    let items: [T]
    let next: String?

    private enum Keys: String, CodingKey {
        case data, next
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        items = try container.decodeIfPresent([RevenantTypedElement<T>].self, forKey: .data)?.compactMap { $0.value } ?? []
        next = try container.decodeIfPresent(String.self, forKey: .next)
    }
}

extension RevenantLinkReader {

    func relations<T: MusicItem & RevenantRelatable & Decodable>(_ name: String, _ type: T.Type) throws -> MusicItemCollection<T>? {
        try relation(name, RevenantRelation<T>.self).map { MusicItemCollection(revenantItems: $0.items, nextHref: $0.next) }
    }

    func first<T: MusicItem & RevenantRelatable & Decodable>(_ name: String, _ type: T.Type) throws -> T? {
        try relations(name, type)?.first
    }

    func firstView<T: MusicItem & RevenantRelatable & Decodable>(_ name: String, _ type: T.Type) throws -> T? {
        try views(name, type)?.first
    }

    func views<T: MusicItem & RevenantRelatable & Decodable>(_ name: String, _ type: T.Type) throws -> MusicItemCollection<T>? {
        try view(name, RevenantRelation<T>.self).map { MusicItemCollection(revenantItems: $0.items, nextHref: $0.next) }
    }
}

func revenantSingle<T: MusicItem>(_ value: T?) -> MusicItemCollection<T>? {
    value.map { MusicItemCollection([$0]) }
}

// MARK: Songs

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

struct SongLinks: RevenantResourceLinks {
    var albums: MusicItemCollection<Album>?
    var artists: MusicItemCollection<Artist>?
    var genres: MusicItemCollection<Genre>?
    var station: Station?
    var composers: MusicItemCollection<Artist>?
    var musicVideos: MusicItemCollection<MusicVideo>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        albums = try links.relations("albums", Album.self)
        artists = try links.relations("artists", Artist.self)
        genres = try links.relations("genres", Genre.self)
        station = try links.first("station", Station.self)
        composers = try links.relations("composers", Artist.self)
        musicVideos = try links.relations("music-videos", MusicVideo.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("albums", albums), ("artists", artists), ("genres", genres),
                                                 ("station", revenantSingle(station)), ("composers", composers), ("music-videos", musicVideos)],
                                     views: [], to: encoder)
    }
}

public struct Song: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = SongFilter

    let resource: RevenantResource<SongAttributes, SongLinks>

    init(resource: RevenantResource<SongAttributes, SongLinks>) {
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

    public var albums: MusicItemCollection<Album>? { resource.links.albums }
    public var artists: MusicItemCollection<Artist>? { resource.links.artists }
    public var genres: MusicItemCollection<Genre>? { resource.links.genres }
    public var station: Station? { resource.links.station }
    public var composers: MusicItemCollection<Artist>? { resource.links.composers }
    public var musicVideos: MusicItemCollection<MusicVideo>? { resource.links.musicVideos }
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }
    public var lastPlayedDate: Date? { resource.library.lastPlayedDate }
    public var playCount: Int? { resource.library.playCount }
    public var startTime: TimeInterval? { nil }
    public var endTime: TimeInterval? { nil }
}

extension Song: RevenantCatalogResource {
    static var catalogName: String { "songs" }
    static var filters: [(AnyKeyPath, String)] {
        [(\SongFilter.id as AnyKeyPath, "ids"), (\SongFilter.isrc as AnyKeyPath, "filter[isrc]")]
    }
}

// MARK: Albums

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

struct AlbumLinks: RevenantResourceLinks {
    var artists: MusicItemCollection<Artist>?
    var genres: MusicItemCollection<Genre>?
    var tracks: MusicItemCollection<Track>?
    var recordLabels: MusicItemCollection<RecordLabel>?
    var appearsOn: MusicItemCollection<Playlist>?
    var otherVersions: MusicItemCollection<Album>?
    var relatedAlbums: MusicItemCollection<Album>?
    var relatedVideos: MusicItemCollection<MusicVideo>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        artists = try links.relations("artists", Artist.self)
        genres = try links.relations("genres", Genre.self)
        tracks = try links.relations("tracks", Track.self)
        recordLabels = try links.relations("record-labels", RecordLabel.self)
        appearsOn = try links.views("appears-on", Playlist.self)
        otherVersions = try links.views("other-versions", Album.self)
        relatedAlbums = try links.views("related-albums", Album.self)
        relatedVideos = try links.views("related-videos", MusicVideo.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("artists", artists), ("genres", genres), ("tracks", tracks), ("record-labels", recordLabels)],
                                     views: [("appears-on", appearsOn), ("other-versions", otherVersions),
                                             ("related-albums", relatedAlbums), ("related-videos", relatedVideos)], to: encoder)
    }
}

public struct Album: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = AlbumFilter

    let resource: RevenantResource<AlbumAttributes, AlbumLinks>

    init(resource: RevenantResource<AlbumAttributes, AlbumLinks>) {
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

    public var artists: MusicItemCollection<Artist>? { resource.links.artists }
    public var genres: MusicItemCollection<Genre>? { resource.links.genres }
    public var tracks: MusicItemCollection<Track>? { resource.links.tracks }
    public var recordLabels: MusicItemCollection<RecordLabel>? { resource.links.recordLabels }
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }
    public var lastPlayedDate: Date? { resource.library.lastPlayedDate }
    public var appearsOn: MusicItemCollection<Playlist>? { resource.links.appearsOn }
    public var otherVersions: MusicItemCollection<Album>? { resource.links.otherVersions }
    public var relatedAlbums: MusicItemCollection<Album>? { resource.links.relatedAlbums }
    public var relatedVideos: MusicItemCollection<MusicVideo>? { resource.links.relatedVideos }
}

extension Album: RevenantCatalogResource {
    static var catalogName: String { "albums" }
    static var filters: [(AnyKeyPath, String)] {
        [(\AlbumFilter.id as AnyKeyPath, "ids"), (\AlbumFilter.upc as AnyKeyPath, "filter[upc]")]
    }
}

// MARK: Artists

struct ArtistAttributes: RevenantResourceAttributes {
    static var resourceType: String { "artists" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var genreNames: [String]?
    var url: String?
}

struct ArtistLinks: RevenantResourceLinks {
    var albums: MusicItemCollection<Album>?
    var genres: MusicItemCollection<Genre>?
    var musicVideos: MusicItemCollection<MusicVideo>?
    var playlists: MusicItemCollection<Playlist>?
    var station: Station?
    var appearsOnAlbums: MusicItemCollection<Album>?
    var compilationAlbums: MusicItemCollection<Album>?
    var featuredAlbums: MusicItemCollection<Album>?
    var featuredPlaylists: MusicItemCollection<Playlist>?
    var fullAlbums: MusicItemCollection<Album>?
    var latestRelease: Album?
    var liveAlbums: MusicItemCollection<Album>?
    var similarArtists: MusicItemCollection<Artist>?
    var singles: MusicItemCollection<Album>?
    var topMusicVideos: MusicItemCollection<MusicVideo>?
    var topSongs: MusicItemCollection<Song>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        albums = try links.relations("albums", Album.self)
        genres = try links.relations("genres", Genre.self)
        musicVideos = try links.relations("music-videos", MusicVideo.self)
        playlists = try links.relations("playlists", Playlist.self)
        station = try links.first("station", Station.self)
        appearsOnAlbums = try links.views("appears-on-albums", Album.self)
        compilationAlbums = try links.views("compilation-albums", Album.self)
        featuredAlbums = try links.views("featured-albums", Album.self)
        featuredPlaylists = try links.views("featured-playlists", Playlist.self)
        fullAlbums = try links.views("full-albums", Album.self)
        latestRelease = try links.firstView("latest-release", Album.self)
        liveAlbums = try links.views("live-albums", Album.self)
        similarArtists = try links.views("similar-artists", Artist.self)
        singles = try links.views("singles", Album.self)
        topMusicVideos = try links.views("top-music-videos", MusicVideo.self)
        topSongs = try links.views("top-songs", Song.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("albums", albums), ("genres", genres), ("music-videos", musicVideos),
                                                 ("playlists", playlists), ("station", revenantSingle(station))],
                                     views: [("appears-on-albums", appearsOnAlbums), ("compilation-albums", compilationAlbums),
                                             ("featured-albums", featuredAlbums), ("featured-playlists", featuredPlaylists),
                                             ("full-albums", fullAlbums), ("latest-release", revenantSingle(latestRelease)),
                                             ("live-albums", liveAlbums), ("similar-artists", similarArtists), ("singles", singles),
                                             ("top-music-videos", topMusicVideos), ("top-songs", topSongs)], to: encoder)
    }
}

public struct Artist: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = ArtistFilter

    let resource: RevenantResource<ArtistAttributes, ArtistLinks>

    init(resource: RevenantResource<ArtistAttributes, ArtistLinks>) {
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

    public var albums: MusicItemCollection<Album>? { resource.links.albums }
    public var genres: MusicItemCollection<Genre>? { resource.links.genres }
    public var musicVideos: MusicItemCollection<MusicVideo>? { resource.links.musicVideos }
    public var playlists: MusicItemCollection<Playlist>? { resource.links.playlists }
    public var station: Station? { resource.links.station }
    public var appearsOnAlbums: MusicItemCollection<Album>? { resource.links.appearsOnAlbums }
    public var compilationAlbums: MusicItemCollection<Album>? { resource.links.compilationAlbums }
    public var featuredAlbums: MusicItemCollection<Album>? { resource.links.featuredAlbums }
    public var featuredPlaylists: MusicItemCollection<Playlist>? { resource.links.featuredPlaylists }
    public var fullAlbums: MusicItemCollection<Album>? { resource.links.fullAlbums }
    public var latestRelease: Album? { resource.links.latestRelease }
    public var liveAlbums: MusicItemCollection<Album>? { resource.links.liveAlbums }
    public var similarArtists: MusicItemCollection<Artist>? { resource.links.similarArtists }
    public var singles: MusicItemCollection<Album>? { resource.links.singles }
    public var topMusicVideos: MusicItemCollection<MusicVideo>? { resource.links.topMusicVideos }
    public var topSongs: MusicItemCollection<Song>? { resource.links.topSongs }
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }
}

extension Artist: RevenantCatalogResource {
    static var catalogName: String { "artists" }
    static var filters: [(AnyKeyPath, String)] {
        [(\ArtistFilter.id as AnyKeyPath, "ids")]
    }
}

// MARK: Playlists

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

struct PlaylistLinks: RevenantResourceLinks {
    var tracks: MusicItemCollection<Track>?
    var entries: MusicItemCollection<Playlist.Entry>?
    var curator: Curator?
    var radioShow: RadioShow?
    var featuredArtists: MusicItemCollection<Artist>?
    var moreByCurator: MusicItemCollection<Playlist>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        tracks = try links.relations("tracks", Track.self)
        entries = try links.relations("tracks", Playlist.Entry.self).map { Playlist.Entry.placed($0) }
        curator = try links.first("curator", Curator.self)
        radioShow = try links.first("curator", RadioShow.self)
        featuredArtists = try links.views("featured-artists", Artist.self)
        moreByCurator = try links.views("more-by-curator", Playlist.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("tracks", tracks), ("curator", revenantSingle(curator))],
                                     views: [("featured-artists", featuredArtists), ("more-by-curator", moreByCurator)], to: encoder)
    }
}

public struct Playlist: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = PlaylistFilter

    let resource: RevenantResource<PlaylistAttributes, PlaylistLinks>

    init(resource: RevenantResource<PlaylistAttributes, PlaylistLinks>) {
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

    public var tracks: MusicItemCollection<Track>? { resource.links.tracks }
    public var entries: MusicItemCollection<Playlist.Entry>? { resource.links.entries }
    public var curator: Curator? { resource.links.curator }
    public var radioShow: RadioShow? { resource.links.radioShow }
    public var featuredArtists: MusicItemCollection<Artist>? { resource.links.featuredArtists }
    public var moreByCurator: MusicItemCollection<Playlist>? { resource.links.moreByCurator }
    public var lastPlayedDate: Date? { resource.library.lastPlayedDate }
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }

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

    public struct Entry: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, MusicPropertyContainer, RevenantRelatable, MusicLibraryRequestable {

        public typealias LibraryFilter = LibraryPlaylistEntryFilter
        public typealias LibrarySortProperties = LibraryPlaylistEntrySortProperties

        public typealias ID = MusicItemID

        static func accepts(_ type: String) -> Bool { true }

        let trackID: MusicItemID
        let occurrence: Int
        let placement: Int
        let attributes: SongAttributes
        let library: RevenantLibraryFields
        public let item: Item?

        private enum TypeKey: String, CodingKey {
            case type
        }

        public init(from decoder: any Decoder) throws {
            let resource = try RevenantResource<SongAttributes, RevenantNoLinks>(from: decoder)
            let type = try decoder.container(keyedBy: TypeKey.self).decodeIfPresent(String.self, forKey: .type)
            trackID = resource.id
            occurrence = 0
            placement = 0
            attributes = resource.attributes
            library = RevenantLibraryFields()
            switch type {
            case "songs": item = .song(try Song(from: decoder))
            case "music-videos": item = .musicVideo(try MusicVideo(from: decoder))
            default: item = nil
            }
        }

        public func encode(to encoder: any Encoder) throws {
            try RevenantResource<SongAttributes, RevenantNoLinks>(id: trackID, attributes: attributes).encode(to: encoder)
        }

        init(trackID: MusicItemID, occurrence: Int, placement: Int, attributes: SongAttributes, item: Item?, library: RevenantLibraryFields) {
            self.trackID = trackID
            self.occurrence = occurrence
            self.placement = placement
            self.attributes = attributes
            self.item = item
            self.library = library
        }

        static func placed(_ entries: MusicItemCollection<Playlist.Entry>) -> MusicItemCollection<Playlist.Entry> {
            var seen: [MusicItemID: Int] = [:]
            return MusicItemCollection(entries.enumerated().map { index, entry in
                let occurrence = seen[entry.trackID, default: 0]
                seen[entry.trackID] = occurrence + 1
                return Playlist.Entry(trackID: entry.trackID, occurrence: occurrence, placement: index,
                                      attributes: entry.attributes, item: entry.item, library: entry.library)
            })
        }

        public var id: MusicItemID { MusicItemID("\(trackID.rawValue)_\(occurrence)") }
        public var position: Int { placement }
        public var title: String { attributes.name ?? "" }
        public var artistName: String { attributes.artistName ?? "" }
        public var albumTitle: String? { attributes.albumName }
        public var artistURL: URL? { RevenantDate.url(attributes.artistUrl) }
        public var artwork: Artwork? { attributes.artwork.map { Artwork(attributes: $0) } }
        public var contentRating: ContentRating? { attributes.contentRating }
        public var duration: TimeInterval? { attributes.durationInMillis.map { TimeInterval($0) / 1000 } }
        public var editorialNotes: EditorialNotes? { attributes.editorialNotes }
        public var genreNames: [String] { attributes.genreNames ?? [] }
        public var isrc: String? { attributes.isrc }
        public var playParameters: PlayParameters? { attributes.playParams }
        public var previewAssets: [PreviewAsset]? { attributes.previews }
        public var releaseDate: Date? { RevenantDate.parse(attributes.releaseDate) }
        public var url: URL? { RevenantDate.url(attributes.url) }
        public var lastPlayedDate: Date? { library.lastPlayedDate }
        public var libraryAddedDate: Date? { library.libraryAddedDate }
        public var playCount: Int? { library.playCount }

        public enum Item: MusicItem, Equatable, Hashable, Identifiable, Sendable, PlayableMusicItem, Codable {
            case song(Song)
            case musicVideo(MusicVideo)

            public var id: MusicItemID {
                switch self {
                case .song(let song): return song.id
                case .musicVideo(let video): return video.id
                }
            }

            public var playParameters: PlayParameters? {
                switch self {
                case .song(let song): return song.playParameters
                case .musicVideo(let video): return video.playParameters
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

            public var artistURL: URL? {
                switch self {
                case .song(let song): return song.artistURL
                case .musicVideo(let video): return video.artistURL
                }
            }

            public var artwork: Artwork? {
                switch self {
                case .song(let song): return song.artwork
                case .musicVideo(let video): return video.artwork
                }
            }

            public var contentRating: ContentRating? {
                switch self {
                case .song(let song): return song.contentRating
                case .musicVideo(let video): return video.contentRating
                }
            }

            public var duration: TimeInterval? {
                switch self {
                case .song(let song): return song.duration
                case .musicVideo(let video): return video.duration
                }
            }

            public var editorialNotes: EditorialNotes? {
                switch self {
                case .song(let song): return song.editorialNotes
                case .musicVideo(let video): return video.editorialNotes
                }
            }

            public var genreNames: [String] {
                switch self {
                case .song(let song): return song.genreNames
                case .musicVideo(let video): return video.genreNames
                }
            }

            public var isrc: String? {
                switch self {
                case .song(let song): return song.isrc
                case .musicVideo(let video): return video.isrc
                }
            }

            public var previewAssets: [PreviewAsset]? {
                switch self {
                case .song(let song): return song.previewAssets
                case .musicVideo(let video): return video.previewAssets
                }
            }

            public var releaseDate: Date? {
                switch self {
                case .song(let song): return song.releaseDate
                case .musicVideo(let video): return video.releaseDate
                }
            }

            public var url: URL? {
                switch self {
                case .song(let song): return song.url
                case .musicVideo(let video): return video.url
                }
            }

            public var lastPlayedDate: Date? {
                switch self {
                case .song(let song): return song.lastPlayedDate
                case .musicVideo(let video): return video.lastPlayedDate
                }
            }

            public var libraryAddedDate: Date? {
                switch self {
                case .song(let song): return song.libraryAddedDate
                case .musicVideo(let video): return video.libraryAddedDate
                }
            }

            public var playCount: Int? {
                switch self {
                case .song(let song): return song.playCount
                case .musicVideo(let video): return video.playCount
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
                    throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Entry.Item cannot be decoded from type \(type)"))
                }
            }

            public func encode(to encoder: any Encoder) throws {
                switch self {
                case .song(let song): try song.encode(to: encoder)
                case .musicVideo(let video): try video.encode(to: encoder)
                }
            }
        }
    }
}

extension Playlist: RevenantCatalogResource {
    static var catalogName: String { "playlists" }
    static var filters: [(AnyKeyPath, String)] {
        [(\PlaylistFilter.id as AnyKeyPath, "ids")]
    }
}

// MARK: Music videos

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

struct MusicVideoLinks: RevenantResourceLinks {
    var albums: MusicItemCollection<Album>?
    var artists: MusicItemCollection<Artist>?
    var genres: MusicItemCollection<Genre>?
    var songs: MusicItemCollection<Song>?
    var moreByArtist: MusicItemCollection<MusicVideo>?
    var moreInGenre: MusicItemCollection<MusicVideo>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        albums = try links.relations("albums", Album.self)
        artists = try links.relations("artists", Artist.self)
        genres = try links.relations("genres", Genre.self)
        songs = try links.relations("songs", Song.self)
        moreByArtist = try links.views("more-by-artist", MusicVideo.self)
        moreInGenre = try links.views("more-in-genre", MusicVideo.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("albums", albums), ("artists", artists), ("genres", genres), ("songs", songs)],
                                     views: [("more-by-artist", moreByArtist), ("more-in-genre", moreInGenre)], to: encoder)
    }
}

public struct MusicVideo: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, PlayableMusicItem, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = MusicVideoFilter

    let resource: RevenantResource<MusicVideoAttributes, MusicVideoLinks>

    init(resource: RevenantResource<MusicVideoAttributes, MusicVideoLinks>) {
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

    public var albums: MusicItemCollection<Album>? { resource.links.albums }
    public var artists: MusicItemCollection<Artist>? { resource.links.artists }
    public var genres: MusicItemCollection<Genre>? { resource.links.genres }
    public var songs: MusicItemCollection<Song>? { resource.links.songs }
    public var moreByArtist: MusicItemCollection<MusicVideo>? { resource.links.moreByArtist }
    public var moreInGenre: MusicItemCollection<MusicVideo>? { resource.links.moreInGenre }
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }
    public var lastPlayedDate: Date? { resource.library.lastPlayedDate }
    public var playCount: Int? { resource.library.playCount }
    public var startTime: TimeInterval? { nil }
    public var endTime: TimeInterval? { nil }
    public var isPreview: Bool { false }
}

extension MusicVideo: RevenantCatalogResource {
    static var catalogName: String { "music-videos" }
    static var filters: [(AnyKeyPath, String)] {
        [(\MusicVideoFilter.id as AnyKeyPath, "ids"), (\MusicVideoFilter.isrc as AnyKeyPath, "filter[isrc]")]
    }
}

// MARK: Stations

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

    let resource: RevenantResource<StationAttributes, RevenantNoLinks>

    init(resource: RevenantResource<StationAttributes, RevenantNoLinks>) {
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

// MARK: Genres

struct GenreAttributes: RevenantResourceAttributes {
    static var resourceType: String { "genres" }
    var name: String?
    var parentId: String?
    var parentName: String?
}

public struct Genre: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicCatalogTopLevelResourceRequesting {

    public typealias ID = MusicItemID
    public typealias FilterType = GenreFilter

    let resource: RevenantResource<GenreAttributes, RevenantNoLinks>

    init(resource: RevenantResource<GenreAttributes, RevenantNoLinks>) {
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
    public var libraryAddedDate: Date? { resource.library.libraryAddedDate }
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

// MARK: Curators

struct CuratorAttributes: RevenantResourceAttributes {
    static var resourceType: String { "curators" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var kind: Curator.Kind?
    var url: String?
}

struct CuratorLinks: RevenantResourceLinks {
    var playlists: MusicItemCollection<Playlist>?

    init() {}

    init(from decoder: any Decoder) throws {
        playlists = try RevenantLinkReader(decoder).relations("playlists", Playlist.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("playlists", playlists)], views: [], to: encoder)
    }
}

public struct Curator: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = CuratorFilter

    let resource: RevenantResource<CuratorAttributes, CuratorLinks>

    init(resource: RevenantResource<CuratorAttributes, CuratorLinks>) {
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
    public var playlists: MusicItemCollection<Playlist>? { resource.links.playlists }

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

// MARK: Record labels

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

struct RecordLabelLinks: RevenantResourceLinks {
    var latestReleases: MusicItemCollection<Album>?
    var topReleases: MusicItemCollection<Album>?

    init() {}

    init(from decoder: any Decoder) throws {
        let links = try RevenantLinkReader(decoder)
        latestReleases = try links.views("latest-releases", Album.self)
        topReleases = try links.views("top-releases", Album.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [], views: [("latest-releases", latestReleases), ("top-releases", topReleases)], to: encoder)
    }
}

public struct RecordLabel: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = RecordLabelFilter

    let resource: RevenantResource<RecordLabelAttributes, RecordLabelLinks>

    init(resource: RevenantResource<RecordLabelAttributes, RecordLabelLinks>) {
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
    public var latestReleases: MusicItemCollection<Album>? { resource.links.latestReleases }
    public var topReleases: MusicItemCollection<Album>? { resource.links.topReleases }
}

extension RecordLabel: RevenantCatalogResource {
    static var catalogName: String { "record-labels" }
    static var filters: [(AnyKeyPath, String)] {
        [(\RecordLabelFilter.id as AnyKeyPath, "ids")]
    }
}

// MARK: Radio shows

struct RadioShowAttributes: RevenantResourceAttributes {
    static var resourceType: String { "radio-shows" }
    var name: String?
    var artwork: ArtworkAttributes?
    var editorialNotes: EditorialNotes?
    var hostName: String?
    var url: String?
}

struct RadioShowLinks: RevenantResourceLinks {
    var playlists: MusicItemCollection<Playlist>?

    init() {}

    init(from decoder: any Decoder) throws {
        playlists = try RevenantLinkReader(decoder).relations("playlists", Playlist.self)
    }

    func encode(to encoder: any Encoder) throws {
        try RevenantLinkWriter.write(relations: [("playlists", playlists)], views: [], to: encoder)
    }
}

public struct RadioShow: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, FilterableMusicItem, MusicCatalogSearchable, MusicPropertyContainer {

    public typealias ID = MusicItemID
    public typealias FilterType = RadioShowFilter

    let resource: RevenantResource<RadioShowAttributes, RadioShowLinks>

    init(resource: RevenantResource<RadioShowAttributes, RadioShowLinks>) {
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
    public var playlists: MusicItemCollection<Playlist>? { resource.links.playlists }
}

extension RadioShow: RevenantCatalogResource {
    static var catalogName: String { "radio-shows" }
    static var filters: [(AnyKeyPath, String)] {
        [(\RadioShowFilter.id as AnyKeyPath, "ids")]
    }
}

// MARK: Tracks

public enum Track: MusicItem, Equatable, Hashable, Identifiable, Sendable, Codable, RevenantRelatable {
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

    public var albums: MusicItemCollection<Album>? {
        if case .song(let song) = self { return song.albums }
        return nil
    }

    public var artists: MusicItemCollection<Artist>? {
        switch self {
        case .song(let song): return song.artists
        case .musicVideo(let video): return video.artists
        }
    }

    public var genres: MusicItemCollection<Genre>? {
        switch self {
        case .song(let song): return song.genres
        case .musicVideo(let video): return video.genres
        }
    }

    public var libraryAddedDate: Date? {
        switch self {
        case .song(let song): return song.libraryAddedDate
        case .musicVideo(let video): return video.libraryAddedDate
        }
    }

    public var lastPlayedDate: Date? {
        switch self {
        case .song(let song): return song.lastPlayedDate
        case .musicVideo(let video): return video.lastPlayedDate
        }
    }

    public var playCount: Int? {
        switch self {
        case .song(let song): return song.playCount
        case .musicVideo(let video): return video.playCount
        }
    }

    public var artistURL: URL? {
        switch self {
        case .song(let song): return song.artistURL
        case .musicVideo(let video): return video.artistURL
        }
    }

    public var contentRating: ContentRating? {
        switch self {
        case .song(let song): return song.contentRating
        case .musicVideo(let video): return video.contentRating
        }
    }

    public var discNumber: Int? {
        switch self {
        case .song(let song): return song.discNumber
        case .musicVideo: return nil
        }
    }

    public var editorialNotes: EditorialNotes? {
        switch self {
        case .song(let song): return song.editorialNotes
        case .musicVideo(let video): return video.editorialNotes
        }
    }

    public var endTime: TimeInterval? {
        switch self {
        case .song(let song): return song.endTime
        case .musicVideo(let video): return video.endTime
        }
    }

    public var startTime: TimeInterval? {
        switch self {
        case .song(let song): return song.startTime
        case .musicVideo(let video): return video.startTime
        }
    }

    public var genreNames: [String] {
        switch self {
        case .song(let song): return song.genreNames
        case .musicVideo(let video): return video.genreNames
        }
    }

    public var isrc: String? {
        switch self {
        case .song(let song): return song.isrc
        case .musicVideo(let video): return video.isrc
        }
    }

    public var previewAssets: [PreviewAsset]? {
        switch self {
        case .song(let song): return song.previewAssets
        case .musicVideo(let video): return video.previewAssets
        }
    }

    public var releaseDate: Date? {
        switch self {
        case .song(let song): return song.releaseDate
        case .musicVideo(let video): return video.releaseDate
        }
    }

    public var trackNumber: Int? {
        switch self {
        case .song(let song): return song.trackNumber
        case .musicVideo(let video): return video.trackNumber
        }
    }

    public var workName: String? {
        switch self {
        case .song(let song): return song.workName
        case .musicVideo(let video): return video.workName
        }
    }

    static func accepts(_ type: String) -> Bool {
        type == "songs" || type == "music-videos"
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
