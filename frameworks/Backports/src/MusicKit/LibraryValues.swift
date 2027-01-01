import Foundation

extension Song: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Song) -> RevenantLibraryValue)] {
        [
            (\LibrarySongFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibrarySongFilter.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibrarySongFilter.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibrarySongFilter.composerName as AnyKeyPath, { RevenantLibraryValue($0.composerName) }),
            (\LibrarySongFilter.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Song) -> RevenantLibraryValue)] {
        [
            (\LibrarySongSortProperties.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibrarySongSortProperties.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibrarySongSortProperties.composerName as AnyKeyPath, { RevenantLibraryValue($0.composerName) }),
            (\LibrarySongSortProperties.discNumber as AnyKeyPath, { RevenantLibraryValue($0.discNumber) }),
            (\LibrarySongSortProperties.duration as AnyKeyPath, { RevenantLibraryValue($0.duration) }),
            (\LibrarySongSortProperties.lastPlayedDate as AnyKeyPath, { RevenantLibraryValue($0.lastPlayedDate) }),
            (\LibrarySongSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibrarySongSortProperties.playCount as AnyKeyPath, { RevenantLibraryValue($0.playCount) }),
            (\LibrarySongSortProperties.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
            (\LibrarySongSortProperties.trackNumber as AnyKeyPath, { RevenantLibraryValue($0.trackNumber) }),
        ]
    }
}

extension Album: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Album) -> RevenantLibraryValue)] {
        [
            (\LibraryAlbumFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryAlbumFilter.isCompilation as AnyKeyPath, { RevenantLibraryValue($0.isCompilation) }),
            (\LibraryAlbumFilter.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
            (\LibraryAlbumFilter.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Album) -> RevenantLibraryValue)] {
        [
            (\LibraryAlbumSortProperties.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibraryAlbumSortProperties.releaseDate as AnyKeyPath, { RevenantLibraryValue($0.releaseDate) }),
            (\LibraryAlbumSortProperties.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
            (\LibraryAlbumSortProperties.trackCount as AnyKeyPath, { RevenantLibraryValue($0.trackCount) }),
            (\LibraryAlbumSortProperties.lastPlayedDate as AnyKeyPath, { RevenantLibraryValue($0.lastPlayedDate) }),
            (\LibraryAlbumSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
        ]
    }
}

extension Artist: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Artist) -> RevenantLibraryValue)] {
        [
            (\LibraryArtistFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryArtistFilter.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Artist) -> RevenantLibraryValue)] {
        [
            (\LibraryArtistSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibraryArtistSortProperties.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }
}

extension Playlist: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Playlist) -> RevenantLibraryValue)] {
        [
            (\LibraryPlaylistFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryPlaylistFilter.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Playlist) -> RevenantLibraryValue)] {
        [
            (\LibraryPlaylistSortProperties.lastPlayedDate as AnyKeyPath, { RevenantLibraryValue($0.lastPlayedDate) }),
            (\LibraryPlaylistSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibraryPlaylistSortProperties.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }
}

extension MusicVideo: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (MusicVideo) -> RevenantLibraryValue)] {
        [
            (\LibraryMusicVideoFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryMusicVideoFilter.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibraryMusicVideoFilter.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibraryMusicVideoFilter.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (MusicVideo) -> RevenantLibraryValue)] {
        [
            (\LibraryMusicVideoSortProperties.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibraryMusicVideoSortProperties.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibraryMusicVideoSortProperties.duration as AnyKeyPath, { RevenantLibraryValue($0.duration) }),
            (\LibraryMusicVideoSortProperties.lastPlayedDate as AnyKeyPath, { RevenantLibraryValue($0.lastPlayedDate) }),
            (\LibraryMusicVideoSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibraryMusicVideoSortProperties.playCount as AnyKeyPath, { RevenantLibraryValue($0.playCount) }),
            (\LibraryMusicVideoSortProperties.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
            (\LibraryMusicVideoSortProperties.trackNumber as AnyKeyPath, { RevenantLibraryValue($0.trackNumber) }),
        ]
    }
}

extension Genre: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Genre) -> RevenantLibraryValue)] {
        [
            (\LibraryGenreFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryGenreFilter.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Genre) -> RevenantLibraryValue)] {
        [
            (\LibraryGenreSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibraryGenreSortProperties.name as AnyKeyPath, { RevenantLibraryValue($0.name) }),
        ]
    }
}

extension Track: RevenantLibraryItem {

    static var filterValues: [(AnyKeyPath, (Track) -> RevenantLibraryValue)] {
        [
            (\LibraryTrackFilter.id as AnyKeyPath, { .string($0.id.rawValue) }),
            (\LibraryTrackFilter.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibraryTrackFilter.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibraryTrackFilter.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
        ]
    }

    static var sortValues: [(AnyKeyPath, (Track) -> RevenantLibraryValue)] {
        [
            (\LibraryTrackSortProperties.albumTitle as AnyKeyPath, { RevenantLibraryValue($0.albumTitle) }),
            (\LibraryTrackSortProperties.artistName as AnyKeyPath, { RevenantLibraryValue($0.artistName) }),
            (\LibraryTrackSortProperties.duration as AnyKeyPath, { RevenantLibraryValue($0.duration) }),
            (\LibraryTrackSortProperties.lastPlayedDate as AnyKeyPath, { RevenantLibraryValue($0.lastPlayedDate) }),
            (\LibraryTrackSortProperties.libraryAddedDate as AnyKeyPath, { RevenantLibraryValue($0.libraryAddedDate) }),
            (\LibraryTrackSortProperties.playCount as AnyKeyPath, { RevenantLibraryValue($0.playCount) }),
            (\LibraryTrackSortProperties.title as AnyKeyPath, { RevenantLibraryValue($0.title) }),
        ]
    }
}

extension Song {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension Album {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension Artist {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension Playlist {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension MusicVideo {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension Genre {
    var isDownloaded: Bool { resource.library.downloaded }
}

extension Track {
    var isDownloaded: Bool {
        switch self {
        case .song(let song): return song.isDownloaded
        case .musicVideo(let video): return video.isDownloaded
        }
    }
}
