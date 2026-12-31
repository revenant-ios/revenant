#import "../app/revenant_check.h"
#import <VideoSubscriberAccount/VideoSubscriberAccount.h>

REVENANT_CASE(video_subscriber_account)
{
    VSUserAccountManager *manager = [VSUserAccountManager sharedUserAccountManager];
    dispatch_semaphore_t queried = dispatch_semaphore_create(0);
    __block NSError *queryError = nil;
    __block NSArray *accounts = @[@"unset"];
    [manager queryUserAccountsWithOptions:VSUserAccountQueryNone completion:^(NSArray<VSUserAccount *> *found, NSError *error) {
        accounts = found;
        queryError = error;
        dispatch_semaphore_signal(queried);
    }];
    long waited = dispatch_semaphore_wait(queried, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    revenant_expect_true(@"the account query completes", (waited == 0) != (BOOL)negative, @"no completion within 10 seconds");
    revenant_expect_true(@"the account query carries no accounts", (accounts == nil && queryError != nil) != (BOOL)negative, @"accounts were returned");
    revenant_expect_string(@"the account query error is the missing service", queryError.domain ?: @"nil", negative ? @"VSErrorDomain" : @"NSCocoaErrorDomain");
    revenant_expect_integer(@"the account query error code", queryError.code, 4097);

    VSAccountManager *access = [[VSAccountManager alloc] init];
    dispatch_semaphore_t checked = dispatch_semaphore_create(0);
    __block VSAccountAccessStatus status = -1;
    __block NSError *accessError = nil;
    [access checkAccessStatusWithOptions:@{} completionHandler:^(VSAccountAccessStatus found, NSError *error) {
        status = found;
        accessError = error;
        dispatch_semaphore_signal(checked);
    }];
    waited = dispatch_semaphore_wait(checked, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    revenant_expect_true(@"the access check completes", (waited == 0) != (BOOL)negative, @"no completion within 10 seconds");
    revenant_expect_integer(@"the access status without a TV provider is notDetermined", status, negative ? 3 : VSAccountAccessStatusNotDetermined);
    revenant_expect_string(@"the access error is the VS error domain", accessError.domain ?: @"nil", VSErrorDomain);
    revenant_expect_integer(@"the access error is unsupported", accessError.code, VSErrorCodeUnsupported);

    VSAccountMetadataRequest *request = [[VSAccountMetadataRequest alloc] init];
    dispatch_semaphore_t enqueued = dispatch_semaphore_create(0);
    __block NSError *metadataError = nil;
    VSAccountManagerResult *result = [access enqueueAccountMetadataRequest:request completionHandler:^(VSAccountMetadata *metadata, NSError *error) {
        metadataError = error;
        dispatch_semaphore_signal(enqueued);
    }];
    waited = dispatch_semaphore_wait(enqueued, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    revenant_expect_true(@"the metadata request returns a result and completes", (result != nil && waited == 0) != (BOOL)negative, @"no result or no completion");
    revenant_expect_integer(@"the metadata request error is unsupported", metadataError.code, VSErrorCodeUnsupported);

    @try {
        [[VSSubscriptionRegistrationCenter defaultSubscriptionRegistrationCenter] setCurrentSubscription:[[VSSubscription alloc] init]];
        revenant_expect_true(@"setting the current subscription without an entitlement raises", negative, @"it returned");
    } @catch (NSException *exception) {
        revenant_expect_true(@"setting the current subscription without an entitlement raises", !negative, exception.reason ?: @"raised");
    }

    revenant_expect_string(@"the default authentication scheme of a request is SAML", request.supportedAuthenticationSchemes.firstObject ?: @"nil", negative ? @"API" : @"SAML");
}
