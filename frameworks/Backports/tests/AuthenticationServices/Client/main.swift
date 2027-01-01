import AuthenticationServices
import Foundation

let encoder: JSONEncoder = {
    let value = JSONEncoder()
    value.outputFormatting = [.sortedKeys]
    return value
}()

func text(_ data: Data) -> String {
    String(decoding: data, as: UTF8.self)
}

func show<T: Codable & Equatable>(_ label: String, _ value: T, _ type: T.Type) {
    do {
        let data = try encoder.encode(value)
        print(label, text(data))
        let back = try JSONDecoder().decode(T.self, from: data)
        print(label, "roundtrip", back == value)
        print(label, "reencode", try encoder.encode(back) == data)
        let fromText = try JSONDecoder().decode(T.self, from: Data(text(data).utf8))
        print(label, "fromText", fromText == value)
    } catch {
        print(label, "ERROR")
    }
}

func refuses<T: Decodable>(_ label: String, _ json: String, _ type: T.Type) {
    do {
        _ = try JSONDecoder().decode(T.self, from: Data(json.utf8))
        print(label, "decoded")
    } catch {
        print(label, "refused")
    }
}

func decodes<T: Codable>(_ label: String, _ json: String, _ type: T.Type) {
    do {
        let value = try JSONDecoder().decode(T.self, from: Data(json.utf8))
        print(label, "decoded", text(try encoder.encode(value)))
    } catch {
        print(label, "refused")
    }
}

let when = Date(timeIntervalSince1970: 1_700_000_000)
let fingerprint = ASImportableCredentialScope.AndroidAppCertificationFingerprint(fingerprint: Data([1, 2, 3]), hashAlgorithm: "SHA-256")
let androidApp = ASImportableCredentialScope.AndroidAppID(bundleID: "com.example.app", certificate: fingerprint, name: "Example")
let androidBare = ASImportableCredentialScope.AndroidAppID(bundleID: "com.example.b", certificate: nil, name: nil)
let scope = ASImportableCredentialScope(urls: [URL(string: "https://example.com/login")!], androidApps: [androidApp, androidBare])

func field(_ type: ASImportableEditableField.FieldType, _ value: String, _ number: UInt8, _ label: String? = nil) -> ASImportableEditableField {
    ASImportableEditableField(id: Data([number]), fieldType: type, value: value, label: label)
}

