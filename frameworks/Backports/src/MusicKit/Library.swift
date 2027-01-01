import Foundation

public protocol MusicLibraryRequestable: MusicItem {
    associatedtype LibraryFilter
    associatedtype LibrarySortProperties
}

public protocol MusicLibrarySectionRequestable {}

public protocol MusicLibraryRequestFilterValueEquatable {}

public protocol MusicLibraryRequestFilterValueMembershipComparable {}

extension Bool: MusicLibraryRequestFilterValueEquatable {}

extension MusicItemID: MusicLibraryRequestFilterValueEquatable, MusicLibraryRequestFilterValueMembershipComparable {}

extension String: MusicLibraryRequestFilterValueEquatable, MusicLibraryRequestFilterValueMembershipComparable {}

public protocol LibrarySongFilter {
    var id: MusicItemID { get }
    var albums: MusicItemCollection<Album>? { get }
    var artists: MusicItemCollection<Artist>? { get }
    var genres: MusicItemCollection<Genre>? { get }
    var albumTitle: String? { get }
    var artistName: String? { get }
    var composerName: String? { get }
    var title: String { get }
}

public protocol LibrarySongSortProperties {
    var albumTitle: String? { get }
    var artistName: String? { get }
    var composerName: String? { get }
    var discNumber: Int? { get }
    var duration: TimeInterval? { get }
    var lastPlayedDate: Date? { get }
    var libraryAddedDate: Date? { get }
    var playCount: Int? { get }
    var title: String { get }
    var trackNumber: Int? { get }
}

public protocol LibraryAlbumFilter {
    var id: MusicItemID { get }
    var isCompilation: Bool? { get }
    var artists: MusicItemCollection<Artist>? { get }
    var genres: MusicItemCollection<Genre>? { get }
    var title: String { get }
    var artistName: String { get }
}

public protocol LibraryAlbumSortProperties {
    var artistName: String { get }
    var releaseDate: Date? { get }
    var title: String { get }
    var trackCount: Int { get }
    var lastPlayedDate: Date? { get }
    var libraryAddedDate: Date? { get }
}

public protocol LibraryArtistFilter {
    var id: MusicItemID { get }
    var genres: MusicItemCollection<Genre>? { get }
    var playlists: MusicItemCollection<Playlist>? { get }
    var name: String { get }
}

public protocol LibraryArtistSortProperties {
    var albumCount: Int? { get }
    var libraryAddedDate: Date? { get }
    var name: String { get }
}

public protocol LibraryPlaylistEntryFilter {
    var id: MusicItemID { get }
}

public protocol LibraryPlaylistEntrySortProperties {
}

public protocol LibraryPlaylistFilter {
    var id: MusicItemID { get }
    var name: String { get }
}

public protocol LibraryPlaylistSortProperties {
    var lastPlayedDate: Date? { get }
    var libraryAddedDate: Date? { get }
    var name: String { get }
}

public protocol LibraryMusicVideoFilter {
    var id: MusicItemID { get }
    var albums: MusicItemCollection<Album>? { get }
    var artists: MusicItemCollection<Artist>? { get }
    var genres: MusicItemCollection<Genre>? { get }
    var albumTitle: String? { get }
    var artistName: String? { get }
    var title: String { get }
}

public protocol LibraryMusicVideoSortProperties {
    var albumTitle: String? { get }
    var artistName: String? { get }
    var duration: TimeInterval? { get }
    var lastPlayedDate: Date? { get }
    var libraryAddedDate: Date? { get }
    var playCount: Int? { get }
    var title: String { get }
    var trackNumber: Int? { get }
}

public protocol LibraryGenreFilter {
    var id: MusicItemID { get }
    var name: String { get }
}

public protocol LibraryGenreSortProperties {
    var libraryAddedDate: Date? { get }
    var name: String { get }
}

public protocol LibraryTrackFilter {
    var id: MusicItemID { get }
    var albums: MusicItemCollection<Album>? { get }
    var artists: MusicItemCollection<Artist>? { get }
    var genres: MusicItemCollection<Genre>? { get }
    var albumTitle: String? { get }
    var artistName: String? { get }
    var title: String { get }
}

public protocol LibraryTrackSortProperties {
    var albumTitle: String? { get }
    var artistName: String? { get }
    var discNumber: Int? { get }
    var duration: TimeInterval? { get }
    var lastPlayedDate: Date? { get }
    var libraryAddedDate: Date? { get }
    var playCount: Int? { get }
    var title: String { get }
    var trackNumber: Int? { get }
}

