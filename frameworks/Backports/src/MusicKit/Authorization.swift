import Foundation

public struct MusicAuthorization {

    public static var currentStatus: MusicAuthorization.Status {
        .restricted
    }

    public static func request() async -> MusicAuthorization.Status {
        .restricted
    }
}

extension MusicAuthorization {

    public enum Status: String, Sendable {
        case notDetermined
        case denied
        case restricted
        case authorized
    }
}

extension MusicAuthorization.Status: CustomStringConvertible {

    public var description: String { rawValue }
}

public struct MusicSubscription: Equatable, Hashable, Sendable, CustomStringConvertible {

    public let canPlayCatalogContent: Bool
    public let canBecomeSubscriber: Bool
    public let hasCloudLibraryEnabled: Bool

    init(canPlayCatalogContent: Bool, canBecomeSubscriber: Bool, hasCloudLibraryEnabled: Bool) {
        self.canPlayCatalogContent = canPlayCatalogContent
        self.canBecomeSubscriber = canBecomeSubscriber
        self.hasCloudLibraryEnabled = hasCloudLibraryEnabled
    }

    public static var current: MusicSubscription {
        get async throws {
            MusicSubscription(canPlayCatalogContent: false, canBecomeSubscriber: false, hasCloudLibraryEnabled: false)
        }
    }

    public var description: String {
        "MusicSubscription(canPlayCatalogContent: \(canPlayCatalogContent), canBecomeSubscriber: \(canBecomeSubscriber), hasCloudLibraryEnabled: \(hasCloudLibraryEnabled))"
    }

    public enum Error: String, LocalizedError, Sendable {
        case unknown
        case permissionDenied
        case privacyAcknowledgementRequired

        public var errorDescription: String? {
            switch self {
            case .unknown: return "The Apple Music subscription could not be read."
            case .permissionDenied: return "The application is not allowed to read the Apple Music subscription."
            case .privacyAcknowledgementRequired: return "The user must acknowledge the privacy policy before the subscription is read."
            }
        }

        public var failureReason: String? { nil }
        public var recoverySuggestion: String? { nil }
        public var helpAnchor: String? { nil }
    }

    public static var subscriptionUpdates: MusicSubscription.Updates {
        MusicSubscription.Updates()
    }

    public struct Updates: AsyncSequence, Sendable {

        public typealias Element = MusicSubscription

        public struct Iterator: AsyncIteratorProtocol {

            public mutating func next() async -> MusicSubscription? {
                nil
            }
        }

        public func makeAsyncIterator() -> MusicSubscription.Updates.Iterator {
            Iterator()
        }

        init() {}
    }
}

public struct MusicTokenRequestOptions: OptionSet, Sendable {

    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let ignoreCache = MusicTokenRequestOptions(rawValue: 1 << 0)
}

public enum MusicTokenRequestError: String, LocalizedError, Sendable, CustomStringConvertible {
    case unknown
    case permissionDenied
    case userTokenRevoked
    case userNotSignedIn
    case privacyAcknowledgementRequired
    case developerTokenRequestFailed
    case userTokenRequestFailed

    public var failureReason: String? { nil }
    public var recoverySuggestion: String? { nil }
    public var helpAnchor: String? { nil }

    public var errorDescription: String? {
        switch self {
        case .unknown: return "The token could not be requested."
        case .permissionDenied: return "The use of Apple Music is not permitted."
        case .userTokenRevoked: return "The user token has been revoked."
        case .userNotSignedIn: return "No Apple Music account is signed in on this device."
        case .privacyAcknowledgementRequired: return "The user must acknowledge the privacy policy."
        case .developerTokenRequestFailed: return "The developer token is not available to this application."
        case .userTokenRequestFailed: return "The user token could not be requested."
        }
    }

    public var description: String { rawValue }
}

open class MusicUserTokenProvider {

    public init() {}

    public func userToken(for developerToken: String, options: MusicTokenRequestOptions) async throws -> String {
        throw MusicTokenRequestError.userNotSignedIn
    }
}

public protocol MusicDeveloperTokenProvider: Sendable {
    func developerToken(options: MusicTokenRequestOptions) async throws -> String
}

public typealias MusicTokenProvider = MusicUserTokenProvider & MusicDeveloperTokenProvider

public class DefaultMusicTokenProvider: MusicUserTokenProvider, MusicDeveloperTokenProvider, @unchecked Sendable {

    public override init() {
        super.init()
    }

    public func developerToken(options: MusicTokenRequestOptions) async throws -> String {
        throw MusicTokenRequestError.developerTokenRequestFailed
    }
}

extension MusicSubscription.Updates.Iterator: Sendable {}
