import Foundation

public final class ASCredentialDataManager {
    public init() {}

    public func save(password: ASPasswordCredential, for scope: ASAutoFillURLScope, title: String? = nil, anchor: ASPresentationAnchor) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }

    public func reportPublicKeyCredentialUpdate(relyingPartyIdentifier: String, userHandle: Data, newName: String) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }

    public func reportUnknownPublicKeyCredential(relyingPartyIdentifier: String, credentialID: Data) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }

    public func reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: String, userHandle: Data, acceptedCredentialIDs: [Data]) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }

    public func reportUnusedPasswordCredential(domain: String, userName: String) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }
}

public class ASCredentialExportManager {
    public struct ExportOptions: Codable, Equatable, Hashable {
        public let formatVersion: ASExportedCredentialData.FormatVersion

        public static func == (a: ExportOptions, b: ExportOptions) -> Bool {
            a.formatVersion == b.formatVersion
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(formatVersion)
        }

        public var hashValue: Int {
            var hasher = Hasher()
            hash(into: &hasher)
            return hasher.finalize()
        }
    }

    private init() {}

    public convenience init(presentationAnchor: ASPresentationAnchor) {
        self.init()
    }

    public func requestExport(for extensionBundleIdentifier: String? = nil) async throws -> ExportOptions {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }

    public func exportCredentials(_ credentialData: ASExportedCredentialData) async throws {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }
}

public class ASCredentialImportManager {
    public init() {}

    public func importCredentials(token: UUID) async throws -> ASExportedCredentialData {
        throw ASAuthorizationError(_nsError: NSError(domain: ASAuthorizationError.errorDomain, code: ASAuthorizationError.Code.failed.rawValue, userInfo: nil))
    }
}
