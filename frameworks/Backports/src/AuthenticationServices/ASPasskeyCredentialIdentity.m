#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"

@implementation ASPasskeyCredentialIdentity {
    NSString *_relyingPartyIdentifier;
    NSString *_userName;
    NSData *_credentialID;
    NSData *_userHandle;
    NSString *_recordIdentifier;
}

@synthesize rank = _rank;

- (instancetype)initWithRelyingPartyIdentifier:(NSString *)relyingPartyIdentifier userName:(NSString *)userName credentialID:(NSData *)credentialID userHandle:(NSData *)userHandle recordIdentifier:(NSString *)recordIdentifier
{
    self = [super init];
    if (self) {
        _relyingPartyIdentifier = [relyingPartyIdentifier copy];
        _userName = [userName copy];
        _credentialID = [credentialID copy];
        _userHandle = [userHandle copy];
        _recordIdentifier = [recordIdentifier copy];
    }
    return self;
}

+ (instancetype)identityWithRelyingPartyIdentifier:(NSString *)relyingPartyIdentifier userName:(NSString *)userName credentialID:(NSData *)credentialID userHandle:(NSData *)userHandle recordIdentifier:(NSString *)recordIdentifier
{
    return [[self alloc] initWithRelyingPartyIdentifier:relyingPartyIdentifier userName:userName credentialID:credentialID userHandle:userHandle recordIdentifier:recordIdentifier];
}

- (NSString *)relyingPartyIdentifier
{
    return _relyingPartyIdentifier;
}

- (NSString *)userName
{
    return _userName;
}

- (NSData *)credentialID
{
    return _credentialID;
}

- (NSData *)userHandle
{
    return _userHandle;
}

- (NSString *)recordIdentifier
{
    return _recordIdentifier;
}

- (ASCredentialServiceIdentifier *)serviceIdentifier
{
    return [[ASCredentialServiceIdentifier alloc] initWithIdentifier:_relyingPartyIdentifier type:ASCredentialServiceIdentifierTypeDomain];
}

- (NSString *)user
{
    return _userName;
}

- (id)copyWithZone:(NSZone *)zone
{
    ASPasskeyCredentialIdentity *copy = [[[self class] allocWithZone:zone] initWithRelyingPartyIdentifier:_relyingPartyIdentifier userName:_userName credentialID:_credentialID userHandle:_userHandle recordIdentifier:_recordIdentifier];
    copy.rank = _rank;
    return copy;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_relyingPartyIdentifier forKey:@"relyingPartyIdentifier"];
    [coder encodeObject:_userName forKey:@"userName"];
    [coder encodeObject:_credentialID forKey:@"credentialID"];
    [coder encodeObject:_userHandle forKey:@"userHandle"];
    [coder encodeObject:_recordIdentifier forKey:@"recordIdentifier"];
    [coder encodeInteger:_rank forKey:@"rank"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSString *relyingPartyIdentifier = [coder decodeObjectOfClass:[NSString class] forKey:@"relyingPartyIdentifier"];
    NSString *userName = [coder decodeObjectOfClass:[NSString class] forKey:@"userName"];
    NSData *credentialID = [coder decodeObjectOfClass:[NSData class] forKey:@"credentialID"];
    NSData *userHandle = [coder decodeObjectOfClass:[NSData class] forKey:@"userHandle"];
    NSString *recordIdentifier = [coder decodeObjectOfClass:[NSString class] forKey:@"recordIdentifier"];
    self = [self initWithRelyingPartyIdentifier:relyingPartyIdentifier userName:userName credentialID:credentialID userHandle:userHandle recordIdentifier:recordIdentifier];
    if (self) {
        _rank = [coder decodeIntegerForKey:@"rank"];
    }
    return self;
}

@end
