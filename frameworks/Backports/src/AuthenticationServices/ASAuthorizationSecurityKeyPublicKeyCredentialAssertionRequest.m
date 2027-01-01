#import "RevenantASHostNames.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"
#import "Updater/RevenantASBridge/RevenantASBridge.h"

@implementation ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest {
    NSString *_relyingPartyIdentifier;
    NSData *_challenge;
    NSArray *_allowedCredentials;
    ASAuthorizationPublicKeyCredentialUserVerificationPreference _userVerificationPreference;
    NSString *_appID;
    id _clientData;
}

- (instancetype)revenant_initWithProvider:(id<ASAuthorizationProvider>)provider relyingPartyIdentifier:(NSString *)relyingPartyIdentifier challenge:(NSData *)challenge
{
    self = [super revenant_initWithProvider:provider];
    if (self) {
        [self revenant_markRequiresPasskeys];
        _relyingPartyIdentifier = [relyingPartyIdentifier copy];
        _challenge = [challenge copy];
        _allowedCredentials = @[];
        _userVerificationPreference = ASAuthorizationPublicKeyCredentialUserVerificationPreferencePreferred;
    }
    return self;
}

- (NSString *)relyingPartyIdentifier
{
    return _relyingPartyIdentifier;
}

- (void)setRelyingPartyIdentifier:(NSString *)relyingPartyIdentifier
{
    _relyingPartyIdentifier = [relyingPartyIdentifier copy];
}

- (NSData *)challenge
{
    return _challenge;
}

- (void)setChallenge:(NSData *)challenge
{
    _challenge = [challenge copy];
}

- (NSArray *)allowedCredentials
{
    return _allowedCredentials;
}

- (void)setAllowedCredentials:(NSArray *)allowedCredentials
{
    _allowedCredentials = [allowedCredentials copy];
}

- (ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    return _userVerificationPreference;
}

- (void)setUserVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    _userVerificationPreference = userVerificationPreference;
}

- (NSString *)appID
{
    return _appID;
}

- (void)setAppID:(NSString *)appID
{
    _appID = [appID copy];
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
    ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest *copy = [super copyWithZone:zone];
    copy->_relyingPartyIdentifier = _relyingPartyIdentifier;
    copy->_challenge = _challenge;
    copy->_allowedCredentials = _allowedCredentials;
    copy->_userVerificationPreference = _userVerificationPreference;
    copy->_appID = _appID;
    copy->_clientData = _clientData;
    return copy;
}

@end
