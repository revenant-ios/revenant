import Foundation
import MusicKit

var requestLog: [String] = []

final class StubProtocol: URLProtocol {

    static var directory = ""

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "api.music.apple.com"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let request = self.request
        let url = request.url!
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery ?? ""
        let path = url.path.replacingOccurrences(of: "/v1/catalog/[a-z]{2}/", with: "/v1/catalog/{storefront}/", options: .regularExpression)
        requestLog.append("\(request.httpMethod ?? "-") \(path)\(query.isEmpty ? "" : "?" + query) "
            + "auth=\(request.value(forHTTPHeaderField: "Authorization") ?? "none") "
            + "user=\(request.value(forHTTPHeaderField: "Music-User-Token") ?? "none")")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        var status = 200
        var name = "resource.json"
        if value("ids") == "missing" {
            status = 404
            name = "error_404.json"
        } else if value("offset") == "5" {
            name = "song_page2.json"
        } else if url.path.hasSuffix("/search") {
            name = "search.json"
        } else if url.path.hasSuffix("/charts") {
            name = "charts.json"
        } else if url.path.hasSuffix("/search/suggestions") {
            name = "suggestions.json"
        } else if url.path.hasSuffix("/me/recent/played") {
            name = "recent.json"
        } else if url.path.hasSuffix("/me/recommendations") {
            name = "recommendations.json"
        }
        let body = (try? Data(contentsOf: URL(fileURLWithPath: StubProtocol.directory).appendingPathComponent(name))) ?? Data()
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class StubProvider: MusicUserTokenProvider, MusicDeveloperTokenProvider, @unchecked Sendable {

    let developer: String

    init(developer: String) {
        self.developer = developer
        super.init()
    }

    func developerToken(options: MusicTokenRequestOptions) async throws -> String {
        developer
    }
}

func flush(_ label: String) {
    for line in requestLog { print("  request \(line)") }
    requestLog = []
    print(label)
}

func describe(_ error: Error) -> String {
    if let error = error as? MusicDataRequest.Error {
        return "MusicDataRequest.Error status=\(error.status) code=\(error.code) title=\(error.title) detail=\(error.detailText) id=\(error.id) source=\(error.source.map { "\($0)" } ?? "nil")"
    }
    if let error = error as? MusicTokenRequestError {
        return "MusicTokenRequestError.\(error.rawValue)"
    }
    return "\(error)"
}

let directory = CommandLine.arguments[1]
StubProtocol.directory = directory
URLProtocol.registerClass(StubProtocol.self)
MusicDataRequest.tokenProvider = StubProvider(developer: "dev-token")

do {
    var search = MusicCatalogSearchRequest(term: "rock", types: [Song.self, Album.self])
    search.limit = 5
    search.offset = 2
    search.includeTopResults = true
    let response = try await search.response()
    flush("search: songs=\(response.songs.count) albums=\(response.albums.count) top=\(response.topResults.count)")
}

do {
    let byID = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID("1469"))
    let response = try await byID.response()
    flush("by id: \(response.items.map { $0.title })")
}

do {
    let byISRC = MusicCatalogResourceRequest<Song>(matching: \.isrc, equalTo: "USABC1234567")
    let response = try await byISRC.response()
    flush("by isrc: \(response.items.count)")
}

do {
    let many = MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: [MusicItemID("1"), MusicItemID("2")])
    let response = try await many.response()
    flush("member of: \(response.items.count)")
}

do {
    let missing = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID("missing"))
    _ = try await missing.response()
    flush("missing: returned")
} catch {
    flush("missing: \(describe(error))")
}

do {
    let collection = try JSONDecoder().decode(MusicItemCollection<Song>.self, from: Data(contentsOf: URL(fileURLWithPath: directory).appendingPathComponent("song_collection.json")))
    let next = try await collection.nextBatch(limit: 2)
    flush("next batch: \(next.map { $0.map { $0.title } } ?? [])  hasNextBatch=\(next?.hasNextBatch ?? false)")
}

do {
    MusicDataRequest.tokenProvider = DefaultMusicTokenProvider()
    _ = try await MusicCatalogSearchRequest(term: "rock", types: [Song.self]).response()
    flush("default provider: returned")
} catch {
    flush("default provider: \(describe(error))")
}


do {
    MusicDataRequest.tokenProvider = StubProvider(developer: "dev-token")
    let request = MusicDataRequest(urlRequest: URLRequest(url: URL(string: "https://api.music.apple.com/v1/me/recent/played")!))
    _ = try await request.response()
    flush("no user account: returned")
} catch {
    flush("no user account: \(describe(error))")
}

do {
    MusicDataRequest.tokenProvider = StubProvider(developer: "dev-token")
    var request = MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: MusicItemID("1469"))
    request.properties = [.albums, .artists, .station]
    let response = try await request.response()
    flush("properties: \(response.items.count)")
}

do {
    let song = try JSONDecoder().decode(Song.self, from: Data(#"{"id":"1469","type":"songs","attributes":{"name":"Song One"}}"#.utf8))
    let loaded = try await song.with([.albums, .artists])
    flush("with albums: \(loaded.title)")
    let withSource = try await song.with(.genres, preferredSource: .catalog)
    flush("with genres: \(withSource.title)")
    _ = try await song.with([.albums], preferredSource: .library)
    flush("with library: returned")
} catch {
    flush("with: \(describe(error))")
}

do {
    let artist = try JSONDecoder().decode(Artist.self, from: Data(#"{"id":"r1","type":"artists","attributes":{"name":"Ar"}}"#.utf8))
    let loaded = try await artist.with(.topSongs, .latestRelease, preferredSource: .catalog)
    flush("with views: \(loaded.name)")
    let album = try JSONDecoder().decode(Album.self, from: Data(#"{"id":"a1","type":"albums","attributes":{"name":"Al"}}"#.utf8))
    _ = try await album.with([.audioVariants, .artistURL])
    flush("with extended: \(album.title)")
} catch {
    flush("with views: \(describe(error))")
}

do {
    let genre = try JSONDecoder().decode(Genre.self, from: Data(#"{"id":"34","type":"genres","attributes":{"name":"Rock"}}"#.utf8))
    let request = MusicCatalogChartsRequest(genre: genre, kinds: [.mostPlayed, .cityTop], types: [Song.self, Album.self])
    var charts = request
    charts.limit = 3
    let response = try await charts.response()
    flush("charts: songs=\(response.songCharts.count) albums=\(response.albumCharts.count) kinds=\(response.songCharts.map { "\($0.kind)" })")
}

do {
    var request = MusicCatalogSearchSuggestionsRequest(term: "rock", includingTopResultsOfTypes: [Song.self])
    request.limit = 4
    let response = try await request.response()
    flush("suggestions: \(response.suggestions.map { $0.searchTerm }) top=\(response.topResults.count)")
}

do {
    let request = MusicCatalogSearchSuggestionsRequest(term: "rock")
    let response = try await request.response()
    flush("suggestions without top results: \(response.suggestions.count) top=\(response.topResults.count)")
}

do {
    var request = MusicRecentlyPlayedRequest<RecentlyPlayedMusicItem>()
    request.limit = 2
    _ = try await request.response()
    flush("recent played: returned")
} catch {
    flush("recent played: \(describe(error))")
}

do {
    _ = try await MusicPersonalRecommendationsRequest().response()
    flush("recommendations: returned")
} catch {
    flush("recommendations: \(describe(error))")
}
