import Foundation

public protocol MusicLibraryAddable: MusicItem {}

public protocol MusicPlaylistAddable: MusicItem {}

@available(macOS, unavailable)
extension Song: MusicLibraryAddable {}

@available(macOS, unavailable)
extension Song: MusicPlaylistAddable {}

@available(macOS, unavailable)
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
    }
}
