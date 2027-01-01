import Foundation

struct RevenantKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil

    init(_ name: String) {
        stringValue = name
    }

    init?(stringValue: String) {
        self.stringValue = stringValue
    }

    init?(intValue: Int) {
        return nil
    }
}

extension Data {
    func revenantBase64URL(padded: Bool) -> String {
        var text = base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        if !padded {
            text = text.replacingOccurrences(of: "=", with: "")
        }
        return text
    }

    init?(revenantBase64URL text: String) {
        var standard = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while standard.count % 4 != 0 {
            standard.append("=")
        }
        self.init(base64Encoded: standard)
    }
}

enum RevenantBase32 {
    private static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func encode(_ data: Data) -> String {
        var text = ""
        var buffer = 0
        var bits = 0
        for byte in data {
            buffer = ((buffer << 8) | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5 {
                text.append(alphabet[(buffer >> (bits - 5)) & 31])
                bits -= 5
            }
        }
        if bits > 0 {
            text.append(alphabet[(buffer << (5 - bits)) & 31])
        }
        while text.count % 8 != 0 {
            text.append("=")
        }
        return text
    }

    static func decode(_ text: String) -> Data? {
        var bytes: [UInt8] = []
        var buffer = 0
        var bits = 0
        for character in text.uppercased() where character != "=" {
            guard let index = alphabet.firstIndex(of: character) else {
                return nil
            }
            buffer = ((buffer << 5) | index) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bytes.append(UInt8((buffer >> (bits - 8)) & 0xFF))
                bits -= 8
            }
        }
        return Data(bytes)
    }
}

fileprivate func corrupted(_ codingPath: [CodingKey], _ message: String) -> DecodingError {
    DecodingError.dataCorrupted(DecodingError.Context(codingPath: codingPath, debugDescription: message))
}

fileprivate func ckey(_ name: String) -> RevenantKey {
    RevenantKey(name)
}

fileprivate func decodeBase64URL(_ c: KeyedDecodingContainer<RevenantKey>, _ name: String) throws -> Data {
    let text = try c.decode(String.self, forKey: ckey(name))
    guard let data = Data(revenantBase64URL: text) else {
        throw corrupted(c.codingPath, "\(name) is not base64url")
    }
    return data
}

fileprivate func decodeBase64URLIfPresent(_ c: KeyedDecodingContainer<RevenantKey>, _ name: String) throws -> Data? {
    guard try c.decodeIfPresent(String.self, forKey: ckey(name)) != nil else {
        return nil
    }
    return try decodeBase64URL(c, name)
}

fileprivate func encodeBase64URL(_ c: inout KeyedEncodingContainer<RevenantKey>, _ name: String, _ data: Data) throws {
    try c.encode(data.revenantBase64URL(padded: false), forKey: ckey(name))
}

fileprivate func encodeBase64URLIfPresent(_ c: inout KeyedEncodingContainer<RevenantKey>, _ name: String, _ data: Data?) throws {
    if let data {
        try encodeBase64URL(&c, name, data)
    }
}

extension ASImportableEditableField {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        id = try decodeBase64URLIfPresent(c, "id")
        fieldType = try c.decode(FieldType.self, forKey: ckey("fieldType"))
        value = try c.decode(String.self, forKey: ckey("value"))
        label = try c.decodeIfPresent(String.self, forKey: ckey("label"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URLIfPresent(&c, "id", id)
        try c.encode(fieldType, forKey: ckey("fieldType"))
        try c.encode(value, forKey: ckey("value"))
        try c.encodeIfPresent(label, forKey: ckey("label"))
    }
}

extension ASImportableLinkedItem {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        item = try decodeBase64URL(c, "item")
        account = try decodeBase64URLIfPresent(c, "account")
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URL(&c, "item", item)
        try encodeBase64URLIfPresent(&c, "account", account)
    }
}

