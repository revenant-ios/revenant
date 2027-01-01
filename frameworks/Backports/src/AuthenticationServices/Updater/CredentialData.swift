import Foundation

public var ASCredentialExchangeActivity: String { "ASCredentialExchangeActivity" }
public var ASCredentialImportToken: String { "ASCredentialImportToken" }

public struct ASAutoFillURLScope: Codable, Hashable, Sendable {
    public enum Scheme: String, Codable, Sendable {
        case http
        case https
    }

    public var scheme: ASAutoFillURLScope.Scheme
    public var host: String
    public var port: Int?
    public var path: String

    public init(scheme: ASAutoFillURLScope.Scheme = .https, host: String, port: Int? = nil, path: String = "") {
        self.scheme = scheme
        self.host = host
        self.port = port
        self.path = path
    }

    public init?(url: URL) {
        guard let scheme = ASAutoFillURLScope.Scheme(rawValue: url.scheme ?? ""), let host = url.host else {
            return nil
        }
        self.init(scheme: scheme, host: host, port: url.port, path: url.path)
    }

    public var url: URL? {
        var components = URLComponents()
        components.scheme = scheme.rawValue
        components.host = host
        components.port = port
        components.path = path
        return components.url
    }

    public static func == (a: ASAutoFillURLScope, b: ASAutoFillURLScope) -> Bool {
        a.scheme == b.scheme && a.host == b.host && a.port == b.port && a.path == b.path
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(scheme)
        hasher.combine(host)
        hasher.combine(port)
        hasher.combine(path)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public enum ASContactIdentifier: Sendable {
    case phoneNumber(ASPhoneNumberIdentifier)
    case email(ASEmailIdentifier)
}

public struct ASPhoneNumberIdentifier: Sendable {
    public var value: String
}

public struct ASEmailIdentifier: Sendable {
    public var value: String
}

public enum ASContactIdentifierRequest: Sendable {
    case phoneNumber
    case email

    public static func == (a: ASContactIdentifierRequest, b: ASContactIdentifierRequest) -> Bool {
        switch (a, b) {
        case (.phoneNumber, .phoneNumber), (.email, .email):
            return true
        default:
            return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .phoneNumber:
            hasher.combine(0)
        case .email:
            hasher.combine(1)
        }
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

extension ASContactIdentifierRequest: Codable {
    private enum CodingKeys: String, CodingKey {
        case phoneNumber
        case email
    }

    private struct NoFields: Codable {}

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .phoneNumber:
            try container.encode(NoFields(), forKey: .phoneNumber)
        case .email:
            try container.encode(NoFields(), forKey: .email)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.phoneNumber) {
            self = .phoneNumber
        } else if container.contains(.email) {
            self = .email
        } else {
            throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown contact identifier request"))
        }
    }
}

public struct ASExportedCredentialData: Codable, Hashable, Sendable {
    public enum FormatVersion: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
        case v1

        private enum CodingKeys: String, CodingKey {
            case major
            case minor
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let major = try container.decode(Int.self, forKey: .major)
            let minor = try container.decode(Int.self, forKey: .minor)
            guard major == 1, minor == 0 else {
                throw DecodingError.dataCorrupted(DecodingError.Context(codingPath: decoder.codingPath, debugDescription: "Unknown export format version \(major).\(minor)"))
            }
            self = .v1
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .v1:
                try container.encode(1, forKey: .major)
                try container.encode(0, forKey: .minor)
            }
        }
    }

    public let formatVersion: ASExportedCredentialData.FormatVersion
    public let exporterRelyingPartyIdentifier: String
    public let exporterDisplayName: String
    public let timestamp: Date
    public var accounts: [ASImportableAccount]

    public init(accounts: [ASImportableAccount], formatVersion: ASExportedCredentialData.FormatVersion, exporterRelyingPartyIdentifier: String, exporterDisplayName: String, timestamp: Date) {
        self.accounts = accounts
        self.formatVersion = formatVersion
        self.exporterRelyingPartyIdentifier = exporterRelyingPartyIdentifier
        self.exporterDisplayName = exporterDisplayName
        self.timestamp = timestamp
    }

