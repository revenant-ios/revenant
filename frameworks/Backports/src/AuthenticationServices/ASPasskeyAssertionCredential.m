#import <AuthenticationServices/AuthenticationServices.h>

@implementation ASPasskeyAssertionCredential {
    NSData *_userHandle;
    NSString *_relyingParty;
    NSData *_signature;
    NSData *_clientDataHash;
    NSData *_authenticatorData;
    NSData *_credentialID;
    id _extensionOutput;
}

- (instancetype)initWithUserHandle:(NSData *)userHandle relyingParty:(NSString *)relyingParty signature:(NSData *)signature clientDataHash:(NSData *)clientDataHash authenticatorData:(NSData *)authenticatorData credentialID:(NSData *)credentialID
{
    self = [super init];
    if (self) {
        _userHandle = [userHandle copy];
        _relyingParty = [relyingParty copy];
        _signature = [signature copy];
        _clientDataHash = [clientDataHash copy];
        _authenticatorData = [authenticatorData copy];
        _credentialID = [credentialID copy];
    }
    return self;
}

- (instancetype)initWithUserHandle:(NSData *)userHandle relyingParty:(NSString *)relyingParty signature:(NSData *)signature clientDataHash:(NSData *)clientDataHash authenticatorData:(NSData *)authenticatorData credentialID:(NSData *)credentialID extensionOutput:(ASPasskeyAssertionCredentialExtensionOutput *)extensionOutput
{
    self = [self initWithUserHandle:userHandle relyingParty:relyingParty signature:signature clientDataHash:clientDataHash authenticatorData:authenticatorData credentialID:credentialID];
    if (self) {
        _extensionOutput = extensionOutput;
    }
    return self;
}

+ (instancetype)credentialWithUserHandle:(NSData *)userHandle relyingParty:(NSString *)relyingParty signature:(NSData *)signature clientDataHash:(NSData *)clientDataHash authenticatorData:(NSData *)authenticatorData credentialID:(NSData *)credentialID
{
    return [[self alloc] initWithUserHandle:userHandle relyingParty:relyingParty signature:signature clientDataHash:clientDataHash authenticatorData:authenticatorData credentialID:credentialID];
}

- (NSData *)userHandle
{
    return _userHandle;
}

- (NSString *)relyingParty
{
    return _relyingParty;
}

- (NSData *)signature
{
    return _signature;
}

- (NSData *)clientDataHash
{
    return _clientDataHash;
}

- (NSData *)authenticatorData
{
    return _authenticatorData;
}

- (NSData *)credentialID
{
    return _credentialID;
}

- (ASPasskeyAssertionCredentialExtensionOutput *)extensionOutput
{
    return _extensionOutput;
}

- (void)setExtensionOutput:(ASPasskeyAssertionCredentialExtensionOutput *)extensionOutput
{
    _extensionOutput = extensionOutput;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithUserHandle:_userHandle relyingParty:_relyingParty signature:_signature clientDataHash:_clientDataHash authenticatorData:_authenticatorData credentialID:_credentialID];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_userHandle forKey:@"userHandle"];
    [coder encodeObject:_relyingParty forKey:@"relyingParty"];
    [coder encodeObject:_signature forKey:@"signature"];
    [coder encodeObject:_clientDataHash forKey:@"clientDataHash"];
    [coder encodeObject:_authenticatorData forKey:@"authenticatorData"];
    [coder encodeObject:_credentialID forKey:@"credentialID"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithUserHandle:[coder decodeObjectOfClass:[NSData class] forKey:@"userHandle"]
                       relyingParty:[coder decodeObjectOfClass:[NSString class] forKey:@"relyingParty"]
                          signature:[coder decodeObjectOfClass:[NSData class] forKey:@"signature"]
                     clientDataHash:[coder decodeObjectOfClass:[NSData class] forKey:@"clientDataHash"]
                  authenticatorData:[coder decodeObjectOfClass:[NSData class] forKey:@"authenticatorData"]
                       credentialID:[coder decodeObjectOfClass:[NSData class] forKey:@"credentialID"]];
}

@end