extension ASImportableCollection {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        id = try decodeBase64URL(c, "id")
        created = try c.decodeIfPresent(Date.self, forKey: ckey("creationAt"))
        lastModified = try c.decodeIfPresent(Date.self, forKey: ckey("modifiedAt"))
        title = try c.decode(String.self, forKey: ckey("title"))
        subtitle = try c.decodeIfPresent(String.self, forKey: ckey("subtitle"))
        items = try c.decode([ASImportableLinkedItem].self, forKey: ckey("items"))
        subcollections = try c.decodeIfPresent([ASImportableCollection].self, forKey: ckey("subcollections")) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URL(&c, "id", id)
        try c.encodeIfPresent(created, forKey: ckey("creationAt"))
        try c.encodeIfPresent(lastModified, forKey: ckey("modifiedAt"))
        try c.encode(title, forKey: ckey("title"))
        try c.encodeIfPresent(subtitle, forKey: ckey("subtitle"))
        try c.encode(items, forKey: ckey("items"))
        if !subcollections.isEmpty {
            try c.encode(subcollections, forKey: ckey("subcollections"))
        }
    }
}

extension ASImportableItem {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        id = try decodeBase64URL(c, "id")
        created = try c.decodeIfPresent(Date.self, forKey: ckey("creationAt"))
        lastModified = try c.decodeIfPresent(Date.self, forKey: ckey("modifiedAt"))
        title = try c.decode(String.self, forKey: ckey("title"))
        subtitle = try c.decodeIfPresent(String.self, forKey: ckey("subtitle"))
        favorite = try c.decodeIfPresent(Bool.self, forKey: ckey("favorite")) ?? false
        scope = try c.decodeIfPresent(ASImportableCredentialScope.self, forKey: ckey("scope"))
        tags = try c.decodeIfPresent([String].self, forKey: ckey("tags")) ?? []
        credentials = try c.decode([ASImportableCredential].self, forKey: ckey("credentials"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URL(&c, "id", id)
        try c.encode(created, forKey: ckey("creationAt"))
        try c.encode(lastModified, forKey: ckey("modifiedAt"))
        try c.encode(title, forKey: ckey("title"))
        try c.encodeIfPresent(subtitle, forKey: ckey("subtitle"))
        if favorite {
            try c.encode(favorite, forKey: ckey("favorite"))
        }
        try c.encodeIfPresent(scope, forKey: ckey("scope"))
        if !tags.isEmpty {
            try c.encode(tags, forKey: ckey("tags"))
        }
        try c.encode(credentials, forKey: ckey("credentials"))
    }
}

extension ASImportableCredentialScope {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        urls = try c.decode([URL].self, forKey: ckey("urls"))
        androidApps = try c.decodeIfPresent([ASImportableCredentialScope.AndroidAppID].self, forKey: ckey("androidApps")) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try c.encode(urls, forKey: ckey("urls"))
        if !androidApps.isEmpty {
            try c.encode(androidApps, forKey: ckey("androidApps"))
        }
    }
}

