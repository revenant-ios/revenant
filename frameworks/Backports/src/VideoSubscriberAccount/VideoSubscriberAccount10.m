#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <VideoSubscriberAccount/VideoSubscriberAccount.h>

static NSString *const RevenantVSInitUnavailable = @"The init initializer is not available.";

VSAccountProviderAuthenticationScheme const BACKPORT_IMPL(VSAccountProviderAuthenticationSchemeSAML) = @"SAML";

@interface VSAccountMetadataRequest () <NSCopying>
@end

@implementation VSAccountMetadataRequest

@synthesize channelIdentifier = _channelIdentifier;
@synthesize supportedAccountProviderIdentifiers = _supportedAccountProviderIdentifiers;
@synthesize featuredAccountProviderIdentifiers = _featuredAccountProviderIdentifiers;
@synthesize verificationToken = _verificationToken;
@synthesize includeAccountProviderIdentifier = _includeAccountProviderIdentifier;
@synthesize includeAuthenticationExpirationDate = _includeAuthenticationExpirationDate;
@synthesize localizedVideoTitle = _localizedVideoTitle;
@synthesize interruptionAllowed = _interruptionAllowed;
@synthesize forceAuthentication = _forceAuthentication;
@synthesize attributeNames = _attributeNames;
@synthesize supportedAuthenticationSchemes = _supportedAuthenticationSchemes;
@synthesize accountProviderAuthenticationToken = _accountProviderAuthenticationToken;
@synthesize applicationAccountProviders = _applicationAccountProviders;

- (instancetype)init
{
    if ((self = [super init])) {
        _supportedAccountProviderIdentifiers = @[];
        _featuredAccountProviderIdentifiers = @[];
        _attributeNames = @[];
        _supportedAuthenticationSchemes = @[BACKPORT_IMPL(VSAccountProviderAuthenticationSchemeSAML)];
        _applicationAccountProviders = @[];
    }
    return self;
}

- (BOOL)isInterruptionAllowed
{
    return _interruptionAllowed;
}

- (id)copyWithZone:(NSZone *)zone
{
    VSAccountMetadataRequest *copy = [[[self class] allocWithZone:zone] init];
    copy->_channelIdentifier = [_channelIdentifier copy];
    copy->_supportedAccountProviderIdentifiers = [_supportedAccountProviderIdentifiers copy];
    copy->_featuredAccountProviderIdentifiers = [_featuredAccountProviderIdentifiers copy];
    copy->_verificationToken = [_verificationToken copy];
    copy->_includeAccountProviderIdentifier = _includeAccountProviderIdentifier;
    copy->_includeAuthenticationExpirationDate = _includeAuthenticationExpirationDate;
    copy->_localizedVideoTitle = [_localizedVideoTitle copy];
    copy->_interruptionAllowed = _interruptionAllowed;
    copy->_forceAuthentication = _forceAuthentication;
    copy->_attributeNames = [_attributeNames copy];
    copy->_supportedAuthenticationSchemes = [_supportedAuthenticationSchemes copy];
    copy->_accountProviderAuthenticationToken = [_accountProviderAuthenticationToken copy];
    copy->_applicationAccountProviders = [_applicationAccountProviders copy];
    return copy;
}

@end

@implementation VSAccountProviderResponse

@synthesize authenticationScheme = _authenticationScheme;
@synthesize status = _status;
@synthesize body = _body;

- (instancetype)init
{
    if ((self = [super init])) {
        _authenticationScheme = BACKPORT_IMPL(VSAccountProviderAuthenticationSchemeSAML);
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    VSAccountProviderResponse *copy = [[[self class] allocWithZone:zone] init];
    copy->_authenticationScheme = [_authenticationScheme copy];
    copy->_status = [_status copy];
    copy->_body = [_body copy];
    return copy;
}

@end

@implementation VSAccountMetadata

@synthesize accountProviderIdentifier = _accountProviderIdentifier;
@synthesize authenticationExpirationDate = _authenticationExpirationDate;
@synthesize verificationData = _verificationData;
@synthesize SAMLAttributeQueryResponse = _SAMLAttributeQueryResponse;
@synthesize accountProviderResponse = _accountProviderResponse;

- (instancetype)init
{
    return [super init];
}

- (id)copyWithZone:(NSZone *)zone
{
    VSAccountMetadata *copy = [[[self class] allocWithZone:zone] init];
    copy->_accountProviderIdentifier = [_accountProviderIdentifier copy];
    copy->_authenticationExpirationDate = [_authenticationExpirationDate copy];
    copy->_verificationData = [_verificationData copy];
    copy->_SAMLAttributeQueryResponse = [_SAMLAttributeQueryResponse copy];
    copy->_accountProviderResponse = [_accountProviderResponse copy];
    return copy;
}

@end

@implementation VSAccountManagerResult

- (instancetype)init
{
    [NSException raise:NSInvalidArgumentException format:@"%@", RevenantVSInitUnavailable];
    return nil;
}

- (void)cancel
{
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self init];
}

@end

@implementation VSAccountApplicationProvider

@synthesize localizedDisplayName = _localizedDisplayName;
@synthesize identifier = _identifier;

- (instancetype)init
{
    [NSException raise:NSInvalidArgumentException format:@"%@", RevenantVSInitUnavailable];
    return nil;
}

- (instancetype)initWithLocalizedDisplayName:(NSString *)localizedDisplayName identifier:(NSString *)identifier
{
    if ((self = [super init])) {
        _localizedDisplayName = [localizedDisplayName copy];
        _identifier = [identifier copy];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [self init];
}

@end