extension Song: MusicLibraryRequestable {
    public typealias LibraryFilter = LibrarySongFilter
    public typealias LibrarySortProperties = LibrarySongSortProperties
}

extension Album: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryAlbumFilter
    public typealias LibrarySortProperties = LibraryAlbumSortProperties
}

extension Artist: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryArtistFilter
    public typealias LibrarySortProperties = LibraryArtistSortProperties
}

extension Playlist: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryPlaylistFilter
    public typealias LibrarySortProperties = LibraryPlaylistSortProperties
}

extension MusicVideo: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryMusicVideoFilter
    public typealias LibrarySortProperties = LibraryMusicVideoSortProperties
}

extension Genre: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryGenreFilter
    public typealias LibrarySortProperties = LibraryGenreSortProperties
}

extension Track: MusicLibraryRequestable {
    public typealias LibraryFilter = LibraryTrackFilter
    public typealias LibrarySortProperties = LibraryTrackSortProperties
}

public struct MusicLibraryRequest<MusicItemType>: Sendable where MusicItemType: MusicLibraryRequestable {

    public var limit: Int = Int.max
    public var offset: Int = 0
    public var includeOnlyDownloadedContent: Bool = false
    var predicates: [RevenantLibraryPredicate] = []
    var orderings: [RevenantLibraryOrdering] = []

    public init() {}

    public mutating func filter<RelatedMusicItemType>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, MusicItemCollection<RelatedMusicItemType>?>, contains relatedItem: RelatedMusicItemType) where RelatedMusicItemType: MusicItem {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .unsupported))
    }

    public mutating func filter(matching keyPath: KeyPath<MusicItemType.LibraryFilter, String>, contains text: String) {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .contains(text)))
    }

    public mutating func filter(matching keyPath: KeyPath<MusicItemType.LibraryFilter, String?>, contains text: String) {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .contains(text)))
    }

    public mutating func filter<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value>, equalTo value: Value) where Value: MusicLibraryRequestFilterValueEquatable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .equal(RevenantLibraryValue(any: value))))
    }

    public mutating func filter<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value?>, equalTo value: Value?) where Value: MusicLibraryRequestFilterValueEquatable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .equal(RevenantLibraryValue(any: value as Any))))
    }

    public mutating func filter<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value>, memberOf values: [Value]) where Value: MusicLibraryRequestFilterValueMembershipComparable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .member(values.map { RevenantLibraryValue(any: $0) })))
    }

    public mutating func filter<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value?>, memberOf values: [Value?]) where Value: MusicLibraryRequestFilterValueMembershipComparable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .member(values.map { RevenantLibraryValue(any: $0 as Any) })))
    }

    public mutating func filter(text: String) {
        predicates.append(RevenantLibraryPredicate(keyPath: nil, operation: .anyText(text)))
    }

    public mutating func sort<Value>(by keyPath: KeyPath<MusicItemType.LibrarySortProperties, Value>, ascending: Bool) {
        orderings.append(RevenantLibraryOrdering(keyPath: keyPath as AnyKeyPath, ascending: ascending))
    }
}

public struct MusicLibraryResponse<MusicItemType>: Sendable where MusicItemType: MusicItem {

    public let items: MusicItemCollection<MusicItemType>

    public init(items: MusicItemCollection<MusicItemType>) {
        self.items = items
    }
}

extension MusicLibraryResponse: Equatable where MusicItemType: Equatable {
    public static func == (a: MusicLibraryResponse<MusicItemType>, b: MusicLibraryResponse<MusicItemType>) -> Bool {
        a.items == b.items
    }
}

extension MusicLibraryResponse: Hashable where MusicItemType: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(items)
    }
}

public struct TitledSection: Equatable, Hashable, Identifiable, Sendable, MusicLibrarySectionRequestable {

    public let title: String

    public typealias ID = MusicItemID

    public var id: MusicItemID { MusicItemID(title) }
}

@dynamicMemberLookup
public struct MusicLibrarySection<SectionType, MusicItemType> where SectionType: MusicLibrarySectionRequestable, MusicItemType: MusicLibraryRequestable {

    public let items: MusicItemCollection<MusicItemType>
    let section: SectionType

    init(section: SectionType, items: MusicItemCollection<MusicItemType>) {
        self.section = section
        self.items = items
    }

    public subscript<T>(dynamicMember keyPath: KeyPath<SectionType, T>) -> T {
        section[keyPath: keyPath]
    }
}