extension ASImportableCredentialScope.AndroidAppID {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        bundleID = try c.decode(String.self, forKey: ckey("bundleId"))
        certificate = try c.decodeIfPresent(ASImportableCredentialScope.AndroidAppCertificationFingerprint.self, forKey: ckey("certificate"))
        name = try c.decodeIfPresent(String.self, forKey: ckey("name"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try c.encode(bundleID, forKey: ckey("bundleId"))
        try c.encodeIfPresent(certificate, forKey: ckey("certificate"))
        try c.encodeIfPresent(name, forKey: ckey("name"))
    }
}

extension ASImportableCredentialScope.AndroidAppCertificationFingerprint {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        fingerprint = try decodeBase64URL(c, "fingerprint")
        hashAlgorithm = try c.decode(String.self, forKey: ckey("hashAlg"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URL(&c, "fingerprint", fingerprint)
        try c.encode(hashAlgorithm, forKey: ckey("hashAlg"))
    }
}

extension ASImportableAccount {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        id = try decodeBase64URL(c, "id")
        userName = try c.decode(String.self, forKey: ckey("username"))
        email = try c.decode(String.self, forKey: ckey("email"))
        fullName = try c.decodeIfPresent(String.self, forKey: ckey("fullName"))
        collections = try c.decode([ASImportableCollection].self, forKey: ckey("collections"))
        items = try c.decode([ASImportableItem].self, forKey: ckey("items"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try encodeBase64URL(&c, "id", id)
        try c.encode(userName, forKey: ckey("username"))
        try c.encode(email, forKey: ckey("email"))
        try c.encodeIfPresent(fullName, forKey: ckey("fullName"))
        try c.encode(collections, forKey: ckey("collections"))
        try c.encode(items, forKey: ckey("items"))
    }
}

extension ASExportedCredentialData {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        formatVersion = try c.decode(FormatVersion.self, forKey: ckey("version"))
        exporterRelyingPartyIdentifier = try c.decode(String.self, forKey: ckey("exporterRpId"))
        exporterDisplayName = try c.decode(String.self, forKey: ckey("exporterDisplayName"))
        timestamp = try c.decode(Date.self, forKey: ckey("timestamp"))
        accounts = try c.decode([ASImportableAccount].self, forKey: ckey("accounts"))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        try c.encode(formatVersion, forKey: ckey("version"))
        try c.encode(exporterRelyingPartyIdentifier, forKey: ckey("exporterRpId"))
        try c.encode(exporterDisplayName, forKey: ckey("exporterDisplayName"))
        try c.encode(timestamp, forKey: ckey("timestamp"))
        try c.encode(accounts, forKey: ckey("accounts"))
    }
}

extension ASImportableCredential.Address {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(streetAddress: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("streetAddress")),
                  postalCode: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("postalCode")),
                  city: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("city")),
                  territory: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("territory")),
                  country: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("country")),
                  telephone: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("tel")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(streetAddress, forKey: ckey("streetAddress"))
        try c.encodeIfPresent(postalCode, forKey: ckey("postalCode"))
        try c.encodeIfPresent(city, forKey: ckey("city"))
        try c.encodeIfPresent(territory, forKey: ckey("territory"))
        try c.encodeIfPresent(country, forKey: ckey("country"))
        try c.encodeIfPresent(telephone, forKey: ckey("tel"))
    }
}

extension ASImportableCredential.APIKey {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(key: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("key")),
                  userName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("username")),
                  keyType: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("keyType")),
                  url: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("url")),
                  validFrom: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("validFrom")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: RevenantKey("expiryDate")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(key, forKey: ckey("key"))
        try c.encodeIfPresent(userName, forKey: ckey("username"))
        try c.encodeIfPresent(keyType, forKey: ckey("keyType"))
        try c.encodeIfPresent(url, forKey: ckey("url"))
        try c.encodeIfPresent(validFrom, forKey: ckey("validFrom"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
    }
}

extension ASImportableCredential.BasicAuthentication {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(userName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("username")),
                  password: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("password")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(userName, forKey: ckey("username"))
        try c.encodeIfPresent(password, forKey: ckey("password"))
    }
}

extension ASImportableCredential.CreditCard {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(number: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("number")),
                  fullName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("fullName")),
                  cardType: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("cardType")),
                  verificationNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("verificationNumber")),
                  pin: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("pin")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("expiryDate")),
                  validFrom: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("validFrom")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(number, forKey: ckey("number"))
        try c.encodeIfPresent(fullName, forKey: ckey("fullName"))
        try c.encodeIfPresent(cardType, forKey: ckey("cardType"))
        try c.encodeIfPresent(verificationNumber, forKey: ckey("verificationNumber"))
        try c.encodeIfPresent(pin, forKey: ckey("pin"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
        try c.encodeIfPresent(validFrom, forKey: ckey("validFrom"))
    }
}