    public static func == (a: ASExportedCredentialData, b: ASExportedCredentialData) -> Bool {
        a.formatVersion == b.formatVersion && a.exporterRelyingPartyIdentifier == b.exporterRelyingPartyIdentifier && a.exporterDisplayName == b.exporterDisplayName && a.timestamp == b.timestamp && a.accounts == b.accounts
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(formatVersion)
        hasher.combine(exporterRelyingPartyIdentifier)
        hasher.combine(exporterDisplayName)
        hasher.combine(timestamp)
        hasher.combine(accounts)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ASImportableAccount: Codable, Hashable, Sendable {
    public var id: Data
    public var userName: String
    public var email: String
    public var fullName: String?
    public var collections: [ASImportableCollection]
    public var items: [ASImportableItem]

    public init(id: Data, userName: String, email: String, fullName: String? = nil, collections: [ASImportableCollection], items: [ASImportableItem]) {
        self.id = id
        self.userName = userName
        self.email = email
        self.fullName = fullName
        self.collections = collections
        self.items = items
    }

    public static func == (a: ASImportableAccount, b: ASImportableAccount) -> Bool {
        a.id == b.id && a.userName == b.userName && a.email == b.email && a.fullName == b.fullName && a.collections == b.collections && a.items == b.items
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(userName)
        hasher.combine(email)
        hasher.combine(fullName)
        hasher.combine(collections)
        hasher.combine(items)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ASImportableCollection: Codable, Hashable, Sendable {
    public var id: Data
    public var created: Date?
    public var lastModified: Date?
    public var title: String
    public var subtitle: String?
    public var items: [ASImportableLinkedItem]
    public var subcollections: [ASImportableCollection]

    public init(id: Data, created: Date?, lastModified: Date?, title: String, subtitle: String? = nil, items: [ASImportableLinkedItem], subcollections: [ASImportableCollection] = []) {
        self.id = id
        self.created = created
        self.lastModified = lastModified
        self.title = title
        self.subtitle = subtitle
        self.items = items
        self.subcollections = subcollections
    }

    public static func == (a: ASImportableCollection, b: ASImportableCollection) -> Bool {
        a.id == b.id && a.created == b.created && a.lastModified == b.lastModified && a.title == b.title && a.subtitle == b.subtitle && a.items == b.items && a.subcollections == b.subcollections
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(created)
        hasher.combine(lastModified)
        hasher.combine(title)
        hasher.combine(subtitle)
        hasher.combine(items)
        hasher.combine(subcollections)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ASImportableLinkedItem: Codable, Hashable, Sendable {
    public var item: Data
    public var account: Data?

    public init(item: Data, account: Data? = nil) {
        self.item = item
        self.account = account
    }

    public static func == (a: ASImportableLinkedItem, b: ASImportableLinkedItem) -> Bool {
        a.item == b.item && a.account == b.account
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(item)
        hasher.combine(account)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ASImportableItem: Codable, Hashable, Sendable {
    public var id: Data
    public var created: Date?
    public var lastModified: Date?
    public var title: String
    public var subtitle: String?
    public var favorite: Bool
    public var scope: ASImportableCredentialScope?
    public var tags: [String]
    public var credentials: [ASImportableCredential]

    public init(id: Data, title: String, subtitle: String? = nil, favorite: Bool = false, scope: ASImportableCredentialScope? = nil, credentials: [ASImportableCredential], tags: [String] = []) {
        self.id = id
        self.created = nil
        self.lastModified = nil
        self.title = title
        self.subtitle = subtitle
        self.favorite = favorite
        self.scope = scope
        self.credentials = credentials
        self.tags = tags
    }

    public init(id: Data, created: Date, lastModified: Date, title: String, subtitle: String? = nil, favorite: Bool = false, scope: ASImportableCredentialScope? = nil, credentials: [ASImportableCredential], tags: [String] = []) {
        self.id = id
        self.created = created
        self.lastModified = lastModified
        self.title = title
        self.subtitle = subtitle
        self.favorite = favorite
        self.scope = scope
        self.credentials = credentials
        self.tags = tags
    }

    public static func == (a: ASImportableItem, b: ASImportableItem) -> Bool {
        a.id == b.id && a.created == b.created && a.lastModified == b.lastModified && a.title == b.title && a.subtitle == b.subtitle && a.favorite == b.favorite && a.scope == b.scope && a.tags == b.tags && a.credentials == b.credentials
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(created)
        hasher.combine(lastModified)
        hasher.combine(title)
        hasher.combine(subtitle)
        hasher.combine(favorite)
        hasher.combine(scope)
        hasher.combine(tags)
        hasher.combine(credentials)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

public struct ASImportableCredentialScope: Codable, Hashable, Sendable {
    public var urls: [URL]
    public var androidApps: [ASImportableCredentialScope.AndroidAppID]

    public init(urls: [URL], androidApps: [ASImportableCredentialScope.AndroidAppID] = []) {
        self.urls = urls
        self.androidApps = androidApps
    }

    public static func == (a: ASImportableCredentialScope, b: ASImportableCredentialScope) -> Bool {
        a.urls == b.urls && a.androidApps == b.androidApps
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(urls)
        hasher.combine(androidApps)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}

extension ASImportableCredentialScope {
    public struct AndroidAppID: Codable, Hashable, Sendable {
        public var bundleID: String
        public var certificate: ASImportableCredentialScope.AndroidAppCertificationFingerprint?
        public var name: String?

        public init(bundleID: String, certificate: ASImportableCredentialScope.AndroidAppCertificationFingerprint?, name: String?) {
            self.bundleID = bundleID
            self.certificate = certificate
            self.name = name
        }

        public static func == (a: ASImportableCredentialScope.AndroidAppID, b: ASImportableCredentialScope.AndroidAppID) -> Bool {
            a.bundleID == b.bundleID && a.certificate == b.certificate && a.name == b.name
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(bundleID)
            hasher.combine(certificate)
            hasher.combine(name)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct AndroidAppCertificationFingerprint: Codable, Hashable, Sendable {
        public var fingerprint: Data
        public var hashAlgorithm: String

        public init(fingerprint: Data, hashAlgorithm: String) {
            self.fingerprint = fingerprint
            self.hashAlgorithm = hashAlgorithm
        }

        public static func == (a: ASImportableCredentialScope.AndroidAppCertificationFingerprint, b: ASImportableCredentialScope.AndroidAppCertificationFingerprint) -> Bool {
            a.fingerprint == b.fingerprint && a.hashAlgorithm == b.hashAlgorithm
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(fingerprint)
            hasher.combine(hashAlgorithm)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }
}

public enum ASImportableCredential: Codable, Hashable, Sendable {
    case address(ASImportableCredential.Address)
    case apiKey(ASImportableCredential.APIKey)
    case basicAuthentication(ASImportableCredential.BasicAuthentication)
    case creditCard(ASImportableCredential.CreditCard)
    case customFields(ASImportableCredential.CustomFields)
    case driversLicense(ASImportableCredential.DriversLicense)
    case generatedPassword(ASImportableCredential.GeneratedPassword)
    case identityDocument(ASImportableCredential.IdentityDocument)
    case itemReference(ASImportableCredential.ItemReference)
    case note(ASImportableCredential.Note)
    case passkey(ASImportableCredential.Passkey)
    case passport(ASImportableCredential.Passport)
    case personName(ASImportableCredential.PersonName)
    case sshKey(ASImportableCredential.SSHKey)
    case totp(ASImportableCredential.TOTP)
    case wifi(ASImportableCredential.WiFi)

    public static func == (a: ASImportableCredential, b: ASImportableCredential) -> Bool {
        switch (a, b) {
        case let (.address(x), .address(y)): return x == y
        case let (.apiKey(x), .apiKey(y)): return x == y
        case let (.basicAuthentication(x), .basicAuthentication(y)): return x == y
        case let (.creditCard(x), .creditCard(y)): return x == y
        case let (.customFields(x), .customFields(y)): return x == y
        case let (.driversLicense(x), .driversLicense(y)): return x == y
        case let (.generatedPassword(x), .generatedPassword(y)): return x == y
        case let (.identityDocument(x), .identityDocument(y)): return x == y
        case let (.itemReference(x), .itemReference(y)): return x == y
        case let (.note(x), .note(y)): return x == y
        case let (.passkey(x), .passkey(y)): return x == y
        case let (.passport(x), .passport(y)): return x == y
        case let (.personName(x), .personName(y)): return x == y
        case let (.sshKey(x), .sshKey(y)): return x == y
        case let (.totp(x), .totp(y)): return x == y
        case let (.wifi(x), .wifi(y)): return x == y
        default: return false
        }
    }

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .address(let x): hasher.combine(0); hasher.combine(x)
        case .apiKey(let x): hasher.combine(1); hasher.combine(x)
        case .basicAuthentication(let x): hasher.combine(2); hasher.combine(x)
        case .creditCard(let x): hasher.combine(3); hasher.combine(x)
        case .customFields(let x): hasher.combine(4); hasher.combine(x)
        case .driversLicense(let x): hasher.combine(5); hasher.combine(x)
        case .generatedPassword(let x): hasher.combine(6); hasher.combine(x)
        case .identityDocument(let x): hasher.combine(7); hasher.combine(x)
        case .itemReference(let x): hasher.combine(8); hasher.combine(x)
        case .note(let x): hasher.combine(9); hasher.combine(x)
        case .passkey(let x): hasher.combine(10); hasher.combine(x)
        case .passport(let x): hasher.combine(11); hasher.combine(x)
        case .personName(let x): hasher.combine(12); hasher.combine(x)
        case .sshKey(let x): hasher.combine(13); hasher.combine(x)
        case .totp(let x): hasher.combine(14); hasher.combine(x)
        case .wifi(let x): hasher.combine(15); hasher.combine(x)
        }
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }

    public struct Address: Codable, Hashable, Sendable {
        public var streetAddress: ASImportableEditableField?
        public var postalCode: ASImportableEditableField?
        public var city: ASImportableEditableField?
        public var territory: ASImportableEditableField?
        public var country: ASImportableEditableField?
        public var telephone: ASImportableEditableField?

        public init(streetAddress: ASImportableEditableField?, postalCode: ASImportableEditableField?, city: ASImportableEditableField?, territory: ASImportableEditableField?, country: ASImportableEditableField?, telephone: ASImportableEditableField?) {
            self.streetAddress = streetAddress
            self.postalCode = postalCode
            self.city = city
            self.territory = territory
            self.country = country
            self.telephone = telephone
        }

        public static func == (a: Address, b: Address) -> Bool {
            a.streetAddress == b.streetAddress && a.postalCode == b.postalCode && a.city == b.city && a.territory == b.territory && a.country == b.country && a.telephone == b.telephone
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(streetAddress)
            hasher.combine(postalCode)
            hasher.combine(city)
            hasher.combine(territory)
            hasher.combine(country)
            hasher.combine(telephone)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct APIKey: Codable, Hashable, Sendable {
        public var key: ASImportableEditableField?
        public var userName: ASImportableEditableField?
        public var keyType: ASImportableEditableField?
        public var url: ASImportableEditableField?
        public var validFrom: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?

        public init(key: ASImportableEditableField?, userName: ASImportableEditableField?, keyType: ASImportableEditableField?, url: ASImportableEditableField?, validFrom: ASImportableEditableField?, expiryDate: ASImportableEditableField?) {
            self.key = key
            self.userName = userName
            self.keyType = keyType
            self.url = url
            self.validFrom = validFrom
            self.expiryDate = expiryDate
        }

        public static func == (a: APIKey, b: APIKey) -> Bool {
            a.key == b.key && a.userName == b.userName && a.keyType == b.keyType && a.url == b.url && a.validFrom == b.validFrom && a.expiryDate == b.expiryDate
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(key)
            hasher.combine(userName)
            hasher.combine(keyType)
            hasher.combine(url)
            hasher.combine(validFrom)
            hasher.combine(expiryDate)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct BasicAuthentication: Codable, Hashable, Sendable {
        public var userName: ASImportableEditableField?
        public var password: ASImportableEditableField?

        public init(userName: ASImportableEditableField? = nil, password: ASImportableEditableField? = nil) {
            self.userName = userName
            self.password = password
        }

        public static func == (a: BasicAuthentication, b: BasicAuthentication) -> Bool {
            a.userName == b.userName && a.password == b.password
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(userName)
            hasher.combine(password)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct CreditCard: Codable, Hashable, Sendable {
        public var number: ASImportableEditableField?
        public var fullName: ASImportableEditableField?
        public var cardType: ASImportableEditableField?
        public var verificationNumber: ASImportableEditableField?
        public var pin: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?
        public var validFrom: ASImportableEditableField?

        public init(number: ASImportableEditableField?, fullName: ASImportableEditableField?, cardType: ASImportableEditableField?, verificationNumber: ASImportableEditableField?, pin: ASImportableEditableField?, expiryDate: ASImportableEditableField?, validFrom: ASImportableEditableField?) {
            self.number = number
            self.fullName = fullName
            self.cardType = cardType
            self.verificationNumber = verificationNumber
            self.pin = pin
            self.expiryDate = expiryDate
            self.validFrom = validFrom
        }

        public static func == (a: CreditCard, b: CreditCard) -> Bool {
            a.number == b.number && a.fullName == b.fullName && a.cardType == b.cardType && a.verificationNumber == b.verificationNumber && a.pin == b.pin && a.expiryDate == b.expiryDate && a.validFrom == b.validFrom
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(number)
            hasher.combine(fullName)
            hasher.combine(cardType)
            hasher.combine(verificationNumber)
            hasher.combine(pin)
            hasher.combine(expiryDate)
            hasher.combine(validFrom)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct CustomFields: Codable, Hashable, Sendable {
        public var id: Data?
        public var label: String?
        public var fields: [ASImportableEditableField]

        public init(id: Data? = nil, label: String? = nil, fields: [ASImportableEditableField]) {
            self.id = id
            self.label = label
            self.fields = fields
        }

        public static func == (a: CustomFields, b: CustomFields) -> Bool {
            a.id == b.id && a.label == b.label && a.fields == b.fields
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(id)
            hasher.combine(label)
            hasher.combine(fields)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct DriversLicense: Codable, Hashable, Sendable {
        public var fullName: ASImportableEditableField?
        public var birthDate: ASImportableEditableField?
        public var issueDate: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?
        public var issuingAuthority: ASImportableEditableField?
        public var territory: ASImportableEditableField?
        public var country: ASImportableEditableField?
        public var licenseNumber: ASImportableEditableField?
        public var licenseClass: ASImportableEditableField?

        public init(fullName: ASImportableEditableField?, birthDate: ASImportableEditableField?, issueDate: ASImportableEditableField?, expiryDate: ASImportableEditableField?, issuingAuthority: ASImportableEditableField?, territory: ASImportableEditableField?, country: ASImportableEditableField?, licenseNumber: ASImportableEditableField?, licenseClass: ASImportableEditableField?) {
            self.fullName = fullName
            self.birthDate = birthDate
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
            self.territory = territory
            self.country = country
            self.licenseNumber = licenseNumber
            self.licenseClass = licenseClass
        }

        public static func == (a: DriversLicense, b: DriversLicense) -> Bool {
            a.fullName == b.fullName && a.birthDate == b.birthDate && a.issueDate == b.issueDate && a.expiryDate == b.expiryDate && a.issuingAuthority == b.issuingAuthority && a.territory == b.territory && a.country == b.country && a.licenseNumber == b.licenseNumber && a.licenseClass == b.licenseClass
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(fullName)
            hasher.combine(birthDate)
            hasher.combine(issueDate)
            hasher.combine(expiryDate)
            hasher.combine(issuingAuthority)
            hasher.combine(territory)
            hasher.combine(country)
            hasher.combine(licenseNumber)
            hasher.combine(licenseClass)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct GeneratedPassword: Codable, Hashable, Sendable {
        public var password: String

        public init(password: String) {
            self.password = password
        }

        public static func == (a: GeneratedPassword, b: GeneratedPassword) -> Bool {
            a.password == b.password
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(password)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct IdentityDocument: Codable, Hashable, Sendable {
        public var issuingCountry: ASImportableEditableField?
        public var documentNumber: ASImportableEditableField?
        public var identificationNumber: ASImportableEditableField?
        public var nationality: ASImportableEditableField?
        public var fullName: ASImportableEditableField?
        public var birthDate: ASImportableEditableField?
        public var birthPlace: ASImportableEditableField?
        public var sex: ASImportableEditableField?
        public var issueDate: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?
        public var issuingAuthority: ASImportableEditableField?

        public init(issuingCountry: ASImportableEditableField?, documentNumber: ASImportableEditableField?, identificationNumber: ASImportableEditableField?, nationality: ASImportableEditableField?, fullName: ASImportableEditableField?, birthDate: ASImportableEditableField?, birthPlace: ASImportableEditableField?, sex: ASImportableEditableField?, issueDate: ASImportableEditableField?, expiryDate: ASImportableEditableField?, issuingAuthority: ASImportableEditableField?) {
            self.issuingCountry = issuingCountry
            self.documentNumber = documentNumber
            self.identificationNumber = identificationNumber
            self.nationality = nationality
            self.fullName = fullName
            self.birthDate = birthDate
            self.birthPlace = birthPlace
            self.sex = sex
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
        }

        public static func == (a: IdentityDocument, b: IdentityDocument) -> Bool {
            a.issuingCountry == b.issuingCountry && a.documentNumber == b.documentNumber && a.identificationNumber == b.identificationNumber && a.nationality == b.nationality && a.fullName == b.fullName && a.birthDate == b.birthDate && a.birthPlace == b.birthPlace && a.sex == b.sex && a.issueDate == b.issueDate && a.expiryDate == b.expiryDate && a.issuingAuthority == b.issuingAuthority
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(issuingCountry)
            hasher.combine(documentNumber)
            hasher.combine(identificationNumber)
            hasher.combine(nationality)
            hasher.combine(fullName)
            hasher.combine(birthDate)
            hasher.combine(birthPlace)
            hasher.combine(sex)
            hasher.combine(issueDate)
            hasher.combine(expiryDate)
            hasher.combine(issuingAuthority)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct Note: Codable, Hashable, Sendable {
        public var content: ASImportableEditableField

        public init(content: ASImportableEditableField) {
            self.content = content
        }

        public static func == (a: Note, b: Note) -> Bool {
            a.content == b.content
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(content)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct ItemReference: Codable, Hashable, Sendable {
        public var reference: ASImportableLinkedItem

        public init(reference: ASImportableLinkedItem) {
            self.reference = reference
        }

        public static func == (a: ItemReference, b: ItemReference) -> Bool {
            a.reference == b.reference
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(reference)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct Passkey: Codable, Hashable, Sendable {
        public var credentialID: Data
        public var relyingPartyIdentifier: String
        public var userName: String
        public var userDisplayName: String
        public var userHandle: Data
        public var key: Data

        public init(credentialID: Data, relyingPartyIdentifier: String, userName: String, userDisplayName: String, userHandle: Data, key: Data) {
            self.credentialID = credentialID
            self.relyingPartyIdentifier = relyingPartyIdentifier
            self.userName = userName
            self.userDisplayName = userDisplayName
            self.userHandle = userHandle
            self.key = key
        }

        public static func == (a: Passkey, b: Passkey) -> Bool {
            a.credentialID == b.credentialID && a.relyingPartyIdentifier == b.relyingPartyIdentifier && a.userName == b.userName && a.userDisplayName == b.userDisplayName && a.userHandle == b.userHandle && a.key == b.key
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(credentialID)
            hasher.combine(relyingPartyIdentifier)
            hasher.combine(userName)
            hasher.combine(userDisplayName)
            hasher.combine(userHandle)
            hasher.combine(key)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct Passport: Codable, Hashable, Sendable {
        public var issuingCountry: ASImportableEditableField?
        public var passportType: ASImportableEditableField?
        public var passportNumber: ASImportableEditableField?
        public var nationalIdentificationNumber: ASImportableEditableField?
        public var nationality: ASImportableEditableField?
        public var fullName: ASImportableEditableField?
        public var birthDate: ASImportableEditableField?
        public var birthPlace: ASImportableEditableField?
        public var sex: ASImportableEditableField?
        public var issueDate: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?
        public var issuingAuthority: ASImportableEditableField?

        public init(issuingCountry: ASImportableEditableField?, passportType: ASImportableEditableField?, passportNumber: ASImportableEditableField?, nationalIdentificationNumber: ASImportableEditableField?, nationality: ASImportableEditableField?, fullName: ASImportableEditableField?, birthDate: ASImportableEditableField?, birthPlace: ASImportableEditableField?, sex: ASImportableEditableField?, issueDate: ASImportableEditableField?, expiryDate: ASImportableEditableField?, issuingAuthority: ASImportableEditableField?) {
            self.issuingCountry = issuingCountry
            self.passportType = passportType
            self.passportNumber = passportNumber
            self.nationalIdentificationNumber = nationalIdentificationNumber
            self.nationality = nationality
            self.fullName = fullName
            self.birthDate = birthDate
            self.birthPlace = birthPlace
            self.sex = sex
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
        }

        public static func == (a: Passport, b: Passport) -> Bool {
            a.issuingCountry == b.issuingCountry && a.passportType == b.passportType && a.passportNumber == b.passportNumber && a.nationalIdentificationNumber == b.nationalIdentificationNumber && a.nationality == b.nationality && a.fullName == b.fullName && a.birthDate == b.birthDate && a.birthPlace == b.birthPlace && a.sex == b.sex && a.issueDate == b.issueDate && a.expiryDate == b.expiryDate && a.issuingAuthority == b.issuingAuthority
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(issuingCountry)
            hasher.combine(passportType)
            hasher.combine(passportNumber)
            hasher.combine(nationalIdentificationNumber)
            hasher.combine(nationality)
            hasher.combine(fullName)
            hasher.combine(birthDate)
            hasher.combine(birthPlace)
            hasher.combine(sex)
            hasher.combine(issueDate)
            hasher.combine(expiryDate)
            hasher.combine(issuingAuthority)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct PersonName: Codable, Hashable, Sendable {
        public var title: ASImportableEditableField?
        public var given: ASImportableEditableField?
        public var givenInformal: ASImportableEditableField?
        public var given2: ASImportableEditableField?
        public var surnamePrefix: ASImportableEditableField?
        public var surname: ASImportableEditableField?
        public var surname2: ASImportableEditableField?
        public var credentials: ASImportableEditableField?
        public var generation: ASImportableEditableField?

        public init(title: ASImportableEditableField?, given: ASImportableEditableField?, givenInformal: ASImportableEditableField?, given2: ASImportableEditableField?, surnamePrefix: ASImportableEditableField?, surname: ASImportableEditableField?, surname2: ASImportableEditableField?, credentials: ASImportableEditableField?, generation: ASImportableEditableField?) {
            self.title = title
            self.given = given
            self.givenInformal = givenInformal
            self.given2 = given2
            self.surnamePrefix = surnamePrefix
            self.surname = surname
            self.surname2 = surname2
            self.credentials = credentials
            self.generation = generation
        }

        public static func == (a: PersonName, b: PersonName) -> Bool {
            a.title == b.title && a.given == b.given && a.givenInformal == b.givenInformal && a.given2 == b.given2 && a.surnamePrefix == b.surnamePrefix && a.surname == b.surname && a.surname2 == b.surname2 && a.credentials == b.credentials && a.generation == b.generation
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(title)
            hasher.combine(given)
            hasher.combine(givenInformal)
            hasher.combine(given2)
            hasher.combine(surnamePrefix)
            hasher.combine(surname)
            hasher.combine(surname2)
            hasher.combine(credentials)
            hasher.combine(generation)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct SSHKey: Codable, Hashable, Sendable {
        public var keyType: String
        public var privateKey: Data
        public var keyComment: String?
        public var creationDate: ASImportableEditableField?
        public var expiryDate: ASImportableEditableField?
        public var keyGenerationSource: ASImportableEditableField?

        public init(keyType: String, privateKey: Data, keyComment: String?, creationDate: ASImportableEditableField?, expiryDate: ASImportableEditableField?, keyGenerationSource: ASImportableEditableField?) {
            self.keyType = keyType
            self.privateKey = privateKey
            self.keyComment = keyComment
            self.creationDate = creationDate
            self.expiryDate = expiryDate
            self.keyGenerationSource = keyGenerationSource
        }

        public static func == (a: SSHKey, b: SSHKey) -> Bool {
            a.keyType == b.keyType && a.privateKey == b.privateKey && a.keyComment == b.keyComment && a.creationDate == b.creationDate && a.expiryDate == b.expiryDate && a.keyGenerationSource == b.keyGenerationSource
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(keyType)
            hasher.combine(privateKey)
            hasher.combine(keyComment)
            hasher.combine(creationDate)
            hasher.combine(expiryDate)
            hasher.combine(keyGenerationSource)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct TOTP: Codable, Hashable, Sendable {
        public enum Algorithm: String, Codable, Hashable, Sendable {
            case sha1
            case sha256
            case sha512
        }

        public var secret: Data
        public var period: UInt16
        public var digits: UInt16
        public var userName: String?
        public var algorithm: ASImportableCredential.TOTP.Algorithm
        public var issuer: String?

        public init(secret: Data, period: UInt16, digits: UInt16, userName: String?, algorithm: ASImportableCredential.TOTP.Algorithm, issuer: String? = nil) {
            self.secret = secret
            self.period = period
            self.digits = digits
            self.userName = userName
            self.algorithm = algorithm
            self.issuer = issuer
        }

        public static func == (a: TOTP, b: TOTP) -> Bool {
            a.secret == b.secret && a.period == b.period && a.digits == b.digits && a.userName == b.userName && a.algorithm == b.algorithm && a.issuer == b.issuer
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(secret)
            hasher.combine(period)
            hasher.combine(digits)
            hasher.combine(userName)
            hasher.combine(algorithm)
            hasher.combine(issuer)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    public struct WiFi: Codable, Hashable, Sendable {
        public var ssid: ASImportableEditableField?
        public var networkSecurityType: ASImportableEditableField?
        public var passphrase: ASImportableEditableField?
        public var hidden: ASImportableEditableField?

        public init(ssid: ASImportableEditableField?, networkSecurityType: ASImportableEditableField?, passphrase: ASImportableEditableField?, hidden: ASImportableEditableField? = nil) {
            self.ssid = ssid
            self.networkSecurityType = networkSecurityType
            self.passphrase = passphrase
            self.hidden = hidden
        }

        public static func == (a: WiFi, b: WiFi) -> Bool {
            a.ssid == b.ssid && a.networkSecurityType == b.networkSecurityType && a.passphrase == b.passphrase && a.hidden == b.hidden
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(ssid)
            hasher.combine(networkSecurityType)
            hasher.combine(passphrase)
            hasher.combine(hidden)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }
}

public struct ASImportableEditableField: Codable, Hashable, Sendable {
    public enum FieldType: String, Codable, Hashable, Sendable {
        case string
        case concealedString = "concealed-string"
        case email
        case number
        case boolean
        case date
        case yearMonth = "year-month"
        case wifiNetworkSecurityType = "wifi-network-security-type"
        case countryCode = "country-code"
        case subdivisionCode = "subdivision-code"
    }

    public var id: Data?
    public var fieldType: ASImportableEditableField.FieldType
    public var value: String
    public var label: String?

    public init(id: Data?, fieldType: ASImportableEditableField.FieldType, value: String, label: String? = nil) {
        self.id = id
        self.fieldType = fieldType
        self.value = value
        self.label = label
    }

    public static func == (a: ASImportableEditableField, b: ASImportableEditableField) -> Bool {
        a.id == b.id && a.fieldType == b.fieldType && a.value == b.value && a.label == b.label
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(fieldType)
        hasher.combine(value)
        hasher.combine(label)
    }

    public var hashValue: Int {
        var hasher = Hasher()
        hash(into: &hasher)
        return hasher.finalize()
    }
}
