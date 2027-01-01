#import <AuthenticationServices/AuthenticationServices.h>

@implementation ASPasskeyRegistrationCredential {
    NSString *_relyingParty;
    NSData *_clientDataHash;
    NSData *_credentialID;
    NSData *_attestationObject;
    id _extensionOutput;
}

- (instancetype)initWithRelyingParty:(NSString *)relyingParty clientDataHash:(NSData *)clientDataHash credentialID:(NSData *)credentialID attestationObject:(NSData *)attestationObject
{
    self = [super init];
    if (self) {
        _relyingParty = [relyingParty copy];
        _clientDataHash = [clientDataHash copy];
        _credentialID = [credentialID copy];
        _attestationObject = [attestationObject copy];
    }
    return self;
}

- (instancetype)initWithRelyingParty:(NSString *)relyingParty clientDataHash:(NSData *)clientDataHash credentialID:(NSData *)credentialID attestationObject:(NSData *)attestationObject extensionOutput:(ASPasskeyRegistrationCredentialExtensionOutput *)extensionOutput
{
    self = [self initWithRelyingParty:relyingParty clientDataHash:clientDataHash credentialID:credentialID attestationObject:attestationObject];
    if (self) {
        _extensionOutput = extensionOutput;
    }
    return self;
}

+ (instancetype)credentialWithRelyingParty:(NSString *)relyingParty clientDataHash:(NSData *)clientDataHash credentialID:(NSData *)credentialID attestationObject:(NSData *)attestationObject
{
    return [[self alloc] initWithRelyingParty:relyingParty clientDataHash:clientDataHash credentialID:credentialID attestationObject:attestationObject];
}

- (NSString *)relyingParty
{
    return _relyingParty;
}

- (NSData *)clientDataHash
{
    return _clientDataHash;
}

- (NSData *)credentialID
{
    return _credentialID;
}

- (NSData *)attestationObject
{
    return _attestationObject;
}

- (ASPasskeyRegistrationCredentialExtensionOutput *)extensionOutput
{
    return _extensionOutput;
}

- (void)setExtensionOutput:(ASPasskeyRegistrationCredentialExtensionOutput *)extensionOutput
{
    _extensionOutput = extensionOutput;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithRelyingParty:_relyingParty clientDataHash:_clientDataHash credentialID:_credentialID attestationObject:_attestationObject];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_relyingParty forKey:@"relyingParty"];
    [coder encodeObject:_clientDataHash forKey:@"clientDataHash"];
    [coder encodeObject:_credentialID forKey:@"credentialID"];
    [coder encodeObject:_attestationObject forKey:@"attestationObject"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithRelyingParty:[coder decodeObjectOfClass:[NSString class] forKey:@"relyingParty"]
                       clientDataHash:[coder decodeObjectOfClass:[NSData class] forKey:@"clientDataHash"]
                         credentialID:[coder decodeObjectOfClass:[NSData class] forKey:@"credentialID"]
                    attestationObject:[coder decodeObjectOfClass:[NSData class] forKey:@"attestationObject"]];
}

@end
