import Foundation
import MediaPlayer

protocol RevenantMediaItem: RevenantLibraryItem {
    static func libraryItems() -> [Self]
    static func sections() -> [(title: String, range: NSRange)]
}

enum RevenantMedia {

    static func hex(_ value: Any?) -> String {
        guard let number = value as? NSNumber else { return "" }
        return String(UInt64(truncating: number), radix: 16)
    }

    static func text(_ item: MPMediaEntity, _ property: String) -> String? {
        item.value(forProperty: property) as? String
    }

    static func number(_ item: MPMediaEntity, _ property: String) -> Int? {
        (item.value(forProperty: property) as? NSNumber)?.intValue
    }

    static func date(_ item: MPMediaEntity, _ property: String) -> Date? {
        item.value(forProperty: property) as? Date
    }

    static func isoDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        return formatter.string(from: date)
    }

    static func songAttributes(_ item: MPMediaItem) -> SongAttributes {
        var attributes = SongAttributes()
        attributes.name = text(item, MPMediaItemPropertyTitle)
        attributes.albumName = text(item, MPMediaItemPropertyAlbumTitle)
        attributes.artistName = text(item, MPMediaItemPropertyArtist)
        attributes.composerName = text(item, MPMediaItemPropertyComposer)
        attributes.discNumber = number(item, MPMediaItemPropertyDiscNumber)
        attributes.durationInMillis = (item.value(forProperty: MPMediaItemPropertyPlaybackDuration) as? NSNumber).map { Int($0.doubleValue * 1000) }
        attributes.genreNames = text(item, MPMediaItemPropertyGenre).map { [$0] }
        attributes.releaseDate = isoDate(date(item, MPMediaItemPropertyReleaseDate))
        return attributes
    }

    static func library(_ item: MPMediaEntity) -> RevenantLibraryFields {
        RevenantLibraryFields(libraryAddedDate: nil,
                              lastPlayedDate: date(item, MPMediaItemPropertyLastPlayedDate),
                              playCount: number(item, MPMediaItemPropertyPlayCount),
                              downloaded: (item as? MPMediaItem).map { downloaded($0) } ?? true)
    }

    static func isVideo(_ item: MPMediaItem) -> Bool {
        let type = (item.value(forProperty: MPMediaItemPropertyMediaType) as? NSNumber)?.uintValue ?? 0
        return type & (MPMediaType.movie.rawValue | MPMediaType.musicVideo.rawValue | MPMediaType.tvShow.rawValue | MPMediaType.videoPodcast.rawValue) != 0
    }

    static func downloaded(_ item: MPMediaItem) -> Bool {
        (item.value(forProperty: MPMediaItemPropertyIsCloudItem) as? NSNumber)?.boolValue != true
    }

    static func items(_ query: MPMediaQuery) -> [MPMediaItem] {
        query.items ?? []
    }

    static func collections(_ query: MPMediaQuery) -> [MPMediaItemCollection] {
        query.collections ?? []
    }

    static func groups(_ query: MPMediaQuery, itemBased: Bool) -> [(title: String, range: NSRange)] {
        let sections = itemBased ? query.itemSections : query.collectionSections
        return (sections ?? []).map { (title: $0.title, range: $0.range) }
    }
}

extension Song: RevenantMediaItem {

    static func libraryItems() -> [Song] {
        RevenantMedia.items(MPMediaQuery.songs()).map { item in
            Song(resource: RevenantResource(id: MusicItemID("i.\(RevenantMedia.hex(item.value(forProperty: MPMediaItemPropertyPersistentID)))"),
                                            attributes: RevenantMedia.songAttributes(item),
                                            library: RevenantMedia.library(item)))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        RevenantMedia.groups(MPMediaQuery.songs(), itemBased: true)
    }
}

extension MusicVideo: RevenantMediaItem {

    static func libraryItems() -> [MusicVideo] {
        RevenantMedia.items(MPMediaQuery()).filter { RevenantMedia.isVideo($0) }.map { item in
            var attributes = MusicVideoAttributes()
            attributes.name = RevenantMedia.text(item, MPMediaItemPropertyTitle)
            attributes.artistName = RevenantMedia.text(item, MPMediaItemPropertyArtist)
            attributes.albumName = RevenantMedia.text(item, MPMediaItemPropertyAlbumTitle)
            attributes.durationInMillis = (item.value(forProperty: MPMediaItemPropertyPlaybackDuration) as? NSNumber).map { Int($0.doubleValue * 1000) }
            attributes.genreNames = RevenantMedia.text(item, MPMediaItemPropertyGenre).map { [$0] }
            return MusicVideo(resource: RevenantResource(id: MusicItemID("i.\(RevenantMedia.hex(item.value(forProperty: MPMediaItemPropertyPersistentID)))"),
                                                         attributes: attributes, library: RevenantMedia.library(item)))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        []
    }
}

extension Album: RevenantMediaItem {

