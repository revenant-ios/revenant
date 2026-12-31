#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <VideoSubscriberAccount/VideoSubscriberAccount.h>
#import <TargetConditionals.h>

static NSString *const RevenantVSInitUnavailable = @"The init initializer is not available.";
static NSString *const RevenantVSServiceUnreachable = @"connection to service named com.apple.VideoSubscriberAccount.videosubscriptionsd";

NSErrorDomain const BACKPORT_IMPL(VSErrorDomain) = @"VSErrorDomain";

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

- (instancetype)initUnsupported
{
    return [super init];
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

static NSError *RevenantVSServiceError(void)
{
    return [NSError errorWithDomain:NSCocoaErrorDomain code:4097 userInfo:@{NSDebugDescriptionErrorKey: RevenantVSServiceUnreachable}];
}

static NSError *RevenantVSUnsupportedError(void)
{
    return [NSError errorWithDomain:BACKPORT_IMPL(VSErrorDomain) code:VSErrorCodeUnsupported userInfo:nil];
}

@implementation VSAccountManager

@synthesize delegate = _delegate;

- (void)checkAccessStatusWithOptions:(NSDictionary<VSCheckAccessOption, id> *)options completionHandler:(void (^)(VSAccountAccessStatus, NSError * _Nullable))completionHandler
{
    NSError *error = RevenantVSUnsupportedError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completionHandler(VSAccountAccessStatusNotDetermined, error);
    });
}

- (VSAccountManagerResult *)enqueueAccountMetadataRequest:(VSAccountMetadataRequest *)request completionHandler:(void (^)(VSAccountMetadata * _Nullable, NSError * _Nullable))completionHandler
{
    NSError *error = RevenantVSUnsupportedError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completionHandler(nil, error);
    });
    return [[VSAccountManagerResult alloc] initUnsupported];
}

@end

@implementation VSUserAccount

@synthesize updateURL = _updateURL;
@synthesize requiresSystemTrust = _requiresSystemTrust;
@synthesize accountProviderIdentifier = _accountProviderIdentifier;
@synthesize identifier = _identifier;
@synthesize accountType = _accountType;
@synthesize signedOut = _signedOut;
@synthesize subscriptionBillingCycleEndDate = _subscriptionBillingCycleEndDate;
@synthesize tierIdentifiers = _tierIdentifiers;
@synthesize billingIdentifier = _billingIdentifier;
@synthesize authenticationData = _authenticationData;
@synthesize appleSubscription = _appleSubscription;

- (instancetype)init
{
    [NSException raise:NSInvalidArgumentException format:@"%@", RevenantVSInitUnavailable];
    return nil;
}

- (instancetype)initWithAccountType:(VSUserAccountType)accountType updateURL:(NSURL *)url
{
    if ((self = [super init])) {
        _accountType = accountType;
        _updateURL = [url copy];
    }
    return self;
}

- (BOOL)isSignedOut
{
    return _signedOut;
}

- (BOOL)isFromCurrentDevice
{
    return NO;
}

- (VSOriginatingDeviceCategory)deviceCategory
{
    return 1;
}

- (id)copyWithZone:(NSZone *)zone
{
    VSUserAccount *copy = [[VSUserAccount allocWithZone:zone] initWithAccountType:_accountType updateURL:_updateURL];
    copy->_requiresSystemTrust = _requiresSystemTrust;
    copy->_accountProviderIdentifier = [_accountProviderIdentifier copy];
    copy->_identifier = [_identifier copy];
    copy->_signedOut = _signedOut;
    copy->_subscriptionBillingCycleEndDate = [_subscriptionBillingCycleEndDate copy];
    copy->_tierIdentifiers = [_tierIdentifiers copy];
    copy->_billingIdentifier = [_billingIdentifier copy];
    copy->_authenticationData = [_authenticationData copy];
    copy->_appleSubscription = [_appleSubscription copy];
    return copy;
}

@end

@implementation VSAppleSubscription

@synthesize customerID = _customerID;
@synthesize productCodes = _productCodes;

