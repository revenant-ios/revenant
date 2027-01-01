import Foundation
import UIKit

extension AppStore {
    @MainActor
    public static func showManageSubscriptions(in scene: UIWindowScene) async throws {
        guard UIApplication.shared.openURL(AppStoreSubscriptions.url) else {
            throw URLError(.unsupportedURL)
        }
    }

    @MainActor
    public static func showManageSubscriptions(in scene: UIWindowScene, subscriptionGroupID: String) async throws {
        throw StoreKitError.unsupported
    }

    @MainActor
    public static func presentOfferCodeRedeemSheet(in scene: UIWindowScene) async throws {
        throw StoreKitError.unsupported
    }

    @MainActor
    public static func requestReview(in scene: UIWindowScene) {
    }
}

extension Product {
    @MainActor
    public func purchase(confirmIn scene: some UIScene, options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        try await purchase(options: options)
    }

    @MainActor
    public func purchase(confirmIn viewController: UIViewController, options: Set<PurchaseOption> = []) async throws -> PurchaseResult {
        try await purchase(options: options)
    }
}