    static func libraryItems() -> [Album] {
        RevenantMedia.collections(MPMediaQuery.albums()).compactMap { collection in
            guard let item = collection.representativeItem else { return nil }
            var attributes = AlbumAttributes()
            attributes.name = RevenantMedia.text(item, MPMediaItemPropertyAlbumTitle)
            attributes.artistName = RevenantMedia.text(item, MPMediaItemPropertyArtist)
            attributes.genreNames = RevenantMedia.text(item, MPMediaItemPropertyGenre).map { [$0] }
            attributes.trackCount = collection.count
            attributes.releaseDate = RevenantMedia.isoDate(RevenantMedia.date(item, MPMediaItemPropertyReleaseDate))
            return Album(resource: RevenantResource(id: MusicItemID("l.\(RevenantMedia.hex(item.value(forProperty: MPMediaItemPropertyAlbumPersistentID)))"),
                                                    attributes: attributes, library: RevenantMedia.library(item)))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        RevenantMedia.groups(MPMediaQuery.albums(), itemBased: false)
    }
}

extension Artist: RevenantMediaItem {

    static func libraryItems() -> [Artist] {
        RevenantMedia.collections(MPMediaQuery.artists()).compactMap { collection in
            guard let item = collection.representativeItem else { return nil }
            var attributes = ArtistAttributes()
            attributes.name = RevenantMedia.text(item, MPMediaItemPropertyArtist)
            return Artist(resource: RevenantResource(id: MusicItemID("r.\(RevenantMedia.hex(item.value(forProperty: MPMediaItemPropertyArtistPersistentID)))"),
                                                     attributes: attributes))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        RevenantMedia.groups(MPMediaQuery.artists(), itemBased: false)
    }
}

extension Genre: RevenantMediaItem {

    static func libraryItems() -> [Genre] {
        RevenantMedia.collections(MPMediaQuery.genres()).compactMap { collection in
            guard let item = collection.representativeItem else { return nil }
            var attributes = GenreAttributes()
            attributes.name = RevenantMedia.text(item, MPMediaItemPropertyGenre)
            return Genre(resource: RevenantResource(id: MusicItemID("g.\(RevenantMedia.hex(item.value(forProperty: MPMediaItemPropertyGenrePersistentID)))"),
                                                    attributes: attributes))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        RevenantMedia.groups(MPMediaQuery.genres(), itemBased: false)
    }
}

extension Playlist: RevenantMediaItem {

    static func libraryItems() -> [Playlist] {
        RevenantMedia.collections(MPMediaQuery.playlists()).compactMap { collection in
            guard let playlist = collection as? MPMediaPlaylist else { return nil }
            var attributes = PlaylistAttributes()
            attributes.name = playlist.name
            return Playlist(resource: RevenantResource(id: MusicItemID("p.\(RevenantMedia.hex(playlist.persistentID))"), attributes: attributes))
        }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        RevenantMedia.groups(MPMediaQuery.playlists(), itemBased: false)
    }
}

extension Track: RevenantMediaItem {

    static func libraryItems() -> [Track] {
        Song.libraryItems().map { Track.song($0) } + MusicVideo.libraryItems().map { Track.musicVideo($0) }
    }

    static func sections() -> [(title: String, range: NSRange)] {
        Song.sections()
    }
}

enum RevenantLibraryDispatch {

    static func same<T>(_ type: Any.Type, _ other: T.Type) -> Bool {
        ObjectIdentifier(type) == ObjectIdentifier(other)
    }

