#import "RevenantCloudKit.h"
#import <CloudKit/CloudKit.h>
#import <Security/Security.h>
#import <stdio.h>

static int failures;
static int checks;

static void expect(BOOL ok, const char *name)
{
    checks++;
    if (!ok) {
        failures++;
        printf("FAIL %s\n", name);
    }
}

@interface CKDatabaseOperation (RevenantCredentialsTest)
- (CKDatabase *)revenant_requestDatabase;
@end

static NSString *const TestContainer = @"iCloud.org.revenant.test";

static void checkEscaping(void)
{
    expect([RevenantCKQueryEscape(@"ab+cd/ef==") isEqualToString:@"ab%2Bcd%2Fef%3D%3D"],
           "a web auth token escapes +, / and = as %2B, %2F and %3D");
    expect([RevenantCKQueryEscape(@"Az09-._~") isEqualToString:@"Az09-._~"],
           "letters, digits and -._~ are not escaped");
}

static void checkKeychain(void)
{
    SecKeychainSetUserInteractionAllowed(false);
    NSString *container = [@"iCloud.org.revenant.test." stringByAppendingString:[[NSUUID UUID] UUIDString]];
    [[RevenantCKCredentials shared] setWebAuthToken:nil forContainer:container environment:@"development"];
    expect([[RevenantCKCredentials shared] webAuthTokenForContainer:container environment:@"development"] == nil,
           "no web auth token is stored before the test");
    int32_t stored = [[RevenantCKCredentials shared] setWebAuthToken:@"first+token/1=" forContainer:container
                                                         environment:@"development"];
    expect(stored == 0, "a web auth token is stored in the keychain");
    expect([[[RevenantCKCredentials shared] webAuthTokenForContainer:container environment:@"development"]
            isEqualToString:@"first+token/1="], "the stored web auth token reads back unchanged");
    expect([[RevenantCKCredentials shared] webAuthTokenForContainer:container environment:@"production"] == nil,
           "a web auth token is kept per environment");
    stored = [[RevenantCKCredentials shared] setWebAuthToken:@"second" forContainer:container environment:@"development"];
    expect(stored == 0 && [[[RevenantCKCredentials shared] webAuthTokenForContainer:container environment:@"development"]
           isEqualToString:@"second"], "storing again replaces the web auth token");
    [[RevenantCKCredentials shared] setWebAuthToken:nil forContainer:container environment:@"development"];
    expect([[RevenantCKCredentials shared] webAuthTokenForContainer:container environment:@"development"] == nil,
           "clearing the web auth token removes it");
}

static void checkAPIToken(void)
{
    expect([[RevenantCKCredentials shared] apiTokenForContainer:TestContainer] == nil,
           "the test bundle declares no API token, so none is used");
}

static void checkErrors(void)
{
    NSError *auth = RevenantCKErrorFromPayload(@{@"serverErrorCode": @"AUTHENTICATION_REQUIRED",
                                                 @"reason": @"request needs authorization",
                                                 @"redirectURL": @"https://example.invalid/signin"}, nil);
    expect(auth.domain == CKErrorDomain && auth.code == CKErrorNotAuthenticated,
           "AUTHENTICATION_REQUIRED is CKErrorNotAuthenticated");
    expect([auth.userInfo[RevenantCKRedirectURLKey] isEqualToString:@"https://example.invalid/signin"],
           "the error keeps the redirectURL of the answer");
    NSError *throttled = RevenantCKErrorFromPayload(@{@"serverErrorCode": @"THROTTLED"}, nil);
    expect(throttled.code == CKErrorRequestRateLimited, "THROTTLED is CKErrorRequestRateLimited");
    NSError *failed = RevenantCKErrorFromPayload(@{@"serverErrorCode": @"AUTHENTICATION_FAILED"}, nil);
    expect(failed.code == CKErrorNotAuthenticated, "AUTHENTICATION_FAILED is CKErrorNotAuthenticated");
}

static void checkDefaultDatabase(void)
{
    CKContainer *container = [CKContainer containerWithIdentifier:TestContainer];
    CKFetchRecordsOperation *fetch = [[CKFetchRecordsOperation alloc] init];
    CKOperationConfiguration *configuration = [[CKOperationConfiguration alloc] init];
    configuration.container = container;
    fetch.configuration = configuration;
    CKDatabase *defaulted = [fetch revenant_requestDatabase];
    expect(defaulted != nil, "an operation without a database and with a container has a database");
    expect([defaulted databaseScope] == CKDatabaseScopePrivate,
           "an operation without a database uses the private database of its container");
    expect([[defaulted ck_container].containerIdentifier isEqualToString:TestContainer],
           "the private database of an operation without a database is the container's");

    CKDatabase *publicDatabase = [container publicCloudDatabase];
    fetch.database = publicDatabase;
    expect([fetch revenant_requestDatabase] == publicDatabase, "a database set on the operation is the one used");
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        checkEscaping();
        checkKeychain();
        checkAPIToken();
        checkErrors();
        checkDefaultDatabase();
        printf("CREDENTIALS checks=%d failures=%d\n", checks, failures);
    }
    return 0;
}
