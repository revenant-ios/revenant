import Foundation

enum RevenantMusicTransport {

    static let host = "https://api.music.apple.com"

    static func storefront() throws -> String {
        guard let country = (NSLocale.current as NSLocale).object(forKey: NSLocale.Key.countryCode) as? String,
              !country.isEmpty else {
            throw MusicTokenRequestError.unknown
        }
        return country.lowercased()
    }

    static func url(path: String, query: [URLQueryItem]) throws -> URL {
        guard var components = URLComponents(string: host + path) else {
            throw NSError(domain: NSURLErrorDomain, code: NSURLErrorBadURL)
        }
        if !query.isEmpty {
            components.queryItems = (components.queryItems ?? []) + query
        }
        guard let url = components.url else {
            throw NSError(domain: NSURLErrorDomain, code: NSURLErrorBadURL)
        }
        return url
    }

    static func catalogPath(_ resource: String, storefront: String) -> String {
        "/v1/catalog/\(storefront)/\(resource)"
    }

    static func authorized(_ request: URLRequest) async throws -> URLRequest {
        let token = try await MusicDataRequest.tokenProvider.developerToken(options: [])
        var authorized = request
        authorized.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        authorized.setValue("application/json", forHTTPHeaderField: "Accept")
        return authorized
    }

    static func load(_ request: URLRequest) async throws -> MusicDataResponse {
        let (data, response) = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>) in
            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let http = response as? HTTPURLResponse, let data else {
                    continuation.resume(throwing: NSError(domain: NSURLErrorDomain, code: NSURLErrorBadServerResponse))
                    return
                }
                continuation.resume(returning: (data, http))
            }.resume()
        }
        return MusicDataResponse(data: data, urlResponse: response)
    }

    static func send(_ request: URLRequest) async throws -> MusicDataResponse {
        let response = try await load(try await authorized(request))
        let status = response.urlResponse.statusCode
        guard (200..<300).contains(status) else {
            throw MusicDataRequest.Error(response: response)
        }
        return response
    }

    static func fetch(path: String, query: [URLQueryItem] = []) async throws -> Data {
        try await send(URLRequest(url: try url(path: path, query: query))).data
    }
}
