import Foundation
@_implementationOnly import RevenantASBridge

@objc public class ASAuthorizationAccountCreationPlatformPublicKeyCredential: NSObject, ASAuthorizationCredential, @unchecked Sendable {
    @objc public static let supportsSecureCoding: Bool = true

    public var name: PersonNameComponents?
    private let identifier: ASContactIdentifier
    public var credentialRegistration: ASAuthorizationPlatformPublicKeyCredentialRegistration

    public var contactIdentifier: ASContactIdentifier {
        identifier
    }

    private init(name: PersonNameComponents?, contactIdentifier: ASContactIdentifier, credentialRegistration: ASAuthorizationPlatformPublicKeyCredentialRegistration) {
        self.name = name
        self.identifier = contactIdentifier
        self.credentialRegistration = credentialRegistration
        super.init()
    }

    @objc public func copy(with zone: NSZone? = nil) -> Any {
        ASAuthorizationAccountCreationPlatformPublicKeyCredential(name: name, contactIdentifier: identifier, credentialRegistration: credentialRegistration)
    }

    @objc public func encode(with coder: NSCoder) {
        if let name, let data = try? JSONEncoder().encode(name) {
            coder.encode(data, forKey: "name")
        }
        switch identifier {
        case .phoneNumber(let phone):
            coder.encode("phoneNumber", forKey: "contactKind")
            coder.encode(phone.value, forKey: "contactValue")
        case .email(let email):
            coder.encode("email", forKey: "contactKind")
            coder.encode(email.value, forKey: "contactValue")
        }
        coder.encode(credentialRegistration, forKey: "credentialRegistration")
    }

    @objc required convenience public init?(coder: NSCoder) {
        guard let kind = coder.decodeObject(forKey: "contactKind") as? String,
              let value = coder.decodeObject(forKey: "contactValue") as? String,
              let registration = coder.decodeObject(forKey: "credentialRegistration") as? ASAuthorizationPlatformPublicKeyCredentialRegistration else {
            return nil
        }
        let contact: ASContactIdentifier
        switch kind {
        case "phoneNumber": contact = .phoneNumber(ASPhoneNumberIdentifier(value: value))
        case "email": contact = .email(ASEmailIdentifier(value: value))
        default: return nil
        }
        var name: PersonNameComponents?
        if let data = coder.decodeObject(forKey: "name") as? Data {
            name = try? JSONDecoder().decode(PersonNameComponents.self, from: data)
        }
        self.init(name: name, contactIdentifier: contact, credentialRegistration: registration)
    }
}

@objc public class ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest: ASAuthorizationRequest, Codable, @unchecked Sendable {
    public let acceptedContactIdentifiers: [ASContactIdentifierRequest]
    public let shouldRequestName: Bool
    public let relyingPartyIdentifier: String
    public let challenge: Data
    public let userID: Data

    public init(provider: any ASAuthorizationProvider, acceptedContactIdentifiers: [ASContactIdentifierRequest], shouldRequestName: Bool, relyingPartyIdentifier: String, challenge: Data, userID: Data) {
        self.acceptedContactIdentifiers = acceptedContactIdentifiers
        self.shouldRequestName = shouldRequestName
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.challenge = challenge
        self.userID = userID
        super.init(provider: provider)
        revenant_markRequiresPasskeys()
    }

    @objc override dynamic public func encode(with coder: NSCoder) {
        super.encode(with: coder)
        if let data = try? JSONEncoder().encode(acceptedContactIdentifiers) {
            coder.encode(data, forKey: "acceptedContactIdentifiers")
        }
        coder.encode(shouldRequestName, forKey: "shouldRequestName")
        coder.encode(relyingPartyIdentifier, forKey: "relyingPartyIdentifier")
        coder.encode(challenge, forKey: "challenge")
        coder.encode(userID, forKey: "userID")
    }

    @objc override dynamic public func copy(with zone: NSZone? = nil) -> Any {
        self
    }

    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: RequestKeys.self)
        acceptedContactIdentifiers = try container.decode([ASContactIdentifierRequest].self, forKey: .acceptedContactIdentifiers)
        shouldRequestName = try container.decode(Bool.self, forKey: .shouldRequestName)
        relyingPartyIdentifier = try container.decode(String.self, forKey: .relyingPartyIdentifier)
        challenge = try container.decode(Data.self, forKey: .challenge)
        userID = try container.decode(Data.self, forKey: .userID)
        super.init(provider: nil)
        revenant_markRequiresPasskeys()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: RequestKeys.self)
        try container.encode(acceptedContactIdentifiers, forKey: .acceptedContactIdentifiers)
        try container.encode(shouldRequestName, forKey: .shouldRequestName)
        try container.encode(relyingPartyIdentifier, forKey: .relyingPartyIdentifier)
        try container.encode(challenge, forKey: .challenge)
        try container.encode(userID, forKey: .userID)
    }

    private enum RequestKeys: String, CodingKey {
        case acceptedContactIdentifiers
        case shouldRequestName
        case relyingPartyIdentifier
        case challenge
        case userID
    }

    required init?(coder: NSCoder) {
        guard let data = coder.decodeObject(forKey: "acceptedContactIdentifiers") as? Data,
              let contacts = try? JSONDecoder().decode([ASContactIdentifierRequest].self, from: data),
              let relyingParty = coder.decodeObject(forKey: "relyingPartyIdentifier") as? String,
              let challenge = coder.decodeObject(forKey: "challenge") as? Data,
              let userID = coder.decodeObject(forKey: "userID") as? Data else {
            return nil
        }
        acceptedContactIdentifiers = contacts
        shouldRequestName = coder.decodeBool(forKey: "shouldRequestName")
        relyingPartyIdentifier = relyingParty
        self.challenge = challenge
        self.userID = userID
        super.init(coder: coder)
        revenant_markRequiresPasskeys()
    }
}

@objc public class ASAuthorizationAccountCreationProvider: NSObject, ASAuthorizationProvider {
    public override init() {
        super.init()
    }

    public func createPlatformPublicKeyCredentialRegistrationRequest(acceptedContactIdentifiers: [ASContactIdentifierRequest], shouldRequestName: Bool, relyingPartyIdentifier: String, challenge: Data, userID: Data) -> ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest {
        ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest(provider: self, acceptedContactIdentifiers: acceptedContactIdentifiers, shouldRequestName: shouldRequestName, relyingPartyIdentifier: relyingPartyIdentifier, challenge: challenge, userID: userID)
    }
}
