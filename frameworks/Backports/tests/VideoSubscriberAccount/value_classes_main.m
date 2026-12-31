#import <Foundation/Foundation.h>
#import <VideoSubscriberAccount/VideoSubscriberAccount.h>
#import <objc/message.h>

static void line(NSString *text)
{
    printf("%s\n", text.UTF8String);
    fflush(stdout);
}

static NSString *describe(id value)
{
    if (!value)
        return @"nil";
    return [[NSString stringWithFormat:@"%@ %@", NSStringFromClass([value class]), [value description]] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

static id initObject(Class cls)
{
    id allocated = [cls alloc];
    id (*initFn)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
    return initFn(allocated, @selector(init));
}

static void attempt(NSString *label, id (^block)(void))
{
    @try {
        id value = block();
        line([NSString stringWithFormat:@"%@ returned %@", label, value ? NSStringFromClass([value class]) : @"nil"]);
    } @catch (NSException *exception) {
        line([NSString stringWithFormat:@"%@ raised %@: %@", label, exception.name, exception.reason]);
    }
}

static void printRequest(VSAccountMetadataRequest *request, NSString *label)
{
    line([NSString stringWithFormat:@"%@ channel %@", label, describe(request.channelIdentifier)]);
    line([NSString stringWithFormat:@"%@ supported %@", label, describe(request.supportedAccountProviderIdentifiers)]);
    line([NSString stringWithFormat:@"%@ featured %@", label, describe(request.featuredAccountProviderIdentifiers)]);
    line([NSString stringWithFormat:@"%@ token %@", label, describe(request.verificationToken)]);
    line([NSString stringWithFormat:@"%@ flags %d %d %d %d", label, request.includeAccountProviderIdentifier,
          request.includeAuthenticationExpirationDate, request.isInterruptionAllowed, request.forceAuthentication]);
    line([NSString stringWithFormat:@"%@ title %@", label, describe(request.localizedVideoTitle)]);
    line([NSString stringWithFormat:@"%@ attributes %@", label, describe(request.attributeNames)]);
    line([NSString stringWithFormat:@"%@ schemes %@", label, describe(request.supportedAuthenticationSchemes)]);
    line([NSString stringWithFormat:@"%@ authToken %@", label, describe(request.accountProviderAuthenticationToken)]);
    line([NSString stringWithFormat:@"%@ applications %@", label, describe(request.applicationAccountProviders)]);
}


static void attemptVoid(NSString *label, void (^block)(void))
{
    @try {
        block();
        line([NSString stringWithFormat:@"%@ returned", label]);
    } @catch (NSException *exception) {
        line([NSString stringWithFormat:@"%@ raised %@: %@", label, exception.name, exception.reason]);
    }
}

static void printError(NSString *label, NSError *error)
{
    line([NSString stringWithFormat:@"%@ error %@ %@ %ld %@", label, error ? @"yes" : @"no", error.domain, (long)error.code,
          error.userInfo[NSDebugDescriptionErrorKey] ?: @"-"]);
}

static void userAccountScenarios(void)
{
    NSURL *url = [NSURL URLWithString:@"https://example.org/update"];
    VSUserAccount *account = [[VSUserAccount alloc] initWithAccountType:1 updateURL:url];
    line([NSString stringWithFormat:@"account url %@ type %ld requires %d provider %@ identifier %@ signedOut %d date %@ tiers %@ billing %@ auth %@ fromDevice %d category %ld apple %@",
          account.updateURL, (long)account.accountType, account.requiresSystemTrust, describe(account.accountProviderIdentifier),
          describe(account.identifier), account.isSignedOut, describe(account.subscriptionBillingCycleEndDate),
          describe(account.tierIdentifiers), describe(account.billingIdentifier), describe(account.authenticationData),
          account.isFromCurrentDevice, (long)account.deviceCategory, describe(account.appleSubscription)]);
    account.signedOut = YES;
    account.tierIdentifiers = @[@"tier"];
    account.identifier = @"identifier";
    VSUserAccount *copy = [account copy];
    line([NSString stringWithFormat:@"account copy distinct %d identifier %@ signedOut %d tiers %@ url %@", copy != account,
          copy.identifier, copy.isSignedOut, describe(copy.tierIdentifiers), copy.updateURL]);
    attemptVoid(@"account plain init", ^{
        (void)initObject([VSUserAccount class]);
    });

    VSAppleSubscription *apple = [[VSAppleSubscription alloc] initWithCustomerID:@"customer" productCodes:@[@"code"]];
    VSAppleSubscription *appleCopy = [apple copy];
    line([NSString stringWithFormat:@"apple %@ %@ copy %@ %@", apple.customerID, describe(apple.productCodes),
          appleCopy.customerID, describe(appleCopy.productCodes)]);
    account.appleSubscription = apple;
    line([NSString stringWithFormat:@"account apple %@", account.appleSubscription.customerID]);
}

static void subscriptionScenarios(void)
{
    VSSubscription *subscription = [[VSSubscription alloc] init];
    line([NSString stringWithFormat:@"subscription defaults expiration %@ access %ld tiers %@ billing %@",
          subscription.expirationDate, (long)subscription.accessLevel, describe(subscription.tierIdentifiers), describe(subscription.billingIdentifier)]);
    subscription.expirationDate = nil;
    subscription.tierIdentifiers = nil;
    subscription.billingIdentifier = @"billing";
    subscription.accessLevel = 2;
    line([NSString stringWithFormat:@"subscription set expiration %@ access %ld tiers %@ billing %@",
          subscription.expirationDate, (long)subscription.accessLevel, describe(subscription.tierIdentifiers), describe(subscription.billingIdentifier)]);
    subscription.billingIdentifier = nil;
    line([NSString stringWithFormat:@"subscription billing reset %@", describe(subscription.billingIdentifier)]);
    VSSubscription *copy = [subscription copy];
    line([NSString stringWithFormat:@"subscription copy distinct %d access %ld", copy != subscription, (long)copy.accessLevel]);

    VSSubscriptionRegistrationCenter *center = [VSSubscriptionRegistrationCenter defaultSubscriptionRegistrationCenter];
    line([NSString stringWithFormat:@"center shared %d", center == [VSSubscriptionRegistrationCenter defaultSubscriptionRegistrationCenter]]);
    attemptVoid(@"center set subscription", ^{
        [center setCurrentSubscription:subscription];
    });
}

static void managerScenarios(void)
{
    VSUserAccountManager *manager = [VSUserAccountManager sharedUserAccountManager];
    line([NSString stringWithFormat:@"manager shared %d", manager == [VSUserAccountManager sharedUserAccountManager]]);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [manager queryUserAccountsWithOptions:VSUserAccountQueryNone completion:^(NSArray<VSUserAccount *> *accounts, NSError *error) {
        line([NSString stringWithFormat:@"query accounts %@", accounts ? @"array" : @"nil"]);
        printError(@"query", error);
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    [manager updateUserAccount:[[VSUserAccount alloc] initWithAccountType:0 updateURL:nil] completion:^(NSError *error) {
        printError(@"update", error);
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    [manager queryAutoSignInTokenWithCompletionHandler:^(VSAutoSignInToken *token, NSError *error) {
        line([NSString stringWithFormat:@"query token %@", token ? @"object" : @"nil"]);
        printError(@"query token", error);
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    [manager deleteAutoSignInTokenWithCompletionHandler:^(NSError *error) {
        printError(@"delete token", error);
        dispatch_semaphore_signal(done);
    }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
}

int main(void)
{
    @autoreleasepool {
        VSAccountMetadataRequest *request = [[VSAccountMetadataRequest alloc] init];
        printRequest(request, @"default");

        NSMutableString *token = [NSMutableString stringWithString:@"channel"];
        request.channelIdentifier = token;
        [token appendString:@"-changed"];
        line([NSString stringWithFormat:@"after mutation channel %@", describe(request.channelIdentifier)]);

        request.supportedAuthenticationSchemes = @[@"API"];
        request.interruptionAllowed = YES;
        request.includeAuthenticationExpirationDate = YES;
        request.attributeNames = @[@"name", @"email"];
        request.applicationAccountProviders = @[];
        printRequest(request, @"set");

        VSAccountMetadataRequest *copy = [request copy];
        line([NSString stringWithFormat:@"copy distinct %d", copy != request]);
        printRequest(copy, @"copy");

        attempt(@"response init", ^id {
            return [[VSAccountProviderResponse alloc] init];
        });
        VSAccountProviderResponse *response = [[VSAccountProviderResponse alloc] init];
        line([NSString stringWithFormat:@"response scheme %@ status %@ body %@", describe(response.authenticationScheme), describe(response.status), describe(response.body)]);
        attempt(@"response copy", ^id {
            return [response copy];
        });

        VSAccountMetadata *metadata = [[VSAccountMetadata alloc] init];
        line([NSString stringWithFormat:@"metadata provider %@ expiration %@ data %@ saml %@ response %@", describe(metadata.accountProviderIdentifier),
              describe(metadata.authenticationExpirationDate), describe(metadata.verificationData), describe(metadata.SAMLAttributeQueryResponse),
              describe(metadata.accountProviderResponse)]);
        attempt(@"metadata copy", ^id {
            return [metadata copy];
        });

        attempt(@"provider init", ^id {
            return initObject([VSAccountApplicationProvider class]);
        });
        VSAccountApplicationProvider *provider = [[VSAccountApplicationProvider alloc] initWithLocalizedDisplayName:@"Name" identifier:@"identifier"];
        line([NSString stringWithFormat:@"provider name %@ identifier %@", describe(provider.localizedDisplayName), describe(provider.identifier)]);
        attempt(@"provider copy", ^id {
            return [provider copy];
        });

        attempt(@"result init", ^id {
            return initObject([VSAccountManagerResult class]);
        });
        attempt(@"result copy", ^id {
            return [initObject([VSAccountManagerResult class]) copy];
        });

        userAccountScenarios();
        subscriptionScenarios();
        managerScenarios();
    }
    return 0;
}
