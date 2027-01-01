import Foundation

public struct InvalidRequestError: Error {
    public let code: Int64
    public let message: String
}
