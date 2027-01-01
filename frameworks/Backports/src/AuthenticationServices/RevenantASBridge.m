#import "Updater/RevenantASBridge/RevenantASBridge.h"
#import "RevenantASConstruction.h"

@implementation RevenantASRequestBase

- (instancetype)init
{
    return [self initWithProvider:nil];
}

- (instancetype)initWithProvider:(id<ASAuthorizationProvider>)provider
{
    return [super revenant_initWithProvider:provider];
}

@end

@implementation ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest (RevenantASBridge)

+ (instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider challenge:(NSData *)challenge name:(NSString *)name userID:(NSData *)userID
{
    return [[self alloc] revenant_initWithProvider:provider challenge:challenge name:name userID:userID];
}

@end