extension MusicLibrarySection: Identifiable {
    public var id: MusicItemID {
        (section as? TitledSection)?.id ?? MusicItemID("")
    }

    public typealias ID = MusicItemID
}

public struct MusicLibrarySectionedRequest<SectionType, MusicItemType> where SectionType: MusicLibrarySectionRequestable, MusicItemType: MusicLibraryRequestable {

    public var limit: Int = Int.max
    public var offset: Int = 0
    public var includeOnlyDownloadedContent: Bool = false
    var predicates: [RevenantLibraryPredicate] = []
    var orderings: [RevenantLibraryOrdering] = []

    public init() {}

    public mutating func filterItems<RelatedMusicItemType>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, MusicItemCollection<RelatedMusicItemType>?>, contains relatedItem: RelatedMusicItemType) where RelatedMusicItemType: MusicItem {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .unsupported))
    }

    public mutating func filterItems(matching keyPath: KeyPath<MusicItemType.LibraryFilter, String>, contains text: String) {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .contains(text)))
    }

    public mutating func filterItems<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value>, equalTo value: Value) where Value: MusicLibraryRequestFilterValueEquatable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .equal(RevenantLibraryValue(any: value))))
    }

    public mutating func filterItems<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value?>, equalTo value: Value?) where Value: MusicLibraryRequestFilterValueEquatable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .equal(RevenantLibraryValue(any: value as Any))))
    }

    public mutating func filterItems<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value>, memberOf values: [Value]) where Value: MusicLibraryRequestFilterValueMembershipComparable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .member(values.map { RevenantLibraryValue(any: $0) })))
    }

    public mutating func filterItems<Value>(matching keyPath: KeyPath<MusicItemType.LibraryFilter, Value?>, memberOf values: [Value?]) where Value: MusicLibraryRequestFilterValueMembershipComparable {
        predicates.append(RevenantLibraryPredicate(keyPath: keyPath as AnyKeyPath, operation: .member(values.map { RevenantLibraryValue(any: $0 as Any) })))
    }

    public mutating func filterItems(text: String) {
        predicates.append(RevenantLibraryPredicate(keyPath: nil, operation: .anyText(text)))
    }

    public mutating func sortItems<Value>(by keyPath: KeyPath<MusicItemType.LibrarySortProperties, Value>, ascending: Bool) {
        orderings.append(RevenantLibraryOrdering(keyPath: keyPath as AnyKeyPath, ascending: ascending))
    }
}

public struct MusicLibrarySectionedResponse<SectionType, MusicItemType> where SectionType: MusicLibrarySectionRequestable, MusicItemType: MusicLibraryRequestable {

    public let sections: [MusicLibrarySection<SectionType, MusicItemType>]

    public init(sections: [MusicLibrarySection<SectionType, MusicItemType>]) {
        self.sections = sections
    }
}

public protocol MusicLibrarySearchable: MusicItem {}

extension Album: MusicLibrarySearchable {}
extension Artist: MusicLibrarySearchable {}
extension MusicVideo: MusicLibrarySearchable {}
extension Playlist: MusicLibrarySearchable {}
extension Song: MusicLibrarySearchable {}

public struct MusicLibrarySearchRequest: Equatable, Hashable, Sendable {

    public let term: String
    public var types: [any MusicLibrarySearchable.Type]
    public var includeTopResults: Bool
    public var limit: Int

    public init(term: String, types: [any MusicLibrarySearchable.Type]) {
        self.term = term
        self.types = types
        self.includeTopResults = false
        self.limit = Int.max
    }

    public static func == (a: MusicLibrarySearchRequest, b: MusicLibrarySearchRequest) -> Bool {
        a.term == b.term && a.typeNames == b.typeNames && a.includeTopResults == b.includeTopResults && a.limit == b.limit
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(term)
        hasher.combine(typeNames)
        hasher.combine(includeTopResults)
        hasher.combine(limit)
    }

    var typeNames: [String] {
        types.map { String(describing: $0) }
    }
}

public struct MusicLibrarySearchResponse: Equatable, Hashable, Sendable {

    public let albums: MusicItemCollection<Album>
    public let artists: MusicItemCollection<Artist>
    public let musicVideos: MusicItemCollection<MusicVideo>
    public let playlists: MusicItemCollection<Playlist>
    public let songs: MusicItemCollection<Song>
    public let topResults: MusicItemCollection<MusicLibrarySearchResponse.TopResult>