    static func page(_ type: Any.Type, predicates: [RevenantLibraryPredicate], orderings: [RevenantLibraryOrdering],
                     downloadedOnly: Bool, offset: Int, limit: Int) throws -> [Any] {
        if same(type, Song.self) { return try pageOf(Song.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, Album.self) { return try pageOf(Album.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, Artist.self) { return try pageOf(Artist.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, Playlist.self) { return try pageOf(Playlist.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, MusicVideo.self) { return try pageOf(MusicVideo.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, Genre.self) { return try pageOf(Genre.self, predicates, orderings, downloadedOnly, offset, limit) }
        if same(type, Track.self) { return try pageOf(Track.self, predicates, orderings, downloadedOnly, offset, limit) }
        throw RevenantMusicError.unsupportedRequest
    }

    static func sections(_ type: Any.Type, downloadedOnly: Bool, predicates: [RevenantLibraryPredicate], orderings: [RevenantLibraryOrdering]) throws -> [(title: String, items: [Any])] {
        if same(type, Song.self) { return try titledSections(Song.self, downloadedOnly, predicates, orderings) }
        if same(type, Album.self) { return try titledSections(Album.self, downloadedOnly, predicates, orderings) }
        if same(type, Artist.self) { return try titledSections(Artist.self, downloadedOnly, predicates, orderings) }
        if same(type, Playlist.self) { return try titledSections(Playlist.self, downloadedOnly, predicates, orderings) }
        if same(type, MusicVideo.self) { return try titledSections(MusicVideo.self, downloadedOnly, predicates, orderings) }
        if same(type, Genre.self) { return try titledSections(Genre.self, downloadedOnly, predicates, orderings) }
        if same(type, Track.self) { return try titledSections(Track.self, downloadedOnly, predicates, orderings) }
        throw RevenantMusicError.unsupportedRequest
    }

    private static func pageOf<Item: RevenantMediaItem>(_ type: Item.Type, _ predicates: [RevenantLibraryPredicate], _ orderings: [RevenantLibraryOrdering],
                                                       _ downloadedOnly: Bool, _ offset: Int, _ limit: Int) throws -> [Any] {
        try RevenantLibraryPage.apply(type.libraryItems(), predicates: predicates, orderings: orderings,
                                      downloadedOnly: downloadedOnly, offset: offset, limit: limit).map { $0 as Any }
    }

    private static func titledSections<Item: RevenantMediaItem>(_ type: Item.Type, _ downloadedOnly: Bool, _ predicates: [RevenantLibraryPredicate],
                                                               _ orderings: [RevenantLibraryOrdering]) throws -> [(title: String, items: [Any])] {
        let all = type.libraryItems()
        return try type.sections().map { section in
            let range = section.range.location ..< min(section.range.location + section.range.length, all.count)
            let items = try RevenantLibraryPage.apply(Array(all[range]), predicates: predicates, orderings: orderings,
                                                      downloadedOnly: downloadedOnly, offset: 0, limit: Int.max)
            return (title: section.title, items: items.map { $0 as Any })
        }
    }
}

extension MusicLibraryRequest {

    public func response() async throws -> MusicLibraryResponse<MusicItemType> {
        let found = try RevenantLibraryDispatch.page(MusicItemType.self, predicates: predicates, orderings: orderings,
                                                     downloadedOnly: includeOnlyDownloadedContent, offset: offset, limit: limit)
        guard let typed = found as? [MusicItemType] else { throw RevenantMusicError.unsupportedRequest }
        return MusicLibraryResponse(items: MusicItemCollection(typed))
    }
}

extension MusicLibrarySectionedRequest where SectionType: MusicLibrarySectionRequestable {

    public func response() async throws -> MusicLibrarySectionedResponse<SectionType, MusicItemType> {
        guard SectionType.self == TitledSection.self else { throw RevenantMusicError.unsupportedRequest }
        let sections = try RevenantLibraryDispatch.sections(MusicItemType.self, downloadedOnly: includeOnlyDownloadedContent,
                                                            predicates: predicates, orderings: orderings)
        var result: [MusicLibrarySection<SectionType, MusicItemType>] = []
        for section in sections {
            guard let items = section.items as? [MusicItemType], let titled = TitledSection(title: section.title) as? SectionType else {
                throw RevenantMusicError.unsupportedRequest
            }
            result.append(MusicLibrarySection(section: titled, items: MusicItemCollection(items)))
        }
        return MusicLibrarySectionedResponse(sections: result)
    }
}

extension MusicLibrarySearchRequest {

    public func response() async throws -> MusicLibrarySearchResponse {
        var albums = MusicItemCollection<Album>()
        var artists = MusicItemCollection<Artist>()
        var musicVideos = MusicItemCollection<MusicVideo>()
        var playlists = MusicItemCollection<Playlist>()
        var songs = MusicItemCollection<Song>()
        var top: [MusicLibrarySearchResponse.TopResult] = []
        for type in types {
            if type == Album.self {
                albums = try await searchItems(Album.self, term: term, limit: limit)
                if includeTopResults { top += albums.map { .album($0) } }
            } else if type == Artist.self {
                artists = try await searchItems(Artist.self, term: term, limit: limit)
                if includeTopResults { top += artists.map { .artist($0) } }
            } else if type == MusicVideo.self {
                musicVideos = try await searchItems(MusicVideo.self, term: term, limit: limit)
                if includeTopResults { top += musicVideos.map { .musicVideo($0) } }
            } else if type == Playlist.self {
                playlists = try await searchItems(Playlist.self, term: term, limit: limit)
                if includeTopResults { top += playlists.map { .playlist($0) } }
            } else if type == Song.self {
                songs = try await searchItems(Song.self, term: term, limit: limit)
                if includeTopResults { top += songs.map { .song($0) } }
            } else {
                throw RevenantMusicError.unsupportedRequest
            }
        }
        return MusicLibrarySearchResponse(albums: albums, artists: artists, musicVideos: musicVideos, playlists: playlists,
                                          songs: songs, topResults: MusicItemCollection(top))
    }

    private func searchItems<T: MusicLibraryRequestable>(_ type: T.Type, term: String, limit: Int) async throws -> MusicItemCollection<T> {
        var request = MusicLibraryRequest<T>()
        request.filter(text: term)
        request.limit = limit
        return try await request.response().items
    }
}
