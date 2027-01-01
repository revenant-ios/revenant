#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"

@implementation ASPasskeyCredentialRequest {
    ASPasskeyCredentialIdentity *_credentialIdentity;
    NSData *_clientDataHash;
    ASAuthorizationPublicKeyCredentialUserVerificationPreference _userVerificationPreference;
    NSArray<NSNumber *> *_supportedAlgorithms;
    id _assertionExtensionInput;
    id _registrationExtensionInput;
}

- (instancetype)initWithCredentialIdentity:(ASPasskeyCredentialIdentity *)credentialIdentity clientDataHash:(NSData *)clientDataHash userVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference supportedAlgorithms:(NSArray<NSNumber *> *)supportedAlgorithms
{
    self = [super init];
    if (self) {
        _credentialIdentity = credentialIdentity;
        _clientDataHash = [clientDataHash copy];
        _userVerificationPreference = userVerificationPreference;
        _supportedAlgorithms = [supportedAlgorithms copy];
    }
    return self;
}

- (instancetype)initWithCredentialIdentity:(ASPasskeyCredentialIdentity *)credentialIdentity clientDataHash:(NSData *)clientDataHash userVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference supportedAlgorithms:(NSArray<NSNumber *> *)supportedAlgorithms assertionExtensionInput:(ASPasskeyAssertionCredentialExtensionInput *)assertionExtensionInput
{
    self = [self initWithCredentialIdentity:credentialIdentity clientDataHash:clientDataHash userVerificationPreference:userVerificationPreference supportedAlgorithms:supportedAlgorithms];
    if (self) {
        _assertionExtensionInput = assertionExtensionInput;
    }
    return self;
}

- (instancetype)initWithCredentialIdentity:(ASPasskeyCredentialIdentity *)credentialIdentity clientDataHash:(NSData *)clientDataHash userVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference supportedAlgorithms:(NSArray<NSNumber *> *)supportedAlgorithms registrationExtensionInput:(ASPasskeyRegistrationCredentialExtensionInput *)registrationExtensionInput
{
    self = [self initWithCredentialIdentity:credentialIdentity clientDataHash:clientDataHash userVerificationPreference:userVerificationPreference supportedAlgorithms:supportedAlgorithms];
    if (self) {
        _registrationExtensionInput = registrationExtensionInput;
    }
    return self;
}

+ (instancetype)requestWithCredentialIdentity:(ASPasskeyCredentialIdentity *)credentialIdentity clientDataHash:(NSData *)clientDataHash userVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference supportedAlgorithms:(NSArray<NSNumber *> *)supportedAlgorithms
{
    return [[self alloc] initWithCredentialIdentity:credentialIdentity clientDataHash:clientDataHash userVerificationPreference:userVerificationPreference supportedAlgorithms:supportedAlgorithms];
}

- (NSData *)clientDataHash
{
    return _clientDataHash;
}

- (ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    return _userVerificationPreference;
}

- (void)setUserVerificationPreference:(ASAuthorizationPublicKeyCredentialUserVerificationPreference)userVerificationPreference
{
    _userVerificationPreference = userVerificationPreference;
}

- (NSArray<NSNumber *> *)supportedAlgorithms
{
    return _supportedAlgorithms;
}

- (ASPasskeyAssertionCredentialExtensionInput *)assertionExtensionInput
{
    return _assertionExtensionInput;
}

- (ASPasskeyRegistrationCredentialExtensionInput *)registrationExtensionInput
{
    return _registrationExtensionInput;
}

- (ASCredentialRequestType)type
{
    return ASCredentialRequestTypePasskeyAssertion;
}

- (id<ASCredentialIdentity>)credentialIdentity
{
    return _credentialIdentity;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithCredentialIdentity:_credentialIdentity clientDataHash:_clientDataHash userVerificationPreference:_userVerificationPreference supportedAlgorithms:_supportedAlgorithms];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_credentialIdentity forKey:@"credentialIdentity"];
    [coder encodeObject:_clientDataHash forKey:@"clientDataHash"];
    [coder encodeObject:_userVerificationPreference forKey:@"userVerificationPreference"];
    [coder encodeObject:_supportedAlgorithms forKey:@"supportedAlgorithms"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    ASPasskeyCredentialIdentity *identity = [coder decodeObjectOfClass:[ASPasskeyCredentialIdentity class] forKey:@"credentialIdentity"];
    NSData *hash = [coder decodeObjectOfClass:[NSData class] forKey:@"clientDataHash"];
    NSArray *algorithms = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil] forKey:@"supportedAlgorithms"];
    return [self initWithCredentialIdentity:identity clientDataHash:hash userVerificationPreference:[coder decodeObjectOfClass:[NSString class] forKey:@"userVerificationPreference"] supportedAlgorithms:algorithms];
}

@end