    public init(albums: MusicItemCollection<Album>, artists: MusicItemCollection<Artist>, musicVideos: MusicItemCollection<MusicVideo>,
                playlists: MusicItemCollection<Playlist>, songs: MusicItemCollection<Song>, topResults: MusicItemCollection<MusicLibrarySearchResponse.TopResult>) {
        self.albums = albums
        self.artists = artists
        self.musicVideos = musicVideos
        self.playlists = playlists
        self.songs = songs
        self.topResults = topResults
    }

    public enum TopResult: MusicItem, Equatable, Hashable, Identifiable, Sendable {
        case album(Album)
        case artist(Artist)
        case musicVideo(MusicVideo)
        case playlist(Playlist)
        case song(Song)

        public typealias ID = MusicItemID

        public var id: MusicItemID {
            switch self {
            case .album(let item): return item.id
            case .artist(let item): return item.id
            case .musicVideo(let item): return item.id
            case .playlist(let item): return item.id
            case .song(let item): return item.id
            }
        }

        public var title: String {
            switch self {
            case .album(let item): return item.title
            case .artist(let item): return item.name
            case .musicVideo(let item): return item.title
            case .playlist(let item): return item.name
            case .song(let item): return item.title
            }
        }

        public var artwork: Artwork? {
            switch self {
            case .album(let item): return item.artwork
            case .artist(let item): return item.artwork
            case .musicVideo(let item): return item.artwork
            case .playlist(let item): return item.artwork
            case .song(let item): return item.artwork
            }
        }
    }
}

public class MusicLibrary {

    public static let shared = MusicLibrary()

    private init() {}

    public func add<MusicItemType>(_ item: MusicItemType) async throws where MusicItemType: MusicLibraryAddable {
        throw MusicLibrary.Error.permissionDenied
    }

    @discardableResult
    public func add<MusicItemType>(_ item: MusicItemType, to playlist: Playlist) async throws -> Playlist where MusicItemType: MusicPlaylistAddable {
        throw MusicLibrary.Error.permissionDenied
    }

    @discardableResult
    public func createPlaylist(name: String, description: String? = nil, authorDisplayName: String? = nil) async throws -> Playlist {
        throw MusicLibrary.Error.permissionDenied
    }

    @discardableResult
    public func createPlaylist<S, MusicPlaylistAddableType>(name: String, description: String? = nil, authorDisplayName: String? = nil, items: S) async throws -> Playlist where S: Sequence, MusicPlaylistAddableType: MusicPlaylistAddable, MusicPlaylistAddableType == S.Element {
        throw MusicLibrary.Error.permissionDenied
    }

    @discardableResult
    public func edit(_ playlist: Playlist, name: String? = nil, description: String? = nil, authorDisplayName: String? = nil) async throws -> Playlist {
        throw MusicLibrary.Error.permissionDenied
    }

    @discardableResult
    public func edit<S, MusicPlaylistAddableType>(_ playlist: Playlist, name: String? = nil, description: String? = nil, authorDisplayName: String? = nil, items: S) async throws -> Playlist where S: Sequence, MusicPlaylistAddableType: MusicPlaylistAddable, MusicPlaylistAddableType == S.Element {
        throw MusicLibrary.Error.permissionDenied
    }

    public enum Error: String, LocalizedError, Sendable, CustomStringConvertible {
        case unknown
        case permissionDenied
        case unableToAddItem
        case itemAlreadyAdded
        case playlistNotInLibrary
        case addToPlaylistFailed
        case createPlaylistFailed
        case editPlaylistFailed

        public var description: String { rawValue }

        public var errorDescription: String? {
            switch self {
            case .permissionDenied: return "The application is not allowed to change the Apple Music library."
            default: return "The Apple Music library could not be changed."
            }
        }

        public var failureReason: String? { nil }
        public var recoverySuggestion: String? { nil }
        public var helpAnchor: String? { nil }
    }
}

public protocol MusicLibraryAddable: MusicItem {}

public protocol MusicPlaylistAddable: MusicItem {}

extension Song: MusicLibraryAddable {}

extension Song: MusicPlaylistAddable {}

enum RevenantLibraryValue: Equatable {
    case none
    case string(String)
    case number(Double)
    case date(Date)
    case bool(Bool)

    init(_ value: String?) { self = value.map { .string($0) } ?? .none }
    init(_ value: Int?) { self = value.map { .number(Double($0)) } ?? .none }
    init(_ value: TimeInterval?) { self = value.map { .number($0) } ?? .none }
    init(_ value: Date?) { self = value.map { .date($0) } ?? .none }
    init(_ value: Bool?) { self = value.map { .bool($0) } ?? .none }

