import Foundation
@_implementationOnly import RevenantASBridge

public protocol ASAuthorizationWebBrowserPlatformPublicKeyCredentialProvider {
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data, requestStyle: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.RequestStyle) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest
    func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest
}

extension ASAuthorizationPlatformPublicKeyCredentialProvider: ASAuthorizationWebBrowserPlatformPublicKeyCredentialProvider {
    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        let request = ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.revenant_request(with: self, challenge: clientData.challenge, name: name, userID: userID)
        RevenantAssociations.set(request, RevenantAssociations.platformRegistrationClientData, clientData)
        return request
    }

    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data, requestStyle: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.RequestStyle) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        let request = createCredentialRegistrationRequest(clientData: clientData, name: name, userID: userID)
        request.requestStyle = requestStyle
        return request
    }

    public func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest {
        let request = ASAuthorizationPlatformPublicKeyCredentialAssertionRequest.revenant_request(with: self, challenge: clientData.challenge)
        RevenantAssociations.set(request, RevenantAssociations.platformAssertionClientData, clientData)
        return request
    }
}

public protocol ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialProvider {
    func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, displayName: String, name: String, userID: Data) -> ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest
    func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest
}

extension ASAuthorizationSecurityKeyPublicKeyCredentialProvider: ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialProvider {
    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, displayName: String, name: String, userID: Data) -> ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest {
        let request = createCredentialRegistrationRequest(challenge: clientData.challenge, displayName: displayName, name: name, userID: userID)
        request.revenant_setClientData(RevenantBox(clientData))
        return request
    }

    public func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest {
        let request = createCredentialAssertionRequest(challenge: clientData.challenge)
        request.revenant_setClientData(RevenantBox(clientData))
        return request
    }
}

extension ASAuthorizationWebBrowserPublicKeyCredentialManager {
    public func platformCredentials(forRelyingParty relyingParty: String) async -> [ASAuthorizationWebBrowserPlatformPublicKeyCredential] {
        let found: [__ASAuthorizationWebBrowserPlatformPublicKeyCredential] = await withCheckedContinuation { continuation in
            __platformCredentialsForRelyingParty(relyingParty) { continuation.resume(returning: $0) }
        }
        return found.map {
            ASAuthorizationWebBrowserPlatformPublicKeyCredential(name: $0.name, customTitle: $0.customTitle ?? "", relyingParty: $0.relyingParty, credentialID: $0.credentialID, userHandle: $0.userHandle, providerName: $0.providerName)
        }
    }
}

extension ASAuthorizationWebBrowserPlatformPublicKeyCredentialRegistrationRequest {
    public var clientData: ASPublicKeyCredentialClientData? {
        RevenantAssociations.get(self as AnyObject, RevenantAssociations.platformRegistrationClientData, as: ASPublicKeyCredentialClientData.self)
    }
}

extension ASAuthorizationWebBrowserPlatformPublicKeyCredentialAssertionRequest {
    public var clientData: ASPublicKeyCredentialClientData? {
        RevenantAssociations.get(self as AnyObject, RevenantAssociations.platformAssertionClientData, as: ASPublicKeyCredentialClientData.self)
    }
}

extension ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialRegistrationRequest {
    public var clientData: ASPublicKeyCredentialClientData? {
        (((self as? ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest)?.revenant_clientData() as? RevenantBox)?.value as? ASPublicKeyCredentialClientData)
    }
}

extension ASAuthorizationWebBrowserSecurityKeyPublicKeyCredentialAssertionRequest {
    public var clientData: ASPublicKeyCredentialClientData? {
        (((self as? ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest)?.revenant_clientData() as? RevenantBox)?.value as? ASPublicKeyCredentialClientData)
    }
}

extension ASCredentialIdentityStore {
    public func credentialIdentities(forService serviceIdentifier: ASCredentialServiceIdentifier? = nil, credentialIdentityTypes: ASCredentialIdentityStore.IdentityTypes = []) async -> [any ASCredentialIdentity] {
        await withCheckedContinuation { continuation in
            __getCredentialIdentitiesForService(serviceIdentifier, credentialIdentityTypes: credentialIdentityTypes) { continuation.resume(returning: $0) }
        }
    }
}