let fullCredentials: [ASImportableCredential] = [
    .address(.init(streetAddress: field(.string, "1 Main", 1), postalCode: field(.string, "12345", 2), city: field(.string, "Town", 3), territory: field(.string, "CA", 4), country: field(.countryCode, "US", 5), telephone: field(.string, "555", 6))),
    .apiKey(.init(key: field(.concealedString, "k", 7), userName: field(.string, "u", 8), keyType: field(.string, "t", 9), url: field(.string, "https://x", 10), validFrom: field(.date, "2024-01", 11), expiryDate: field(.date, "2025-01", 12))),
    .basicAuthentication(.init(userName: field(.string, "bob", 13), password: field(.concealedString, "pw", 14))),
    .basicAuthentication(.init()),
    .creditCard(.init(number: field(.number, "4111", 15), fullName: field(.string, "Ann", 16), cardType: field(.string, "visa", 17), verificationNumber: field(.number, "123", 18), pin: field(.number, "0000", 19), expiryDate: field(.yearMonth, "2030-12", 20), validFrom: field(.boolean, "true", 21))),
    .customFields(.init(id: Data([22]), label: "Extra", fields: [field(.email, "a@b.c", 23), field(.wifiNetworkSecurityType, "WPA2", 24)])),
    .customFields(.init(fields: [])),
    .driversLicense(.init(fullName: field(.string, "Ann", 25), birthDate: field(.date, "1990", 26), issueDate: field(.date, "2010", 27), expiryDate: field(.date, "2030", 28), issuingAuthority: field(.string, "DMV", 29), territory: field(.string, "CA", 30), country: field(.countryCode, "DE", 31), licenseNumber: field(.string, "L1", 32), licenseClass: field(.subdivisionCode, "B", 33))),
    .generatedPassword(.init(password: "s3cret")),
    .identityDocument(.init(issuingCountry: field(.countryCode, "DE", 34), documentNumber: field(.string, "D1", 35), identificationNumber: field(.string, "I1", 36), nationality: field(.countryCode, "DE", 37), fullName: field(.string, "Ann", 38), birthDate: field(.date, "1990", 39), birthPlace: field(.string, "Berlin", 40), sex: field(.string, "F", 41), issueDate: field(.date, "2010", 42), expiryDate: field(.date, "2030", 43), issuingAuthority: field(.string, "Office", 44))),
    .identityDocument(.init(issuingCountry: nil, documentNumber: nil, identificationNumber: nil, nationality: nil, fullName: nil, birthDate: nil, birthPlace: nil, sex: nil, issueDate: nil, expiryDate: nil, issuingAuthority: nil)),
    .note(.init(content: field(.string, "note", 45))),
    .itemReference(.init(reference: ASImportableLinkedItem(item: Data([46]), account: Data([47])))),
    .passkey(.init(credentialID: Data([48]), relyingPartyIdentifier: "example.com", userName: "u", userDisplayName: "U", userHandle: Data([49]), key: Data([50]))),
    .passport(.init(issuingCountry: field(.countryCode, "DE", 51), passportType: field(.string, "P", 52), passportNumber: field(.string, "P1", 53), nationalIdentificationNumber: field(.string, "N", 54), nationality: field(.countryCode, "DE", 55), fullName: field(.string, "Ann", 56), birthDate: field(.date, "1990", 57), birthPlace: field(.string, "Berlin", 58), sex: field(.string, "F", 59), issueDate: field(.date, "2010", 60), expiryDate: field(.date, "2030", 61), issuingAuthority: field(.string, "Office", 62))),
    .personName(.init(title: field(.string, "Dr", 63), given: field(.string, "Given", 64), givenInformal: field(.string, "G", 65), given2: field(.string, "G2", 66), surnamePrefix: field(.string, "von", 67), surname: field(.string, "Sur", 68), surname2: field(.string, "S2", 69), credentials: field(.string, "PhD", 70), generation: field(.string, "Jr", 71))),
    .personName(.init(title: nil, given: field(.string, "Given", 72), givenInformal: nil, given2: nil, surnamePrefix: nil, surname: field(.string, "Sur", 73), surname2: nil, credentials: nil, generation: nil)),
    .sshKey(.init(keyType: "ed25519", privateKey: Data([29]), keyComment: "c", creationDate: field(.date, "2024", 78), expiryDate: field(.date, "2030", 79), keyGenerationSource: field(.string, "gen", 80))),
    .sshKey(.init(keyType: "ed25519", privateKey: Data([0xfb, 0xff]), keyComment: nil, creationDate: nil, expiryDate: nil, keyGenerationSource: nil)),
    .totp(.init(secret: Data([30]), period: 30, digits: 6, userName: "me", algorithm: .sha256, issuer: "Issuer")),
    .totp(.init(secret: Data([0xfb, 0xff, 0x00, 0x11]), period: 60, digits: 8, userName: nil, algorithm: .sha1)),
    .totp(.init(secret: Data([31]), period: 30, digits: 6, userName: nil, algorithm: .sha512)),
    .wifi(.init(ssid: field(.string, "net", 74), networkSecurityType: field(.wifiNetworkSecurityType, "WPA", 75), passphrase: field(.string, "pass", 76), hidden: field(.boolean, "false", 77))),
]

let credentials: [ASImportableCredential] = [
    .address(.init(streetAddress: field(.string, "1 Main", 1), postalCode: nil, city: field(.string, "Town", 2), territory: nil, country: field(.countryCode, "US", 3), telephone: nil)),
    .apiKey(.init(key: field(.concealedString, "k", 4), userName: nil, keyType: field(.string, "t", 5), url: field(.string, "u", 6), validFrom: field(.date, "2024-01", 7), expiryDate: nil)),
    .basicAuthentication(.init(userName: field(.string, "bob", 8), password: field(.concealedString, "pw", 9))),
    .creditCard(.init(number: field(.number, "4111", 10), fullName: nil, cardType: nil, verificationNumber: field(.number, "123", 11), pin: nil, expiryDate: field(.yearMonth, "2030-12", 12), validFrom: field(.boolean, "true", 13))),
    .customFields(.init(id: Data([14]), label: "Extra", fields: [field(.email, "a@b.c", 15), field(.wifiNetworkSecurityType, "WPA2", 16)])),
    .driversLicense(.init(fullName: field(.string, "Ann", 17), birthDate: nil, issueDate: nil, expiryDate: nil, issuingAuthority: nil, territory: nil, country: field(.countryCode, "DE", 18), licenseNumber: nil, licenseClass: field(.subdivisionCode, "B", 19))),
    .generatedPassword(.init(password: "s3cret")),
    .note(.init(content: field(.string, "note", 20))),
    .itemReference(.init(reference: ASImportableLinkedItem(item: Data([21]), account: Data([22])))),
    .passport(.init(issuingCountry: nil, passportType: nil, passportNumber: field(.string, "P1", 26), nationalIdentificationNumber: nil, nationality: nil, fullName: nil, birthDate: nil, birthPlace: nil, sex: nil, issueDate: nil, expiryDate: nil, issuingAuthority: nil)),
    .sshKey(.init(keyType: "ed25519", privateKey: Data([29]), keyComment: "c", creationDate: nil, expiryDate: nil, keyGenerationSource: nil)),
    .totp(.init(secret: Data([30]), period: 30, digits: 6, userName: "me", algorithm: .sha256, issuer: "Issuer")),
    .wifi(.init(ssid: field(.string, "net", 32), networkSecurityType: field(.wifiNetworkSecurityType, "WPA", 33), passphrase: nil, hidden: field(.boolean, "false", 34))),
]

