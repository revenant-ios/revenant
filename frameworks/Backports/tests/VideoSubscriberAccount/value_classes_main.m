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
    return [NSString stringWithFormat:@"%@ %@", NSStringFromClass([value class]), [value description]];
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
    }
    return 0;
}
