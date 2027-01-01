#import "RevenantASHostNames.h"
#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASConstruction.h"

static NSString *const ASRevenantProviderCodingKey = @"org.revenant.authservices.provider";

@implementation ASAuthorizationRequest {
    BOOL _requiresPasskeys;
}

@synthesize provider = _provider;

- (instancetype)revenant_initWithProvider:(id<ASAuthorizationProvider>)provider
{
    self = [super init];
    if (self)
        _provider = provider;
    return self;
}

- (instancetype)initWithProvider:(id<ASAuthorizationProvider>)provider
{
    return [self revenant_initWithProvider:provider];
}

- (void)revenant_markRequiresPasskeys
{
    _requiresPasskeys = YES;
}

- (BOOL)revenant_requiresPasskeys
{
    return _requiresPasskeys;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        id provider = nil;
        if ([coder respondsToSelector:@selector(decodeObjectForKey:)]) {
            id decoded = [coder decodeObjectOfClass:[NSObject class] forKey:ASRevenantProviderCodingKey];
            if (decoded)
                provider = decoded;
        }
        _provider = provider;
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    if (_provider && [coder respondsToSelector:@selector(encodeObject:forKey:)])
        [coder encodeObject:_provider forKey:ASRevenantProviderCodingKey];
}

- (id<ASAuthorizationProvider>)provider
{
    return _provider;
}

+ (BOOL)supportsSecureCoding
{
    return NO;
}

#pragma mark - NSCopying

- (id)copyWithZone:(NSZone *)zone
{
    ASAuthorizationRequest *copy = [[[self class] allocWithZone:zone] revenant_initWithProvider:_provider];
    copy->_requiresPasskeys = _requiresPasskeys;
    return copy;
}

@end
