#import <AuthenticationServices/AuthenticationServices.h>
#import "RevenantASDesignated.h"

NS_ASSUME_NONNULL_BEGIN

@interface ASAuthorizationRequest (RevenantASBridge)
- (instancetype)initWithProvider:(nullable id<ASAuthorizationProvider>)provider;
- (BOOL)revenant_requiresPasskeys;
- (void)revenant_markRequiresPasskeys;
@end

@interface ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest (RevenantASBridge)
+ (nonnull instancetype)revenant_requestWithProvider:(nonnull id<ASAuthorizationProvider>)provider
                                   challenge:(NSData *)challenge
                                        name:(NSString *)name
                                      userID:(NSData *)userID;
@end

@interface ASAuthorizationPlatformPublicKeyCredentialAssertionRequest (RevenantASBridge)
+ (nonnull instancetype)revenant_requestWithProvider:(nonnull id<ASAuthorizationProvider>)provider challenge:(NSData *)challenge;
@end

@interface ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest (RevenantASBridge)
+ (nonnull instancetype)revenant_requestWithProvider:(nonnull id<ASAuthorizationProvider>)provider
                      relyingPartyIdentifier:(NSString *)relyingPartyIdentifier
                                   challenge:(NSData *)challenge
                                        name:(NSString *)name
                                      userID:(NSData *)userID
                                 displayName:(NSString *)displayName;
@end

@interface ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest (RevenantASBridge)
+ (nonnull instancetype)revenant_requestWithProvider:(nonnull id<ASAuthorizationProvider>)provider
                      relyingPartyIdentifier:(NSString *)relyingPartyIdentifier
                                   challenge:(NSData *)challenge;
@end

NS_ASSUME_NONNULL_END