extension ASImportableCredential.CustomFields {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(id: try decodeBase64URLIfPresent(c, "id"),
                  label: try c.decodeIfPresent(String.self, forKey: ckey("label")),
                  fields: try c.decode([ASImportableEditableField].self, forKey: ckey("fields")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try encodeBase64URLIfPresent(&c, "id", id)
        try c.encodeIfPresent(label, forKey: ckey("label"))
        try c.encode(fields, forKey: ckey("fields"))
    }
}

extension ASImportableCredential.DriversLicense {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(fullName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("fullName")),
                  birthDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("birthDate")),
                  issueDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issueDate")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("expiryDate")),
                  issuingAuthority: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issuingAuthority")),
                  territory: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("territory")),
                  country: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("country")),
                  licenseNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("licenseNumber")),
                  licenseClass: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("licenseClass")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(fullName, forKey: ckey("fullName"))
        try c.encodeIfPresent(birthDate, forKey: ckey("birthDate"))
        try c.encodeIfPresent(issueDate, forKey: ckey("issueDate"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
        try c.encodeIfPresent(issuingAuthority, forKey: ckey("issuingAuthority"))
        try c.encodeIfPresent(territory, forKey: ckey("territory"))
        try c.encodeIfPresent(country, forKey: ckey("country"))
        try c.encodeIfPresent(licenseNumber, forKey: ckey("licenseNumber"))
        try c.encodeIfPresent(licenseClass, forKey: ckey("licenseClass"))
    }
}

extension ASImportableCredential.GeneratedPassword {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(password: try c.decode(String.self, forKey: ckey("password")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(password, forKey: ckey("password"))
    }
}

extension ASImportableCredential.IdentityDocument {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(issuingCountry: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issuingCountry")),
                  documentNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("documentNumber")),
                  identificationNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("identificationNumber")),
                  nationality: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("nationality")),
                  fullName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("fullName")),
                  birthDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("birthDate")),
                  birthPlace: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("birthPlace")),
                  sex: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("sex")),
                  issueDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issueDate")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("expiryDate")),
                  issuingAuthority: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issuingAuthority")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(issuingCountry, forKey: ckey("issuingCountry"))
        try c.encodeIfPresent(documentNumber, forKey: ckey("documentNumber"))
        try c.encodeIfPresent(identificationNumber, forKey: ckey("identificationNumber"))
        try c.encodeIfPresent(nationality, forKey: ckey("nationality"))
        try c.encodeIfPresent(fullName, forKey: ckey("fullName"))
        try c.encodeIfPresent(birthDate, forKey: ckey("birthDate"))
        try c.encodeIfPresent(birthPlace, forKey: ckey("birthPlace"))
        try c.encodeIfPresent(sex, forKey: ckey("sex"))
        try c.encodeIfPresent(issueDate, forKey: ckey("issueDate"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
        try c.encodeIfPresent(issuingAuthority, forKey: ckey("issuingAuthority"))
    }
}

extension ASImportableCredential.Note {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(content: try c.decode(ASImportableEditableField.self, forKey: ckey("content")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(content, forKey: ckey("content"))
    }
}

extension ASImportableCredential.ItemReference {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(reference: try c.decode(ASImportableLinkedItem.self, forKey: ckey("reference")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(reference, forKey: ckey("reference"))
    }
}

extension ASImportableCredential.Passkey {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(credentialID: try decodeBase64URL(c, "credentialId"),
                  relyingPartyIdentifier: try c.decode(String.self, forKey: ckey("rpId")),
                  userName: try c.decode(String.self, forKey: ckey("username")),
                  userDisplayName: try c.decode(String.self, forKey: ckey("userDisplayName")),
                  userHandle: try decodeBase64URL(c, "userHandle"),
                  key: try decodeBase64URL(c, "key"))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try encodeBase64URL(&c, "credentialId", credentialID)
        try c.encode(relyingPartyIdentifier, forKey: ckey("rpId"))
        try c.encode(userName, forKey: ckey("username"))
        try c.encode(userDisplayName, forKey: ckey("userDisplayName"))
        try encodeBase64URL(&c, "userHandle", userHandle)
        try encodeBase64URL(&c, "key", key)
    }
}

extension ASImportableCredential.Passport {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(issuingCountry: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issuingCountry")),
                  passportType: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("passportType")),
                  passportNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("passportNumber")),
                  nationalIdentificationNumber: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("nationalIdentificationNumber")),
                  nationality: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("nationality")),
                  fullName: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("fullName")),
                  birthDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("birthDate")),
                  birthPlace: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("birthPlace")),
                  sex: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("sex")),
                  issueDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issueDate")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("expiryDate")),
                  issuingAuthority: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("issuingAuthority")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(issuingCountry, forKey: ckey("issuingCountry"))
        try c.encodeIfPresent(passportType, forKey: ckey("passportType"))
        try c.encodeIfPresent(passportNumber, forKey: ckey("passportNumber"))
        try c.encodeIfPresent(nationalIdentificationNumber, forKey: ckey("nationalIdentificationNumber"))
        try c.encodeIfPresent(nationality, forKey: ckey("nationality"))
        try c.encodeIfPresent(fullName, forKey: ckey("fullName"))
        try c.encodeIfPresent(birthDate, forKey: ckey("birthDate"))
        try c.encodeIfPresent(birthPlace, forKey: ckey("birthPlace"))
        try c.encodeIfPresent(sex, forKey: ckey("sex"))
        try c.encodeIfPresent(issueDate, forKey: ckey("issueDate"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
        try c.encodeIfPresent(issuingAuthority, forKey: ckey("issuingAuthority"))
    }
}

