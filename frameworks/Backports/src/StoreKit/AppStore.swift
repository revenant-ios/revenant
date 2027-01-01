import Foundation

public enum AppStore {
    public static var canMakePayments: Bool {
        SKPaymentQueue.canMakePayments()
    }

    public static var deviceVerificationID: UUID? {
        nil
    }

    public static var ageRatingCode: Int? {
        get async {
            nil
        }
    }

    public static func sync() async throws {
        try await RevenantPaymentQueue.shared.restoreCompletedTransactions()
    }

    public struct Environment: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let production = Environment(rawValue: "Production")
        public static let sandbox = Environment(rawValue: "Sandbox")
        public static let xcode = Environment(rawValue: "Xcode")
    }

    public struct Platform: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let iOS = Platform(rawValue: "iOS")
        public static let macOS = Platform(rawValue: "macOS")
        public static let tvOS = Platform(rawValue: "tvOS")
        public static let visionOS = Platform(rawValue: "visionOS")
    }
}

extension AppStore: Sendable {}