let items: [ASImportableItem] = [
    ASImportableItem(id: Data([40]), title: "T1", subtitle: "S", favorite: true, scope: scope, credentials: credentials, tags: ["a", "b"]),
    ASImportableItem(id: Data([41]), created: when, lastModified: when, title: "T2", credentials: [], tags: []),
    ASImportableItem(id: Data([42]), title: "T3", subtitle: nil, favorite: false, scope: nil, credentials: fullCredentials, tags: []),
]

let collection = ASImportableCollection(id: Data([50]), created: when, lastModified: nil, title: "Col", subtitle: "sub", items: [ASImportableLinkedItem(item: Data([40]))], subcollections: [ASImportableCollection(id: Data([51]), created: nil, lastModified: when, title: "Sub", items: [])])
let account = ASImportableAccount(id: Data([60]), userName: "user", email: "user@example.com", fullName: "User Name", collections: [collection], items: items)
let account2 = ASImportableAccount(id: Data([61]), userName: "u2", email: "e@x", collections: [], items: [])

show("scope", ASAutoFillURLScope(host: "example.com", port: 8443, path: "/login"), ASAutoFillURLScope.self)
show("scope-http", ASAutoFillURLScope(scheme: .http, host: "h.test"), ASAutoFillURLScope.self)
show("contactRequest-phone", ASContactIdentifierRequest.phoneNumber, ASContactIdentifierRequest.self)
show("contactRequest-email", ASContactIdentifierRequest.email, ASContactIdentifierRequest.self)
show("formatVersion", ASExportedCredentialData.FormatVersion.v1, ASExportedCredentialData.FormatVersion.self)
let exported = ASExportedCredentialData(accounts: [account, account2], formatVersion: .v1, exporterRelyingPartyIdentifier: "example.com", exporterDisplayName: "Exporter", timestamp: when)
show("exported", exported, ASExportedCredentialData.self)
show("account", account, ASImportableAccount.self)
show("account2", account2, ASImportableAccount.self)
show("collection", collection, ASImportableCollection.self)
show("linked", ASImportableLinkedItem(item: Data([1]), account: nil), ASImportableLinkedItem.self)
show("linked-full", ASImportableLinkedItem(item: Data([0xfb, 0xff]), account: Data([0xfb, 0xff, 0xbf])), ASImportableLinkedItem.self)
for (index, item) in items.enumerated() {
    show("item\(index)", item, ASImportableItem.self)
}
show("scope-value", scope, ASImportableCredentialScope.self)
show("app", androidApp, ASImportableCredentialScope.AndroidAppID.self)
show("fingerprint", fingerprint, ASImportableCredentialScope.AndroidAppCertificationFingerprint.self)
for (index, credential) in fullCredentials.enumerated() {
    show("full-\(index)", credential, ASImportableCredential.self)
}
for (index, credential) in credentials.enumerated() {
    show("credential-\(index)", credential, ASImportableCredential.self)
}
let types: [ASImportableEditableField.FieldType] = [.string, .concealedString, .email, .number, .boolean, .date, .yearMonth, .wifiNetworkSecurityType, .countryCode, .subdivisionCode]
for type in types {
    show("fieldtype-\(type.rawValue)", type, ASImportableEditableField.FieldType.self)
}
show("field", field(.email, "x@y", 70, "lab"), ASImportableEditableField.self)
show("field-bare", field(.string, "v", 71), ASImportableEditableField.self)
show("algorithm", ASImportableCredential.TOTP.Algorithm.sha512, ASImportableCredential.TOTP.Algorithm.self)

