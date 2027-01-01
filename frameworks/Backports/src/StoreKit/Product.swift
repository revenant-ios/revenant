import Foundation

public struct Product: Identifiable, Equatable, Hashable, Sendable, CustomDebugStringConvertible {
    public typealias ID = String

    public let id: String
    public let displayName: String
    public let description: String
    public let price: Decimal
    public let displayPrice: String

    public var debugDescription: String {
        "Product(id: \(id), displayName: \(displayName), price: \(price), displayPrice: \(displayPrice))"
    }

    init(_ product: SKProduct) {
        id = product.productIdentifier
        displayName = product.localizedTitle
        description = product.localizedDescription
        price = product.price.decimalValue
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = product.priceLocale
        displayPrice = formatter.string(from: product.price) ?? product.price.stringValue
    }

    public static func == (lhs: Product, rhs: Product) -> Bool {
        lhs.id == rhs.id && lhs.displayName == rhs.displayName && lhs.description == rhs.description
            && lhs.price == rhs.price && lhs.displayPrice == rhs.displayPrice
    }

    public static func products<Identifiers>(for identifiers: Identifiers) async throws -> [Product]
        where Identifiers: Collection, Identifiers.Element == String {
        try await RevenantPaymentQueue.shared.products(for: Set(identifiers)).map(Product.init)
    }

    public var latestTransaction: VerificationResult<Transaction>? {
        get async {
            await Transaction.latest(for: id)
        }
    }

    @MainActor
    public func purchase(options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        var quantity = 1
        var token: UUID?
        for option in options {
            switch option.kind {
            case .quantity(let value):
                quantity = value
            case .appAccountToken(let value):
                token = value
            }
        }
        guard quantity > 0 else {
            throw PurchaseError.invalidQuantity
        }
        guard SKPaymentQueue.canMakePayments() else {
            throw PurchaseError.purchaseNotAllowed
        }
        let payment = SKMutablePayment()
        payment.productIdentifier = id
        payment.quantity = quantity
        if let token {
            payment.applicationUsername = token.uuidString
        }
        let transaction = await RevenantPaymentQueue.shared.purchase(payment)
        switch transaction.transactionState {
        case .purchased:
            return .success(Transaction.unverified(RevenantPaymentQueue.shared.record(transaction)))
        case .failed:
            if (transaction.error as NSError?)?.code == SKError.paymentCancelled.rawValue {
                return .userCancelled
            }
            throw Product.purchaseFailure(transaction.error)
        default:
            return .pending
        }
    }

    private static func purchaseFailure(_ error: Error?) -> Error {
        guard let error = error as NSError? else {
            return StoreKitError.unknown
        }
        switch error.code {
        case SKError.paymentNotAllowed.rawValue:
            return PurchaseError.purchaseNotAllowed
        case SKError.storeProductNotAvailable.rawValue:
            return PurchaseError.productUnavailable
        case SKError.clientInvalid.rawValue:
            return StoreKitError.notEntitled
        case SKError.unknown.rawValue:
            return StoreKitError.unknown
        default:
            return RevenantPaymentQueue.failure(error)
        }
    }

    public struct ProductType: RawRepresentable, Equatable, Hashable, Sendable {
        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let consumable = ProductType(rawValue: "Consumable")
        public static let nonConsumable = ProductType(rawValue: "Non-Consumable")
        public static let nonRenewable = ProductType(rawValue: "Non-Renewing Subscription")
        public static let autoRenewable = ProductType(rawValue: "Auto-Renewable Subscription")

        public var localizedDescription: String {
            switch rawValue {
            case ProductType.consumable.rawValue: return "Consumable product"
            case ProductType.nonConsumable.rawValue: return "Non-consumable product"
            case ProductType.nonRenewable.rawValue: return "Non-renewing subscription"
            case ProductType.autoRenewable.rawValue: return "Auto-renewable subscription"
            default: return rawValue
            }
        }
    }

    public struct PurchaseOption: Equatable, Hashable, Sendable, CustomDebugStringConvertible {
        enum Kind: Sendable {
            case appAccountToken(UUID)
            case quantity(Int)
        }

        let kind: Kind

        public static func appAccountToken(_ token: UUID) -> PurchaseOption {
            PurchaseOption(kind: .appAccountToken(token))
        }

        public static func quantity(_ quantity: Int) -> PurchaseOption {
            PurchaseOption(kind: .quantity(quantity))
        }

        private var key: String {
            switch kind {
            case .appAccountToken: return "appAccountToken"
            case .quantity: return "quantity"
            }
        }

        public static func == (lhs: PurchaseOption, rhs: PurchaseOption) -> Bool {
            lhs.key == rhs.key
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(key)
        }

        public var debugDescription: String {
            switch kind {
            case .appAccountToken(let token):
                return "\"appAccountToken\": \"\(token.uuidString.lowercased())\""
            case .quantity(let quantity):
                return "\"quantity\": \(quantity)"
            }
        }
    }

    public enum PurchaseResult: Sendable {
        case success(VerificationResult<Transaction>)
        case userCancelled
        case pending
    }

    public enum PurchaseError: Error, Equatable, Hashable {
        case invalidQuantity
        case productUnavailable
        case purchaseNotAllowed
        case ineligibleForOffer
        case invalidOfferIdentifier
        case invalidOfferPrice
        case invalidOfferSignature
        case missingOfferParameters

        private var position: Int {
            switch self {
            case .invalidQuantity: return 0
            case .productUnavailable: return 1
            case .purchaseNotAllowed: return 2
            case .ineligibleForOffer: return 3
            case .invalidOfferIdentifier: return 4
            case .invalidOfferPrice: return 5
            case .invalidOfferSignature: return 6
            case .missingOfferParameters: return 7
            }
        }

        public static func == (lhs: PurchaseError, rhs: PurchaseError) -> Bool {
            lhs.position == rhs.position
        }
    }
}

extension Product.PurchaseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .productUnavailable: return "Item Unavailable"
        default: return "Unable to Complete Purchase"
        }
    }

    public var failureReason: String? {
        switch self {
        case .invalidQuantity: return "This quantity is invalid."
        case .productUnavailable: return "This item is currently unavailable."
        case .purchaseNotAllowed: return "Purchases are currently not allowed on this device."
        case .ineligibleForOffer: return "You’re not eligible for this offer."
        case .invalidOfferIdentifier, .invalidOfferPrice: return "This offer is not available."
        case .invalidOfferSignature: return "This offer could not be verified."
        case .missingOfferParameters: return "This offer could not be applied."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .invalidQuantity: return "Select a different quantity and try again."
        case .productUnavailable: return "Contact the developer for more information."
        case .purchaseNotAllowed: return nil
        case .ineligibleForOffer: return "Try again without the offer."
        case .invalidOfferIdentifier, .invalidOfferPrice, .invalidOfferSignature, .missingOfferParameters:
            return "Try again without the offer or contact the developer."
        }
    }
}
