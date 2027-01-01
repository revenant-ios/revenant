import Foundation

public enum StoreKitError: Error {
    case unknown
    case userCancelled
    case networkError(URLError)
    case systemError(any Error)
    case notAvailableInStorefront
    case notEntitled
    case unsupported
}

extension StoreKitError: Sendable {}

extension StoreKitError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unknown: return "Unable to Complete Request"
        case .userCancelled: return "Request Canceled"
        case .networkError(let error): return error.localizedDescription
        case .systemError(let error): return error.localizedDescription
        case .notAvailableInStorefront: return "Item Unavailable"
        case .notEntitled: return "Unable to Complete Request"
        case .unsupported: return "Unable to Complete Request"
        }
    }

    public var failureReason: String? {
        switch self {
        case .unknown: return "Something went wrong."
        case .userCancelled: return "This request was canceled."
        case .networkError: return nil
        case .systemError(let error): return error.localizedDescription
        case .notAvailableInStorefront: return "This item is unavailable in your country or region."
        case .notEntitled: return "The app is not entitled to complete this request."
        case .unsupported: return "Something went wrong."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .unknown, .userCancelled: return "Try again."
        default: return nil
        }
    }
}