refuses("unknown-credential-type", #"{"type":"not-a-type"}"#, ASImportableCredential.self)
refuses("credential-without-type", #"{"note":{"content":{"fieldType":"string","value":"x"}}}"#, ASImportableCredential.self)
decodes("minimal-address", #"{"type":"address"}"#, ASImportableCredential.self)
decodes("minimal-item", #"{"id":"AQ","title":"t","credentials":[]}"#, ASImportableItem.self)
decodes("item-without-credentials", #"{"id":"AQ","title":"t"}"#, ASImportableItem.self)
decodes("field-base64-padded", #"{"fieldType":"string","id":"AQ==","value":"v"}"#, ASImportableEditableField.self)
decodes("field-unknown-type", #"{"fieldType":"not-a-field","value":"v"}"#, ASImportableEditableField.self)
refuses("exported-unknown-version", #"{"accounts":[],"exporterDisplayName":"e","exporterRpId":"r","version":{"major":9,"minor":0},"timestamp":0}"#, ASExportedCredentialData.self)
decodes("totp-missing-optional", #"{"type":"totp","secret":"DY======","period":30,"digits":6,"algorithm":"sha1"}"#, ASImportableCredential.self)

#if os(iOS)
func passkeyRequests() {
    let clientData = ASPublicKeyCredentialClientData(challenge: Data([1, 2]), origin: "https://example.com")
    let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
    let registration = provider.createCredentialRegistrationRequest(clientData: clientData, name: "user", userID: Data([3]))
    registration.largeBlob = ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput.supportPreferred
    registration.prf = ASAuthorizationPublicKeyCredentialPRFRegistrationInput.checkForSupport
    let assertion = provider.createCredentialAssertionRequest(clientData: clientData)
    assertion.largeBlob = ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput.read
    let identity = ASPasskeyCredentialIdentity(relyingPartyIdentifier: "example.com", userName: "user", credentialID: Data([4]), userHandle: Data([5]), recordIdentifier: nil)
    let request = ASPasskeyCredentialRequest(credentialIdentity: identity, clientDataHash: Data([6]), userVerificationPreference: .preferred, supportedAlgorithms: [ASCOSEAlgorithmIdentifier.ES256], extensionInput: ASPasskeyAssertionCredentialExtensionInput(largeBlob: .read))
    print(request.supportedAlgorithms.count, request.extensionInput)
    _ = ASPasskeyRegistrationCredential(relyingParty: "example.com", clientDataHash: Data([7]), credentialID: Data([8]), attestationObject: Data([9]), extensionOutput: nil)
    _ = ASPasskeyAssertionCredential(userHandle: Data([5]), relyingParty: "example.com", signature: Data([10]), clientDataHash: Data([6]), authenticatorData: Data([11]), credentialID: Data([4]), extensionOutput: nil)
    let inputs = ASAuthorizationPublicKeyCredentialPRFAssertionInput.inputValues(.saltInput1(Data([12])))
    print(inputs.inputValues?.saltInput1.count ?? 0)
}

func accountAndSecurityKeyRequests() async {
    let accountCreation = ASAuthorizationAccountCreationProvider()
    let accountRequest = accountCreation.createPlatformPublicKeyCredentialRegistrationRequest(acceptedContactIdentifiers: [.email], shouldRequestName: true, relyingPartyIdentifier: "example.com", challenge: Data([1]), userID: Data([2]))
    print(accountRequest.shouldRequestName, accountRequest.relyingPartyIdentifier)
    let securityKey = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
    let clientData = ASPublicKeyCredentialClientData(challenge: Data([3]), origin: "https://example.com")
    _ = securityKey.createCredentialRegistrationRequest(clientData: clientData, displayName: "D", name: "N", userID: Data([4]))
    _ = securityKey.createCredentialAssertionRequest(clientData: clientData)
    let manager = ASAuthorizationWebBrowserPublicKeyCredentialManager()
    print(await manager.platformCredentials(forRelyingParty: "example.com").count)
    let store = ASCredentialIdentityStore.shared
    print(await store.credentialIdentities(forService: nil).count)
}
#endif
