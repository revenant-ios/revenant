import Foundation

@frozen
public enum VerificationResult<SignedType> {
    case unverified(SignedType, VerificationError)
    case verified(SignedType)

    public var payloadValue: SignedType {
        get throws {
            switch self {
            case .unverified(_, let error):
                throw error
            case .verified(let value):
                return value
            }
        }
    }

    public var unsafePayloadValue: SignedType {
        switch self {
        case .unverified(let value, _):
            return value
        case .verified(let value):
            return value
        }
    }

    public enum VerificationError: Error, Equatable, Hashable {
        case revokedCertificate
        case invalidCertificateChain
        case invalidDeviceVerification
        case invalidEncoding
        case invalidSignature
        case missingRequiredProperties

        private var position: Int {
            switch self {
            case .revokedCertificate: return 0
            case .invalidCertificateChain: return 1
            case .invalidDeviceVerification: return 2
            case .invalidEncoding: return 3
            case .invalidSignature: return 4
            case .missingRequiredProperties: return 5
            }
        }

        public static func == (lhs: VerificationError, rhs: VerificationError) -> Bool {
            lhs.position == rhs.position
        }
    }
}

extension VerificationResult: Equatable where SignedType: Equatable {
    public static func == (lhs: VerificationResult<SignedType>, rhs: VerificationResult<SignedType>) -> Bool {
        switch (lhs, rhs) {
        case (.unverified(let value, let error), .unverified(let other, let otherError)):
            return value == other && error == otherError
        case (.verified(let value), .verified(let other)):
            return value == other
        default:
            return false
        }
    }
}

extension VerificationResult: Hashable where SignedType: Hashable {
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .unverified(let value, let error):
            hasher.combine(0)
            hasher.combine(value)
            hasher.combine(error)
        case .verified(let value):
            hasher.combine(1)
            hasher.combine(value)
        }
    }
}

extension VerificationResult: Sendable where SignedType: Sendable {}

extension VerificationResult: CustomDebugStringConvertible where SignedType: CustomDebugStringConvertible {
    public var debugDescription: String {
        unsafePayloadValue.debugDescription
    }
}

extension VerificationResult.VerificationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .revokedCertificate: return "Certificate Revoked"
        case .invalidCertificateChain: return "Certificate Chain Invalid"
        case .invalidDeviceVerification: return "Information Invalid for Device"
        case .invalidEncoding: return "Unable to Read Information"
        case .invalidSignature: return "Information Invalid"
        case .missingRequiredProperties: return "Required Properties Missing"
        }
    }

    public var failureReason: String? {
        switch self {
        case .revokedCertificate: return "This information is signed with a revoked certificate."
        case .invalidCertificateChain: return "The certificate used to sign this information is invalid."
        case .invalidDeviceVerification: return "This information can’t be used with this device."
        case .invalidEncoding: return "This information is in an invalid format."
        case .invalidSignature: return "The integrity of the information cannot be verified."
        case .missingRequiredProperties: return "The integrity of the information can’t be verified due to required properties missing."
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .revokedCertificate: return "Try again."
        default: return nil
        }
    }
}
