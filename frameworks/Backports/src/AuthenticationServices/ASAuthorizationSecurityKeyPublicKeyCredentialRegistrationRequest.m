#import "RevenantASHostNames.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"
#import "Updater/RevenantASBridge/RevenantASBridge.h"

@implementation ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest {
    NSString *_relyingPartyIdentifier;
    NSData *_challenge;
    NSString *_name;
    NSData *_userID;
    NSString *_displayName;
    NSArray *_excludedCredentials;
    ASAuthorizationPublicKeyCredentialResidentKeyPreference _residentKeyPreference;
    ASAuthorizationPublicKeyCredentialUserVerificationPreference _userVerificationPreference;
    ASAuthorizationPublicKeyCredentialAttestationKind _attestationPreference;
    id _clientData;
}

- (instancetype)revenant_initWithProvider:(id<ASAuthorizationProvider>)provider relyingPartyIdentifier:(NSString *)relyingPartyIdentifier challenge:(NSData *)challenge name:(NSString *)name userID:(NSData *)userID displayName:(NSString *)displayName
{
    self = [super revenant_initWithProvider:provider];
    if (self) {
        [self revenant_markRequiresPasskeys];
        _relyingPartyIdentifier = [relyingPartyIdentifier copy];
        _challenge = [challenge copy];
        _name = [name copy];
        _userID = [userID copy];
        _displayName = [displayName copy];
        _excludedCredentials = @[];
        _residentKeyPreference = ASAuthorizationPublicKeyCredentialResidentKeyPreferenceDiscouraged;
        _userVerificationPreference = ASAuthorizationPublicKeyCredentialUserVerificationPreferencePreferred;
        _attestationPreference = ASAuthorizationPublicKeyCredentialAttestationKindNone;
    }
    return self;
}

- (NSString *)relyingPartyIdentifier
{
    return _relyingPartyIdentifier;
}

- (NSData *)challenge
{
    return _challenge;
}

- (void)setChallenge:(NSData *)challenge
{
    _challenge = [challenge copy];
}

- (NSString *)name
{
    return _name;
}

- (void)setName:(NSString *)name
{
    _name = [name copy];
}

- (NSData *)userID
{
    return _userID;
}

- (void)setUserID:(NSData *)userID
{
    _userID = [userID copy];
}

- (NSString *)displayName
{
    return _displayName;
}

- (void)setDisplayName:(NSString *)displayName
{
    _displayName = [displayName copy];
}

- (NSArray *)excludedCredentials
{
    return _excludedCredentials;
}

- (void)setExcludedCredentials:(NSArray *)excludedCredentials
{
    _excludedCredentials = [excludedCredentials copy];
}

- (ASAuthorizationPublicKeyCredentialResidentKeyPreference)residentKeyPreference
{
    return _residentKeyPreference;
}

- (void)setResidentKeyPreference:(ASAuthorizationPublicKeyCredentialResidentKeyPreference)residentKeyPreference
{
    _residentKeyPreference = residentKeyPreference;
}

- (ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    return _userVerificationPreference;
}

- (void)setUserVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    _userVerificationPreference = userVerificationPreference;
}

- (ASAuthorizationPublicKeyCredentialAttestationKind)attestationPreference
{
    return _attestationPreference;
}

- (void)setAttestationPreference:(ASAuthorizationPublicKeyCredentialAttestationKind)attestationPreference
{
    _attestationPreference = attestationPreference;
}

- (ASPublicKeyCredentialClientData *)clientData
{
    return _clientData;
}

- (id)revenant_clientData
{
    return _clientData;
}

- (void)revenant_setClientData:(id)clientData
{
    _clientData = clientData;
}

- (id)copyWithZone:(NSZone *)zone
{
    ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest *copy = [super copyWithZone:zone];
    copy->_relyingPartyIdentifier = _relyingPartyIdentifier;
    copy->_challenge = _challenge;
    copy->_name = _name;
    copy->_userID = _userID;
    copy->_displayName = _displayName;
    copy->_excludedCredentials = _excludedCredentials;
    copy->_residentKeyPreference = _residentKeyPreference;
    copy->_userVerificationPreference = _userVerificationPreference;
    copy->_attestationPreference = _attestationPreference;
    copy->_clientData = _clientData;
    return copy;
}

@end
