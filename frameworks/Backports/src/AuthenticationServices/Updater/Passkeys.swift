import Foundation
import CryptoKit
import ObjectiveC

final class RevenantBox: NSObject {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }
}

struct RevenantAssociation {
    fileprivate let pointer: UnsafeRawPointer

    init() {
        pointer = UnsafeRawPointer(UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1))
    }
}

enum RevenantAssociations {
    static let passkeyAssertionOutput = RevenantAssociation()
    static let passkeyRegistrationOutput = RevenantAssociation()
    static let requestExtensionInput = RevenantAssociation()
    static let parametersExtensionInput = RevenantAssociation()
    static let assertionLargeBlob = RevenantAssociation()
    static let assertionPRF = RevenantAssociation()
    static let registrationLargeBlob = RevenantAssociation()
    static let registrationPRF = RevenantAssociation()
    static let assertionResultLargeBlob = RevenantAssociation()
    static let assertionResultPRF = RevenantAssociation()
    static let registrationResultLargeBlob = RevenantAssociation()
    static let registrationResultPRF = RevenantAssociation()
    static let platformRegistrationClientData = RevenantAssociation()
    static let platformAssertionClientData = RevenantAssociation()

    static func get<T>(_ object: AnyObject, _ key: RevenantAssociation, as type: T.Type) -> T? {
        (objc_getAssociatedObject(object, key.pointer) as? RevenantBox)?.value as? T
    }