extension ASImportableCredential.PersonName {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(title: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("title")),
                  given: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("given")),
                  givenInformal: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("givenInformal")),
                  given2: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("given2")),
                  surnamePrefix: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("surnamePrefix")),
                  surname: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("surname")),
                  surname2: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("surname2")),
                  credentials: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("credentials")),
                  generation: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("generation")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encodeIfPresent(title, forKey: ckey("title"))
        try c.encodeIfPresent(given, forKey: ckey("given"))
        try c.encodeIfPresent(givenInformal, forKey: ckey("givenInformal"))
        try c.encodeIfPresent(given2, forKey: ckey("given2"))
        try c.encodeIfPresent(surnamePrefix, forKey: ckey("surnamePrefix"))
        try c.encodeIfPresent(surname, forKey: ckey("surname"))
        try c.encodeIfPresent(surname2, forKey: ckey("surname2"))
        try c.encodeIfPresent(credentials, forKey: ckey("credentials"))
        try c.encodeIfPresent(generation, forKey: ckey("generation"))
    }
}

extension ASImportableCredential.SSHKey {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        let privateKeyText = try c.decode(String.self, forKey: ckey("privateKey"))
        guard let privateKey = Data(revenantBase64URL: privateKeyText) else {
            throw corrupted(c.codingPath, "privateKey is not base64url")
        }
        self.init(keyType: try c.decode(String.self, forKey: ckey("keyType")),
                  privateKey: privateKey,
                  keyComment: try c.decodeIfPresent(String.self, forKey: ckey("keyComment")),
                  creationDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("creationDate")),
                  expiryDate: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("expiryDate")),
                  keyGenerationSource: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("keyGenerationSource")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(keyType, forKey: ckey("keyType"))
        try c.encode(privateKey.revenantBase64URL(padded: true), forKey: ckey("privateKey"))
        try c.encodeIfPresent(keyComment, forKey: ckey("keyComment"))
        try c.encodeIfPresent(creationDate, forKey: ckey("creationDate"))
        try c.encodeIfPresent(expiryDate, forKey: ckey("expiryDate"))
        try c.encodeIfPresent(keyGenerationSource, forKey: ckey("keyGenerationSource"))
    }
}

