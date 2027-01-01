#import "Updater/RevenantASBridge/RevenantASBridge.h"
#import "RevenantASConstruction.h"
#import "Updater/RevenantASBridge/RevenantASBridge.h"


@implementation ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest (RevenantASBridge)

+ (nonnull instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider challenge:(NSData *)challenge name:(NSString *)name userID:(NSData *)userID
{
    return [[self alloc] revenant_initWithProvider:provider challenge:challenge name:name userID:userID];
}

@end

@implementation ASAuthorizationPlatformPublicKeyCredentialAssertionRequest (RevenantASBridge)

+ (nonnull instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider challenge:(NSData *)challenge
{
    return [[self alloc] revenant_initWithProvider:provider challenge:challenge];
}

@end

@implementation ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest (RevenantASBridge)

+ (nonnull instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider relyingPartyIdentifier:(NSString *)relyingPartyIdentifier challenge:(NSData *)challenge name:(NSString *)name userID:(NSData *)userID displayName:(NSString *)displayName
{
    return [[self alloc] revenant_initWithProvider:provider relyingPartyIdentifier:relyingPartyIdentifier challenge:challenge name:name userID:userID displayName:displayName];
}

@end

@implementation ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest (RevenantASBridge)

+ (nonnull instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider relyingPartyIdentifier:(NSString *)relyingPartyIdentifier challenge:(NSData *)challenge
{
    return [[self alloc] revenant_initWithProvider:provider relyingPartyIdentifier:relyingPartyIdentifier challenge:challenge];
}

@end