- (instancetype)initWithCustomerID:(NSString *)customerID productCodes:(NSArray<NSString *> *)productCodes
{
    if ((self = [super init])) {
        _customerID = [customerID copy];
        _productCodes = [productCodes copy];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[VSAppleSubscription allocWithZone:zone] initWithCustomerID:_customerID productCodes:_productCodes];
}

@end

@implementation VSUserAccountManager

+ (VSUserAccountManager *)sharedUserAccountManager
{
    static VSUserAccountManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        manager = [[VSUserAccountManager alloc] init];
    });
    return manager;
}

- (void)updateUserAccount:(VSUserAccount *)account completion:(void (^)(NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        if (completion)
            completion(error);
    });
}

- (void)queryUserAccountsWithOptions:(VSUserAccountQueryOptions)options completion:(void (^)(NSArray<VSUserAccount *> * _Nullable, NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(nil, error);
    });
}

- (void)queryAutoSignInTokenWithCompletionHandler:(void (^)(VSAutoSignInToken * _Nullable, NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(nil, error);
    });
}

#if TARGET_OS_IPHONE
- (void)requestAutoSignInAuthorizationWithCompletionHandler:(void (^)(VSAutoSignInTokenUpdateContext * _Nullable, NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(nil, error);
    });
}

#endif

#if TARGET_OS_IPHONE
- (void)updateAutoSignInToken:(NSString *)autoSignInToken updateContext:(VSAutoSignInTokenUpdateContext *)context completionHandler:(void (^)(NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(error);
    });
}

#endif

- (void)deleteAutoSignInTokenWithCompletionHandler:(void (^)(NSError * _Nullable))completion
{
    NSError *error = RevenantVSServiceError();
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(error);
    });
}

@end

@implementation VSSubscriptionRegistrationCenter

+ (VSSubscriptionRegistrationCenter *)defaultSubscriptionRegistrationCenter
{
    static VSSubscriptionRegistrationCenter *center;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        center = [[VSSubscriptionRegistrationCenter alloc] init];
    });
    return center;
}

- (void)setCurrentSubscription:(VSSubscription *)currentSubscription
{
    [NSException raise:NSInvalidArgumentException format:@"The -[VSSubscriptionRegistrationCenter setCurrentSubscription:] method requires an entitlement."];
}

@end

@implementation VSSubscription

@synthesize expirationDate = _expirationDate;
@synthesize accessLevel = _accessLevel;
@synthesize tierIdentifiers = _tierIdentifiers;
@synthesize billingIdentifier = _billingIdentifier;

- (instancetype)init
{
    if ((self = [super init])) {
        _expirationDate = [NSDate dateWithTimeIntervalSince1970:64092211200];
        _tierIdentifiers = @[];
        _billingIdentifier = @"";
    }
    return self;
}

- (NSDate *)expirationDate
{
    return _expirationDate;
}

- (void)setExpirationDate:(NSDate *)expirationDate
{
    _expirationDate = expirationDate ? [expirationDate copy] : [NSDate dateWithTimeIntervalSince1970:64092211200];
}

- (void)setTierIdentifiers:(NSArray<NSString *> *)tierIdentifiers
{
    _tierIdentifiers = tierIdentifiers ? [tierIdentifiers copy] : @[];
}

- (void)setBillingIdentifier:(NSString *)billingIdentifier
{
    _billingIdentifier = billingIdentifier ? [billingIdentifier copy] : @"";
}

- (id)copyWithZone:(NSZone *)zone
{
    VSSubscription *copy = [[VSSubscription allocWithZone:zone] init];
    copy.expirationDate = _expirationDate;
    copy.accessLevel = _accessLevel;
    copy.tierIdentifiers = _tierIdentifiers;
    copy.billingIdentifier = _billingIdentifier;
    return copy;
}

@end

@implementation VSAutoSignInToken

@synthesize authorization = _authorization;
@synthesize value = _value;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _authorization = [coder decodeIntegerForKey:@"authorization"];
        _value = [coder decodeObjectOfClass:[NSString class] forKey:@"value"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_authorization forKey:@"authorization"];
    [coder encodeObject:_value forKey:@"value"];
}

@end

#if TARGET_OS_IPHONE
@implementation VSAutoSignInTokenUpdateContext

@synthesize authorization = _authorization;

@end

#endif