    init(any value: Any) {
        if let text = value as? String {
            self = .string(text)
        } else if let id = value as? MusicItemID {
            self = .string(id.rawValue)
        } else if let flag = value as? Bool {
            self = .bool(flag)
        } else if let count = value as? Int {
            self = .number(Double(count))
        } else if let number = value as? Double {
            self = .number(number)
        } else if let date = value as? Date {
            self = .date(date)
        } else {
            self = .none
        }
    }

    func precedes(_ other: RevenantLibraryValue) -> Bool {
        switch (self, other) {
        case (.none, .none): return false
        case (.none, _): return false
        case (_, .none): return true
        case let (.string(a), .string(b)): return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        case let (.number(a), .number(b)): return a < b
        case let (.date(a), .date(b)): return a < b
        case let (.bool(a), .bool(b)): return !a && b
        default: return false
        }
    }

    func contains(_ text: String) -> Bool {
        guard case .string(let value) = self else { return false }
        return value.range(of: text, options: .caseInsensitive) != nil
    }
}

struct RevenantLibraryPredicate {

    enum Operation {
        case contains(String)
        case equal(RevenantLibraryValue)
        case member([RevenantLibraryValue])
        case anyText(String)
        case unsupported
    }

    let keyPath: AnyKeyPath?
    let operation: Operation
}

struct RevenantLibraryOrdering {
    let keyPath: AnyKeyPath
    let ascending: Bool
}

protocol RevenantLibraryItem {
    static var filterValues: [(AnyKeyPath, (Self) -> RevenantLibraryValue)] { get }
    static var sortValues: [(AnyKeyPath, (Self) -> RevenantLibraryValue)] { get }
    var isDownloaded: Bool { get }
}

enum RevenantLibraryPage {

    static func apply<Item: RevenantLibraryItem>(_ items: [Item], predicates: [RevenantLibraryPredicate], orderings: [RevenantLibraryOrdering],
                                                 downloadedOnly: Bool, offset: Int, limit: Int) throws -> [Item] {
        var result = downloadedOnly ? items.filter { $0.isDownloaded } : items
        for predicate in predicates {
            result = try result.filter { item in try matches(item, predicate) }
        }
        for ordering in orderings.reversed() {
            guard let value = Item.sortValues.first(where: { $0.0 == ordering.keyPath })?.1 else {
                throw RevenantMusicError.unsupportedRequest
            }
            result = stableSorted(result, by: value, ascending: ordering.ascending)
        }
        let start = min(max(offset, 0), result.count)
        let end = limit == Int.max ? result.count : min(result.count, start + max(limit, 0))
        return Array(result[start..<end])
    }

    static func matches<Item: RevenantLibraryItem>(_ item: Item, _ predicate: RevenantLibraryPredicate) throws -> Bool {
        switch predicate.operation {
        case .unsupported:
            throw RevenantMusicError.unsupportedRequest
        case .anyText(let text):
            return Item.filterValues.contains { $0.1(item).contains(text) }
        case .contains(let text):
            guard let value = Item.filterValues.first(where: { $0.0 == predicate.keyPath })?.1 else {
                throw RevenantMusicError.unsupportedRequest
            }
            return value(item).contains(text)
        case .equal(let expected):
            guard let value = Item.filterValues.first(where: { $0.0 == predicate.keyPath })?.1 else {
                throw RevenantMusicError.unsupportedRequest
            }
            return value(item) == expected
        case .member(let expected):
            guard let value = Item.filterValues.first(where: { $0.0 == predicate.keyPath })?.1 else {
                throw RevenantMusicError.unsupportedRequest
            }
            return expected.contains(value(item))
        }
    }

    static func stableSorted<Item>(_ items: [Item], by value: (Item) -> RevenantLibraryValue, ascending: Bool) -> [Item] {
        items.enumerated().sorted { left, right in
            let a = value(left.element)
            let b = value(right.element)
            if a == b { return left.offset < right.offset }
            if b == .none { return true }
            if a == .none { return false }
            return ascending ? a.precedes(b) : b.precedes(a)
        }.map { $0.element }
    }
}

extension MusicLibrarySection: Sendable where SectionType: Sendable, MusicItemType: Sendable {}

extension MusicLibrarySectionedResponse: Sendable where SectionType: Sendable, MusicItemType: Sendable {}