    static func set<T>(_ object: AnyObject, _ key: RevenantAssociation, _ value: T?) {
        objc_setAssociatedObject(object, key.pointer, value.map { RevenantBox($0) }, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

public struct ASPublicKeyCredentialClientData: Sendable {
    public enum CrossOriginValue: Sendable, Equatable, Hashable {
        case crossOrigin
        case sameOriginWithAncestors

        public static func == (a: ASPublicKeyCredentialClientData.CrossOriginValue, b: ASPublicKeyCredentialClientData.CrossOriginValue) -> Bool {
            switch (a, b) {
            case (.crossOrigin, .crossOrigin), (.sameOriginWithAncestors, .sameOriginWithAncestors):
                return true
            default:
                return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .crossOrigin: hasher.combine(0)
            case .sameOriginWithAncestors: hasher.combine(1)
            }
        }
    }

    public var challenge: Data
    public var origin: String
    public var topOrigin: String?
    public var crossOrigin: ASPublicKeyCredentialClientData.CrossOriginValue?

    public init(challenge: Data, origin: String, topOrigin: String? = nil, crossOrigin: ASPublicKeyCredentialClientData.CrossOriginValue? = nil) {
        self.challenge = challenge
        self.origin = origin
        self.topOrigin = topOrigin
        self.crossOrigin = crossOrigin
    }
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput {
    public enum Operation {
        case read
        case write(Data)
    }

    public static var read: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput {
        ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput(operation: .read)
    }

    public static func write(_ data: Data) -> ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput {
        ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput(operation: .write(data))
    }

    public var operation: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput.Operation

    private init(operation: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput.Operation) {
        self.operation = operation
    }
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput {
    public enum SupportRequirement: Equatable, Hashable {
        case required
        case preferred

        public static func == (a: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.SupportRequirement, b: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.SupportRequirement) -> Bool {
            switch (a, b) {
            case (.required, .required), (.preferred, .preferred):
                return true
            default:
                return false
            }
        }

        public func hash(into hasher: inout Hasher) {
            switch self {
            case .required: hasher.combine(0)
            case .preferred: hasher.combine(1)
            }
        }
    }

    public static var supportRequired: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput {
        ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput(supportRequirement: .required)
    }

    public static var supportPreferred: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput {
        ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput(supportRequirement: .preferred)
    }

    public var supportRequirement: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.SupportRequirement

    private init(supportRequirement: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.SupportRequirement) {
        self.supportRequirement = supportRequirement
    }
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput {
    public enum OperationResult {
        case read(data: Data?)
        case write(success: Bool)
    }

    public static func read(data: Data?) -> ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput {
        ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput(result: .read(data: data))
    }

    public static func write(success: Bool) -> ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput {
        ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput(result: .write(success: success))
    }

    public var result: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput.OperationResult

    private init(result: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput.OperationResult) {
        self.result = result
    }
}

public struct ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput {
    public static var supported: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput {
        ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput(isSupported: true)
    }

    public static var unsupported: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput {
        ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput(isSupported: false)
    }

    public var isSupported: Bool

    private init(isSupported: Bool) {
        self.isSupported = isSupported
    }
}

public struct ASAuthorizationPublicKeyCredentialPRFAssertionInput {
    public struct InputValues {
        public var saltInput1: Data
        public var saltInput2: Data?

        public init(saltInput1: Data, saltInput2: Data? = nil) {
            self.saltInput1 = saltInput1
            self.saltInput2 = saltInput2
        }

        public static func saltInput1(_ saltInput1: Data, saltInput2: Data? = nil) -> ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues {
            ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues(saltInput1: saltInput1, saltInput2: saltInput2)
        }
    }

    public static func inputValues(_ inputValues: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues, perCredentialInputValues: [Data: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues]? = nil) -> ASAuthorizationPublicKeyCredentialPRFAssertionInput {
        ASAuthorizationPublicKeyCredentialPRFAssertionInput(inputValues: inputValues, perCredentialInputValues: perCredentialInputValues)
    }

    public static func perCredentialInputValues(_ perCredentialInputValues: [Data: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues]) -> ASAuthorizationPublicKeyCredentialPRFAssertionInput {
        ASAuthorizationPublicKeyCredentialPRFAssertionInput(inputValues: nil, perCredentialInputValues: perCredentialInputValues)
    }

    public let inputValues: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues?
    public let perCredentialInputValues: [Data: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues]?

    private init(inputValues: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues?, perCredentialInputValues: [Data: ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues]?) {
        self.inputValues = inputValues
        self.perCredentialInputValues = perCredentialInputValues
    }
}

public struct ASAuthorizationPublicKeyCredentialPRFAssertionOutput {
    public let first: SymmetricKey
    public let second: SymmetricKey?

    public init(first: SymmetricKey, second: SymmetricKey?) {
        self.first = first
        self.second = second
    }
}

public struct ASAuthorizationPublicKeyCredentialPRFRegistrationInput {
    public typealias InputValues = ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues

    public static var checkForSupport: ASAuthorizationPublicKeyCredentialPRFRegistrationInput {
        ASAuthorizationPublicKeyCredentialPRFRegistrationInput(shouldCheckForSupport: true, inputValues: nil)
    }

    public static func inputValues(_ inputValues: ASAuthorizationPublicKeyCredentialPRFRegistrationInput.InputValues) -> ASAuthorizationPublicKeyCredentialPRFRegistrationInput {
        ASAuthorizationPublicKeyCredentialPRFRegistrationInput(shouldCheckForSupport: false, inputValues: inputValues)
    }

    public let shouldCheckForSupport: Bool
    public let inputValues: ASAuthorizationPublicKeyCredentialPRFRegistrationInput.InputValues?

    private init(shouldCheckForSupport: Bool, inputValues: ASAuthorizationPublicKeyCredentialPRFRegistrationInput.InputValues?) {
        self.shouldCheckForSupport = shouldCheckForSupport
        self.inputValues = inputValues
    }
}

public struct ASAuthorizationPublicKeyCredentialPRFRegistrationOutput {
    public static var supported: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput {
        ASAuthorizationPublicKeyCredentialPRFRegistrationOutput(isSupported: true, first: nil, second: nil)
    }

    public static var unsupported: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput {
        ASAuthorizationPublicKeyCredentialPRFRegistrationOutput(isSupported: false, first: nil, second: nil)
    }

    public let isSupported: Bool
    public let first: SymmetricKey?
    public let second: SymmetricKey?

    public init(first: SymmetricKey, second: SymmetricKey?) {
        self.init(isSupported: true, first: first, second: second)
    }

    private init(isSupported: Bool, first: SymmetricKey?, second: SymmetricKey?) {
        self.isSupported = isSupported
        self.first = first
        self.second = second
    }
}

public struct ASPasskeyAssertionCredentialExtensionInput {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput? {
        get { largeBlobValue }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionInput? {
        get { prfValue }
    }

    private let largeBlobValue: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput?
    private let prfValue: ASAuthorizationPublicKeyCredentialPRFAssertionInput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput? = nil, prf: ASAuthorizationPublicKeyCredentialPRFAssertionInput? = nil) {
        largeBlobValue = largeBlob
        prfValue = prf
    }
}

public struct ASPasskeyAssertionCredentialExtensionOutput {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput? {
        get { largeBlobValue }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput? {
        get { prfValue }
    }

    private let largeBlobValue: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput?
    private let prfValue: ASAuthorizationPublicKeyCredentialPRFAssertionOutput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput? = nil, prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput? = nil) {
        largeBlobValue = largeBlob
        prfValue = prf
    }
}

public struct ASPasskeyRegistrationCredentialExtensionInput {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput? {
        get { largeBlobValue }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationInput? {
        get { prfValue }
    }

    private let largeBlobValue: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput?
    private let prfValue: ASAuthorizationPublicKeyCredentialPRFRegistrationInput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput? = nil, prf: ASAuthorizationPublicKeyCredentialPRFRegistrationInput? = nil) {
        largeBlobValue = largeBlob
        prfValue = prf
    }
}

public struct ASPasskeyRegistrationCredentialExtensionOutput {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput? {
        get { largeBlobValue }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput? {
        get { prfValue }
    }

    private let largeBlobValue: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput?
    private let prfValue: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput? = nil, prf: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput? = nil) {
        largeBlobValue = largeBlob
        prfValue = prf
    }
}

public enum ASPasskeyCredentialExtensionInput {
    case none
    case assertion(ASPasskeyAssertionCredentialExtensionInput)
    case registration(ASPasskeyRegistrationCredentialExtensionInput)
}

extension ASPasskeyAssertionCredential {
    public convenience init(userHandle: Data, relyingParty: String, signature: Data, clientDataHash: Data, authenticatorData: Data, credentialID: Data, extensionOutput: ASPasskeyAssertionCredentialExtensionOutput?) {
        self.init(userHandle: userHandle, relyingParty: relyingParty, signature: signature, clientDataHash: clientDataHash, authenticatorData: authenticatorData, credentialID: credentialID)
        RevenantAssociations.set(self, RevenantAssociations.passkeyAssertionOutput, extensionOutput)
    }

    public var extensionOutput: ASPasskeyAssertionCredentialExtensionOutput? {
        get { RevenantAssociations.get(self, RevenantAssociations.passkeyAssertionOutput, as: ASPasskeyAssertionCredentialExtensionOutput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.passkeyAssertionOutput, newValue) }
    }
}

extension ASPasskeyCredentialIdentity {
    public convenience init(relyingPartyIdentifier: String, userName: String, credentialID: Data, userHandle: Data, recordIdentifier: String? = nil) {
        self.init(relyingPartyIdentifier: relyingPartyIdentifier, userName: userName, credentialID: credentialID, userHandle: userHandle, recordIdentifier: recordIdentifier)
    }
}

extension ASPasskeyCredentialRequest {
    public convenience init(credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data, userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference, supportedAlgorithms: [ASCOSEAlgorithmIdentifier]) {
        self.init(credentialIdentity: credentialIdentity, clientDataHash: clientDataHash, userVerificationPreference: userVerificationPreference, supportedAlgorithms: supportedAlgorithms.map { NSNumber(value: $0.rawValue) })
        RevenantAssociations.set(self, RevenantAssociations.requestExtensionInput, ASPasskeyCredentialExtensionInput.none)
    }

    public convenience init(credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data, userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference, supportedAlgorithms: [ASCOSEAlgorithmIdentifier], extensionInput: ASPasskeyRegistrationCredentialExtensionInput?) {
        self.init(credentialIdentity: credentialIdentity, clientDataHash: clientDataHash, userVerificationPreference: userVerificationPreference, supportedAlgorithms: supportedAlgorithms.map { NSNumber(value: $0.rawValue) })
        RevenantAssociations.set(self, RevenantAssociations.requestExtensionInput, extensionInput.map { ASPasskeyCredentialExtensionInput.registration($0) } ?? ASPasskeyCredentialExtensionInput.none)
    }

    public convenience init(credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data, userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference, supportedAlgorithms: [ASCOSEAlgorithmIdentifier], extensionInput: ASPasskeyAssertionCredentialExtensionInput?) {
        self.init(credentialIdentity: credentialIdentity, clientDataHash: clientDataHash, userVerificationPreference: userVerificationPreference, supportedAlgorithms: supportedAlgorithms.map { NSNumber(value: $0.rawValue) })
        RevenantAssociations.set(self, RevenantAssociations.requestExtensionInput, extensionInput.map { ASPasskeyCredentialExtensionInput.assertion($0) } ?? ASPasskeyCredentialExtensionInput.none)
    }

    public var supportedAlgorithms: [ASCOSEAlgorithmIdentifier] {
        __supportedAlgorithms.map { ASCOSEAlgorithmIdentifier(rawValue: $0.intValue) }
    }

    public var extensionInput: ASPasskeyCredentialExtensionInput {
        RevenantAssociations.get(self, RevenantAssociations.requestExtensionInput, as: ASPasskeyCredentialExtensionInput.self) ?? .none
    }
}

extension ASPasskeyCredentialRequestParameters {
    public var extensionInput: ASPasskeyAssertionCredentialExtensionInput? {
        RevenantAssociations.get(self, RevenantAssociations.parametersExtensionInput, as: ASPasskeyAssertionCredentialExtensionInput.self)
    }
}

extension ASPasskeyRegistrationCredential {
    public convenience init(relyingParty: String, clientDataHash: Data, credentialID: Data, attestationObject: Data, extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput?) {
        self.init(relyingParty: relyingParty, clientDataHash: clientDataHash, credentialID: credentialID, attestationObject: attestationObject)
        RevenantAssociations.set(self, RevenantAssociations.passkeyRegistrationOutput, extensionOutput)
    }

    public var extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput? {
        get { RevenantAssociations.get(self, RevenantAssociations.passkeyRegistrationOutput, as: ASPasskeyRegistrationCredentialExtensionOutput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.passkeyRegistrationOutput, newValue) }
    }
}

extension ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput? {
        get { RevenantAssociations.get(self, RevenantAssociations.registrationLargeBlob, as: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.registrationLargeBlob, newValue) }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationInput? {
        get { RevenantAssociations.get(self, RevenantAssociations.registrationPRF, as: ASAuthorizationPublicKeyCredentialPRFRegistrationInput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.registrationPRF, newValue) }
    }
}

extension ASAuthorizationPlatformPublicKeyCredentialAssertionRequest {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput? {
        get { RevenantAssociations.get(self, RevenantAssociations.assertionLargeBlob, as: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.assertionLargeBlob, newValue) }
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionInput? {
        get { RevenantAssociations.get(self, RevenantAssociations.assertionPRF, as: ASAuthorizationPublicKeyCredentialPRFAssertionInput.self) }
        set { RevenantAssociations.set(self, RevenantAssociations.assertionPRF, newValue) }
    }
}

extension ASAuthorizationPlatformPublicKeyCredentialAssertion {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput? {
        RevenantAssociations.get(self, RevenantAssociations.assertionResultLargeBlob, as: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput.self)
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput? {
        RevenantAssociations.get(self, RevenantAssociations.assertionResultPRF, as: ASAuthorizationPublicKeyCredentialPRFAssertionOutput.self)
    }
}

extension ASAuthorizationPlatformPublicKeyCredentialRegistration {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput? {
        RevenantAssociations.get(self, RevenantAssociations.registrationResultLargeBlob, as: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput.self)
    }

    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput? {
        RevenantAssociations.get(self, RevenantAssociations.registrationResultPRF, as: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput.self)
    }
}

public struct ASAuthorizationWebBrowserPlatformPublicKeyCredential: Sendable {
    public let name: String
    public let customTitle: String
    public let relyingParty: String
    public let credentialID: Data
    public let userHandle: Data
    public let providerName: String
}

extension ASAuthorizationPlatformPublicKeyCredentialAssertion: @unchecked Sendable {}
extension ASAuthorizationPlatformPublicKeyCredentialAssertionRequest: @unchecked Sendable {}
extension ASAuthorizationPlatformPublicKeyCredentialRegistration: @unchecked Sendable {}
extension ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest: @unchecked Sendable {}
extension ASAuthorizationPlatformPublicKeyCredentialProvider: @unchecked Sendable {}
extension ASAuthorizationSecurityKeyPublicKeyCredentialProvider: @unchecked Sendable {}
