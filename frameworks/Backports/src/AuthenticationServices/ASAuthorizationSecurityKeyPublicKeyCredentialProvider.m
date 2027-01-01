#import "RevenantASHostNames.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import "Updater/RevenantASBridge/RevenantASBridge.h"

@implementation ASAuthorizationSecurityKeyPublicKeyCredentialProvider {
    NSString *_relyingPartyIdentifier;
}

- (instancetype)initWithRelyingPartyIdentifier:(NSString *)relyingPartyIdentifier
{
    self = [super init];
    if (self) {
        _relyingPartyIdentifier = [relyingPartyIdentifier copy];
    }
    return self;
}

- (NSString *)relyingPartyIdentifier
{
    return _relyingPartyIdentifier;
}

- (ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest *)createCredentialRegistrationRequestWithChallenge:(NSData *)challenge displayName:(NSString *)displayName name:(NSString *)name userID:(NSData *)userID
{
    return [ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest revenant_requestWithProvider:self relyingPartyIdentifier:_relyingPartyIdentifier challenge:challenge name:name userID:userID displayName:displayName];
}

- (ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest *)createCredentialAssertionRequestWithChallenge:(NSData *)challenge
{
    return [ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest revenant_requestWithProvider:self relyingPartyIdentifier:_relyingPartyIdentifier challenge:challenge];
}

- (ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest *)createCredentialRegistrationRequestWithClientData:(id)clientData displayName:(NSString *)displayName name:(NSString *)name userID:(NSData *)userID
{
    NSData *challenge = [clientData valueForKey:@"challenge"];
    ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest *request = [self createCredentialRegistrationRequestWithChallenge:challenge displayName:displayName name:name userID:userID];
    [request revenant_setClientData:clientData];
    return request;
}

- (ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest *)createCredentialAssertionRequestWithClientData:(id)clientData
{
    NSData *challenge = [clientData valueForKey:@"challenge"];
    ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest *request = [self createCredentialAssertionRequestWithChallenge:challenge];
    [request revenant_setClientData:clientData];
    return request;
}

@end
