#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <Security/Security.h>

static NSString *const RevenantCKAPITokensKey = @"CKAPITokens";
static NSString *const RevenantCKWebAuthService = @"org.revenant.cloudkit.webauth";
static NSString *const RevenantCKUserRecordIDKey = @"RevenantCKUserRecordID";
static NSString *const RevenantCKRetiredCredentialsKey = @"RevenantCKToken";

static NSString *RevenantCKWebAuthAccount(NSString *containerIdentifier, NSString *environment)
{
    return [NSString stringWithFormat:@"%@/%@", containerIdentifier, environment];
}

static NSMutableDictionary *RevenantCKWebAuthQuery(NSString *account)
{
    return [@{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
              (__bridge id)kSecAttrService: RevenantCKWebAuthService,
              (__bridge id)kSecAttrAccount: account} mutableCopy];
}

@implementation RevenantCKKeychainWebAuthStore

- (NSString *)tokenForAccount:(NSString *)account
{
    NSMutableDictionary *query = RevenantCKWebAuthQuery(account);
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef found = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &found) != errSecSuccess || !found) {
        return nil;
    }
    NSData *data = (__bridge_transfer NSData *)found;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

- (int32_t)setToken:(NSString *)token forAccount:(NSString *)account
{
    NSMutableDictionary *query = RevenantCKWebAuthQuery(account);
    if (!token) {
        OSStatus removed = SecItemDelete((__bridge CFDictionaryRef)query);
        return removed == errSecItemNotFound ? errSecSuccess : removed;
    }
    NSData *data = [token dataUsingEncoding:NSUTF8StringEncoding];
    OSStatus updated = SecItemUpdate((__bridge CFDictionaryRef)query,
                                     (__bridge CFDictionaryRef)@{(__bridge id)kSecValueData: data});
    if (updated != errSecItemNotFound) {
        return updated;
    }
    query[(__bridge id)kSecValueData] = data;
    query[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlock;
    return SecItemAdd((__bridge CFDictionaryRef)query, NULL);
}

@end

@implementation RevenantCKCredentials
{
    id<RevenantCKWebAuthStore> _store;
}

+ (instancetype)shared
{
    static RevenantCKCredentials *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] init];
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:RevenantCKRetiredCredentialsKey];
    });
    return shared;
}

- (instancetype)init
{
    return [self initWithStore:[[RevenantCKKeychainWebAuthStore alloc] init]];
}

- (instancetype)initWithStore:(id<RevenantCKWebAuthStore>)store
{
    self = [super init];
    if (self) {
        _store = store;
    }
    return self;
}

- (NSString *)apiTokenForContainer:(NSString *)containerIdentifier
{
    if (!containerIdentifier.length) {
        return nil;
    }
    id tokens = [[NSBundle mainBundle] objectForInfoDictionaryKey:RevenantCKAPITokensKey];
    id token = [tokens isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)tokens objectForKey:containerIdentifier] : nil;
    return [token isKindOfClass:[NSString class]] && [(NSString *)token length] ? token : nil;
}

- (NSString *)webAuthTokenForContainer:(NSString *)containerIdentifier environment:(NSString *)environment
{
    if (!containerIdentifier.length || !environment.length) {
        return nil;
    }
    return [_store tokenForAccount:RevenantCKWebAuthAccount(containerIdentifier, environment)];
}

- (int32_t)setWebAuthToken:(NSString *)token forContainer:(NSString *)containerIdentifier environment:(NSString *)environment
{
    return [_store setToken:token forAccount:RevenantCKWebAuthAccount(containerIdentifier, environment)];
}

- (NSString *)userRecordIDForContainer:(NSString *)containerIdentifier
{
    NSDictionary *identities = [[NSUserDefaults standardUserDefaults] objectForKey:RevenantCKUserRecordIDKey];
    NSString *found = identities[containerIdentifier];
    return [found isKindOfClass:[NSString class]] ? found : nil;
}

- (void)setUserRecordID:(NSString *)userRecordID forContainer:(NSString *)containerIdentifier
{
    NSMutableDictionary *identities = [[[NSUserDefaults standardUserDefaults]
                                       objectForKey:RevenantCKUserRecordIDKey] mutableCopy];
    if (!identities) {
        identities = [NSMutableDictionary dictionary];
    }
    if (userRecordID) {
        identities[containerIdentifier] = userRecordID;
    } else {
        [identities removeObjectForKey:containerIdentifier];
    }
    [[NSUserDefaults standardUserDefaults] setObject:identities forKey:RevenantCKUserRecordIDKey];
}

@end

NSString *RevenantCKQueryEscape(NSString *value)
{
    return (__bridge_transfer NSString *)CFURLCreateStringByAddingPercentEscapes(
        NULL, (__bridge CFStringRef)value, NULL, CFSTR("!*'();:@&=+$,/?%#[]"), kCFStringEncodingUTF8);
}