extension ASImportableCredential.TOTP {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        let secretText = try c.decode(String.self, forKey: ckey("secret"))
        guard let secret = RevenantBase32.decode(secretText) else {
            throw corrupted(c.codingPath, "secret is not base32")
        }
        self.init(secret: secret,
                  period: try c.decode(UInt16.self, forKey: ckey("period")),
                  digits: try c.decode(UInt16.self, forKey: ckey("digits")),
                  userName: try c.decodeIfPresent(String.self, forKey: ckey("username")),
                  algorithm: try c.decode(Algorithm.self, forKey: ckey("algorithm")),
                  issuer: try c.decodeIfPresent(String.self, forKey: ckey("issuer")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(RevenantBase32.encode(secret), forKey: ckey("secret"))
        try c.encode(period, forKey: ckey("period"))
        try c.encode(digits, forKey: ckey("digits"))
        try c.encodeIfPresent(userName, forKey: ckey("username"))
        try c.encode(algorithm, forKey: ckey("algorithm"))
        try c.encodeIfPresent(issuer, forKey: ckey("issuer"))
    }
}

extension ASImportableCredential.WiFi {
    fileprivate init(fields c: KeyedDecodingContainer<RevenantKey>) throws {
        self.init(ssid: try c.decode(ASImportableEditableField.self, forKey: ckey("ssid")),
                  networkSecurityType: try c.decode(ASImportableEditableField.self, forKey: ckey("networkSecurityType")),
                  passphrase: try c.decodeIfPresent(ASImportableEditableField.self, forKey: ckey("passphrase")),
                  hidden: try c.decode(ASImportableEditableField.self, forKey: ckey("hidden")))
    }

    fileprivate func encodeFields(_ c: inout KeyedEncodingContainer<RevenantKey>) throws {
        try c.encode(ssid, forKey: ckey("ssid"))
        try c.encode(networkSecurityType, forKey: ckey("networkSecurityType"))
        try c.encodeIfPresent(passphrase, forKey: ckey("passphrase"))
        try c.encode(hidden, forKey: ckey("hidden"))
    }
}

extension ASImportableCredential {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RevenantKey.self)
        switch try c.decode(String.self, forKey: ckey("type")) {
        case "address": self = .address(try Address(fields: c))
        case "api-key": self = .apiKey(try APIKey(fields: c))
        case "basic-auth": self = .basicAuthentication(try BasicAuthentication(fields: c))
        case "credit-card": self = .creditCard(try CreditCard(fields: c))
        case "custom-fields": self = .customFields(try CustomFields(fields: c))
        case "drivers-license": self = .driversLicense(try DriversLicense(fields: c))
        case "generated-password": self = .generatedPassword(try GeneratedPassword(fields: c))
        case "identity-document": self = .identityDocument(try IdentityDocument(fields: c))
        case "item-reference": self = .itemReference(try ItemReference(fields: c))
        case "note": self = .note(try Note(fields: c))
        case "passkey": self = .passkey(try Passkey(fields: c))
        case "passport": self = .passport(try Passport(fields: c))
        case "person-name": self = .personName(try PersonName(fields: c))
        case "ssh-key": self = .sshKey(try SSHKey(fields: c))
        case "totp": self = .totp(try TOTP(fields: c))
        case "wifi": self = .wifi(try WiFi(fields: c))
        case let other:
            throw corrupted(c.codingPath, "unknown credential type \(other)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: RevenantKey.self)
        switch self {
        case .address(let value):
            try c.encode("address", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .apiKey(let value):
            try c.encode("api-key", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .basicAuthentication(let value):
            try c.encode("basic-auth", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .creditCard(let value):
            try c.encode("credit-card", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .customFields(let value):
            try c.encode("custom-fields", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .driversLicense(let value):
            try c.encode("drivers-license", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .generatedPassword(let value):
            try c.encode("generated-password", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .identityDocument(let value):
            try c.encode("identity-document", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .itemReference(let value):
            try c.encode("item-reference", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .note(let value):
            try c.encode("note", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .passkey(let value):
            try c.encode("passkey", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .passport(let value):
            try c.encode("passport", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .personName(let value):
            try c.encode("person-name", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .sshKey(let value):
            try c.encode("ssh-key", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .totp(let value):
            try c.encode("totp", forKey: ckey("type"))
            try value.encodeFields(&c)
        case .wifi(let value):
            try c.encode("wifi", forKey: ckey("type"))
            try value.encodeFields(&c)
        }
    }
}
