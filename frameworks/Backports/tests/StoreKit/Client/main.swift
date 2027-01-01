import Foundation
import StoreKit

func line(_ label: String, _ value: Any) {
    print("\(label): \(value)")
}

func text(_ value: String?) -> String {
    value ?? "nil"
}

let referenceDate = Date(timeIntervalSince1970: 1_700_000_000)
let periods: [SubscriptionPeriod] = [
    .weekly, .monthly, .yearly, .everyThreeDays, .everyTwoWeeks, .everyTwoMonths, .everyThreeMonths, .everySixMonths,
]

for period in periods {
    line("period", "\(period) unit=\(period.unit) value=\(period.value)")
    let components = DateComponents(subscriptionPeriod: period)
    line("components", "year=\(text(components.year.map(String.init))) month=\(text(components.month.map(String.init))) "
        + "day=\(text(components.day.map(String.init))) weekOfMonth=\(text(components.weekOfMonth.map(String.init)))")
    let range = period.dateRange(referenceDate: referenceDate)
    line("range", "\(range.lowerBound.timeIntervalSince1970)..<\(range.upperBound.timeIntervalSince1970)")
}

let units: [SubscriptionPeriod.Unit] = [.year, .day, .month, .week]
line("units sorted", units.sorted().map { "\($0)" })
line("unit order", "\(SubscriptionPeriod.Unit.day < .week) \(SubscriptionPeriod.Unit.week < .month) \(SubscriptionPeriod.Unit.month < .year)")
line("unit localized", units.map { $0.localizedDescription })
line("period equal", "\(SubscriptionPeriod.weekly == SubscriptionPeriod.weekly) \(SubscriptionPeriod.weekly == SubscriptionPeriod.monthly)")

let productTypes: [Product.ProductType] = [.consumable, .nonConsumable, .nonRenewable, .autoRenewable]
line("product types", productTypes.map { $0.rawValue })
line("product type text", productTypes.map { $0.localizedDescription })

line("reasons", [Transaction.Reason.purchase, .renewal].map { $0.rawValue })
line("ownership", [Transaction.OwnershipType.purchased, .familyShared].map { "\($0.rawValue) \($0.localizedDescription)" })
line("revocation", [Transaction.RevocationReason.developerIssue, .other].map { "\($0.rawValue) \($0.localizedDescription)" })
line("offer types", [Transaction.OfferType.introductory, .promotional, .code, .winBack].map { "\($0.rawValue) \($0.localizedDescription)" })

line("environments", [AppStore.Environment.production, .sandbox, .xcode].map { $0.rawValue })
line("platforms", [AppStore.Platform.iOS, .macOS, .tvOS, .visionOS].map { $0.rawValue })

let purchaseErrors: [Product.PurchaseError] = [
    .invalidQuantity, .productUnavailable, .purchaseNotAllowed, .ineligibleForOffer,
    .invalidOfferIdentifier, .invalidOfferPrice, .invalidOfferSignature, .missingOfferParameters,
]
for error in purchaseErrors {
    line("purchase error", "\(error) | \(error.localizedDescription) | \(text(error.failureReason)) | \(text(error.recoverySuggestion))")
}
line("purchase error equal", "\(Product.PurchaseError.invalidQuantity == .invalidQuantity) \(Product.PurchaseError.invalidQuantity == .productUnavailable)")

let storeErrors: [StoreKitError] = [
    .unknown, .userCancelled, .networkError(URLError(.notConnectedToInternet)),
    .systemError(CocoaError(.fileNoSuchFile)), .notAvailableInStorefront, .notEntitled, .unsupported,
]
for error in storeErrors {
    line("store error", "\(error.localizedDescription) | \(text(error.failureReason)) | \(text(error.recoverySuggestion))")
}

let verificationErrors: [VerificationResult<String>.VerificationError] = [
    .revokedCertificate, .invalidCertificateChain, .invalidDeviceVerification,
    .invalidEncoding, .invalidSignature, .missingRequiredProperties,
]
for error in verificationErrors {
    line("verification error", "\(error) | \(error.localizedDescription) | \(text(error.failureReason))")
}

let unverified: VerificationResult<String> = .unverified("receipt", .invalidSignature)
let verified: VerificationResult<String> = .verified("receipt")
line("unverified", String(describing: unverified))
line("verified", String(describing: verified))
do {
    _ = try unverified.payloadValue
    line("payload", "returned")
} catch {
    line("payload throws", error)
}
line("payload verified", (try? verified.payloadValue) ?? "nil")
line("unsafe payload", unverified.unsafePayloadValue)
line("results equal", "\(unverified == .unverified("receipt", .invalidSignature)) \(unverified == verified)")

let account = UUID(uuidString: "6B29FC40-CA47-1067-B31D-00DD010662DA")!
line("options", "\(String(describing: Product.PurchaseOption.quantity(3))) \(String(describing: Product.PurchaseOption.appAccountToken(account)))")
line("option equal", "\(Product.PurchaseOption.quantity(2) == .quantity(2)) \(Product.PurchaseOption.quantity(2) == .quantity(3))")
