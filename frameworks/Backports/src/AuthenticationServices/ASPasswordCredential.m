#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"

@implementation ASPasswordCredential

@synthesize user = _user;
@synthesize password = _password;

- (instancetype)revenant_initWithUser:(NSString *)user password:(NSString *)password
{
    self = [super init];
    if (self) {
        _user = [user copy];
        _password = [password copy];
    }
    return self;
}

- (instancetype)initWithUser:(NSString *)user password:(NSString *)password
{
    return [self revenant_initWithUser:user password:password];
}

+ (instancetype)credentialWithUser:(NSString *)user password:(NSString *)password
{
    return [[ASPasswordCredential alloc] revenant_initWithUser:user password:password];
}

- (NSString *)user
{
    return [_user copy];
}

- (NSString *)password
{
    return [_password copy];
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self revenant_initWithUser:[coder decodeObjectOfClass:[NSString class] forKey:@"User"]
                              password:[coder decodeObjectOfClass:[NSString class] forKey:@"Password"]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_user forKey:@"User"];
    [coder encodeObject:_password forKey:@"Password"];
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] revenant_initWithUser:_user password:_password];
}

@end
