import Foundation

public struct MusicDataRequest: Equatable, Hashable, Sendable, CustomStringConvertible {

    public let urlRequest: URLRequest

    public init(urlRequest: URLRequest) {
        self.urlRequest = urlRequest
    }

    public func response() async throws -> MusicDataResponse {
        try await RevenantMusicTransport.send(urlRequest, account: urlRequest.url?.path.hasPrefix("/v1/me/") ?? false)
    }

    public static var currentCountryCode: String {
        get async throws {
            try RevenantMusicTransport.storefront()
        }
    }

    public static func == (a: MusicDataRequest, b: MusicDataRequest) -> Bool {
        a.urlRequest.url == b.urlRequest.url
            && a.urlRequest.httpMethod == b.urlRequest.httpMethod
            && (a.urlRequest.allHTTPHeaderFields ?? [:]) == (b.urlRequest.allHTTPHeaderFields ?? [:])
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(urlRequest.url)
        hasher.combine(urlRequest.httpMethod)
    }

    public var description: String {
        "MusicDataRequest(\(urlRequest.url?.absoluteString ?? ""))"
    }
}

extension MusicDataRequest {

    public static var tokenProvider: any MusicUserTokenProvider & MusicDeveloperTokenProvider = DefaultMusicTokenProvider()

    public struct Error: Swift.Error, Sendable, CustomStringConvertible {

        public let status: Int
        public let code: Int
        public let title: String
        public let detailText: String
        public let id: String
        public let source: Source?
        public let originalResponse: MusicDataResponse

        public enum Source: Equatable, Sendable, CustomStringConvertible {
            case parameter(String)

            public static func == (a: Source, b: Source) -> Bool {
                switch (a, b) {
                case let (.parameter(x), .parameter(y)): return x == y
                }
            }

            public var description: String {
                switch self {
                case .parameter(let name): return "parameter \(name)"
                }
            }
        }

        init(response: MusicDataResponse) {
            let document = try? JSONDecoder().decode(ErrorDocument.self, from: response.data)
            let first = document?.errors.first
            let status = response.urlResponse.statusCode
            self.status = status
            self.code = status
            self.title = first?.title ?? HTTPURLResponse.localizedString(forStatusCode: status)
            self.detailText = first?.detail ?? ""
            self.id = first?.id ?? ""
            self.source = first?.source?.parameter.map { Source.parameter($0) }
            self.originalResponse = response
        }

        public var description: String {
            "MusicDataRequest.Error(status: \(status), title: \(title), detail: \(detailText))"
        }
    }
}

private struct ErrorDocument: Decodable {
    let errors: [ErrorItem]
}

private struct ErrorItem: Decodable {
    let id: String?
    let title: String?
    let detail: String?
    let source: ErrorSource?
}

private struct ErrorSource: Decodable {
    let parameter: String?
}

public struct MusicDataResponse: Equatable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {

    public let data: Data
    public let urlResponse: HTTPURLResponse

    init(data: Data, urlResponse: HTTPURLResponse) {
        self.data = data
        self.urlResponse = urlResponse
    }

    public static func == (a: MusicDataResponse, b: MusicDataResponse) -> Bool {
        a.data == b.data && a.urlResponse == b.urlResponse
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(data)
        hasher.combine(urlResponse.url)
    }

    public var description: String {
        "MusicDataResponse(status: \(urlResponse.statusCode), \(data.count) bytes)"
    }

    public var debugDescription: String {
        "MusicDataResponse(url: \(urlResponse.url?.absoluteString ?? ""), status: \(urlResponse.statusCode), \(data.count) bytes)"
    }
}
