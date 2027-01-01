import Foundation

public struct Transaction: Equatable, Hashable, Sendable, CustomDebugStringConvertible {
    public struct Reason: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let purchase = Reason(rawValue: "PURCHASE")
        public static let renewal = Reason(rawValue: "RENEWAL")
    }

    public struct OwnershipType: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let purchased = OwnershipType(rawValue: "PURCHASED")
        public static let familyShared = OwnershipType(rawValue: "FAMILY_SHARED")

        public var localizedDescription: String {
            switch rawValue {
            case OwnershipType.purchased.rawValue: return "Purchased"
            case OwnershipType.familyShared.rawValue: return "Family shared"
            default: return rawValue
            }
        }
    }

    public struct RevocationReason: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let developerIssue = RevocationReason(rawValue: 1)
        public static let other = RevocationReason(rawValue: 0)

        public var localizedDescription: String {
            switch rawValue {
            case RevocationReason.developerIssue.rawValue: return "Developer issue"
            case RevocationReason.other.rawValue: return "Other"
            default: return String(rawValue)
            }
        }
    }

    public struct OfferType: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let introductory = OfferType(rawValue: 1)
        public static let promotional = OfferType(rawValue: 2)
        public static let code = OfferType(rawValue: 3)
        public static var winBack: OfferType {
            OfferType(rawValue: 4)
        }

        public var localizedDescription: String {
            switch rawValue {
            case OfferType.introductory.rawValue: return "Introductory offer"
            case OfferType.promotional.rawValue: return "Promotional offer"
            case OfferType.code.rawValue: return "Offer code"
            case OfferType.winBack.rawValue: return "Win-back offer"
            default: return String(rawValue)
            }
        }
    }

    public struct Transactions: AsyncSequence, Sendable {
        public typealias Element = VerificationResult<Transaction>

        public struct AsyncIterator: AsyncIteratorProtocol {
            private var base: AsyncStream<VerificationResult<Transaction>>.AsyncIterator

            fileprivate init(base: AsyncStream<VerificationResult<Transaction>>.AsyncIterator) {
                self.base = base
            }

            public mutating func next() async -> VerificationResult<Transaction>? {
                await base.next()
            }
        }

        private let source: @Sendable () -> AsyncStream<VerificationResult<Transaction>>

        fileprivate init(_ source: @escaping @Sendable () -> AsyncStream<VerificationResult<Transaction>>) {
            self.source = source
        }

        public func makeAsyncIterator() -> AsyncIterator {
            AsyncIterator(base: source().makeAsyncIterator())
        }
    }

    public let productID: String
    public let purchaseDate: Date
    public let originalPurchaseDate: Date
    public let purchasedQuantity: Int
    public let appBundleID: String
    public let appAccountToken: UUID?
    internal let key: String

    public var reason: Reason {
        .purchase
    }

    public var ownershipType: OwnershipType {
        .purchased
    }

    public var isUpgraded: Bool {
        false
    }

    public var expirationDate: Date? {
        nil
    }

    public var subscriptionGroupID: String? {
        nil
    }

    public var offerType: OfferType? {
        nil
    }

    public var offerID: String? {
        nil
    }

    public var offerPaymentModeStringRepresentation: String? {
        nil
    }

    public var offerPeriodStringRepresentation: String? {
        nil
    }

    public static func == (lhs: Transaction, rhs: Transaction) -> Bool {
        lhs.key == rhs.key && lhs.productID == rhs.productID && lhs.purchaseDate == rhs.purchaseDate
            && lhs.originalPurchaseDate == rhs.originalPurchaseDate && lhs.purchasedQuantity == rhs.purchasedQuantity
            && lhs.appBundleID == rhs.appBundleID && lhs.appAccountToken == rhs.appAccountToken
    }

    public var debugDescription: String {
        "Transaction(productID: \(productID), purchaseDate: \(purchaseDate), purchasedQuantity: \(purchasedQuantity))"
    }

    init(_ transaction: SKPaymentTransaction, key: String) {
        self.key = key
        productID = transaction.payment.productIdentifier
        purchaseDate = transaction.transactionDate ?? Date()
        let original = transaction.value(forKey: "originalTransaction") as? SKPaymentTransaction
        originalPurchaseDate = original?.transactionDate ?? transaction.transactionDate ?? Date()
        purchasedQuantity = transaction.payment.quantity
        appBundleID = Bundle.main.bundleIdentifier ?? ""
        appAccountToken = transaction.payment.applicationUsername.flatMap { UUID(uuidString: $0) }
    }

    static func unverified(_ transaction: Transaction) -> VerificationResult<Transaction> {
        .unverified(transaction, .invalidSignature)
    }

    static func finite(_ values: [VerificationResult<Transaction>]) -> AsyncStream<VerificationResult<Transaction>> {
        AsyncStream { continuation in
            for value in values {
                continuation.yield(value)
            }
            continuation.finish()
        }
    }

    public func finish() async {
        RevenantPaymentQueue.shared.finish(key)
    }

    public static var all: Transactions {
        Transactions {
            finite(RevenantPaymentQueue.shared.holdings().map(unverified))
        }
    }

    public static var unfinished: Transactions {
        Transactions {
            finite(RevenantPaymentQueue.shared.holdings().map(unverified))
        }
    }

    public static var updates: Transactions {
        Transactions {
            RevenantPaymentQueue.shared.updates()
        }
    }

    public static func all(for productID: String) -> Transactions {
        Transactions {
            finite(RevenantPaymentQueue.shared.holdings().filter { $0.productID == productID }.map(unverified))
        }
    }

    public static func latest(for productID: String) async -> VerificationResult<Transaction>? {
        RevenantPaymentQueue.shared.holdings()
            .filter { $0.productID == productID }
            .max { $0.purchaseDate < $1.purchaseDate }
            .map(unverified)
    }
}
