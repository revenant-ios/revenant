import Foundation
@testable import MusicKit

func song(_ id: String, _ title: String, album: String?, artist: String, duration: Int?, plays: Int?, played: Date?) -> Song {
    var attributes = SongAttributes()
    attributes.name = title
    attributes.albumName = album
    attributes.artistName = artist
    attributes.durationInMillis = duration
    let library = RevenantLibraryFields(libraryAddedDate: nil, lastPlayedDate: played, playCount: plays, downloaded: true)
    return Song(resource: RevenantResource(id: MusicItemID(id), attributes: attributes, library: library))
}

let songs = [
    song("i.1", "Beta", album: "Gamma", artist: "Zed", duration: 200_000, plays: 3, played: Date(timeIntervalSince1970: 100)),
    song("i.2", "alpha", album: "Delta", artist: "Yan", duration: 100_000, plays: 9, played: nil),
    song("i.3", "Gamma Ray", album: nil, artist: "Xi", duration: 300_000, plays: 1, played: Date(timeIntervalSince1970: 50)),
    song("i.4", "Delta Force", album: "Beta", artist: "Wu", duration: nil, plays: nil, played: nil),
]

func titles(_ items: [Song]) -> String { items.map { $0.title }.joined(separator: " | ") }

func run(_ label: String, _ request: MusicLibraryRequest<Song>) {
    do {
        let result = try RevenantLibraryPage.apply(songs, predicates: request.predicates, orderings: request.orderings,
                                                   downloadedOnly: request.includeOnlyDownloadedContent, offset: request.offset, limit: request.limit)
        print("\(label): \(titles(result))")
    } catch {
        print("\(label): \(error)")
    }
}

var contains = MusicLibraryRequest<Song>()
contains.filter(matching: \LibrarySongFilter.title, contains: "delta")
run("title contains delta", contains)

var equal = MusicLibraryRequest<Song>()
equal.filter(matching: \LibrarySongFilter.artistName, equalTo: "Yan")
run("artist equal Yan", equal)

var member = MusicLibraryRequest<Song>()
member.filter(matching: \LibrarySongFilter.albumTitle, memberOf: ["Gamma", "Beta"])
run("album member of Gamma Beta", member)

var text = MusicLibraryRequest<Song>()
text.filter(text: "gamma")
run("any text gamma", text)

var byTitle = MusicLibraryRequest<Song>()
byTitle.sort(by: \LibrarySongSortProperties.title, ascending: true)
run("sorted by title", byTitle)

var byPlays = MusicLibraryRequest<Song>()
byPlays.sort(by: \LibrarySongSortProperties.playCount, ascending: false)
run("sorted by plays descending", byPlays)

var paged = MusicLibraryRequest<Song>()
paged.sort(by: \LibrarySongSortProperties.duration, ascending: true)
paged.offset = 1
paged.limit = 2
run("sorted by duration, offset 1, limit 2", paged)

var missingKey = MusicLibraryRequest<Song>()
missingKey.filter(matching: \LibrarySongFilter.albums, contains: Album(resource: RevenantResource(id: MusicItemID("a"), attributes: AlbumAttributes())))
run("contains a related item", missingKey)
