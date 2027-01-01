#import <AuthenticationServices/AuthenticationServices.h>

NS_ASSUME_NONNULL_BEGIN

@interface ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest (RevenantASDesignated)
- (instancetype)revenant_initWithProvider:(id<ASAuthorizationProvider>)provider
                   relyingPartyIdentifier:(NSString *)relyingPartyIdentifier
                                challenge:(NSData *)challenge
                                     name:(NSString *)name
                                   userID:(NSData *)userID
                              displayName:(NSString *)displayName
    __attribute__((objc_method_family(init)));
- (void)revenant_setClientData:(id)clientData;
- (id)revenant_clientData;
@end

@interface ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest (RevenantASDesignated)
- (instancetype)revenant_initWithProvider:(id<ASAuthorizationProvider>)provider
                   relyingPartyIdentifier:(NSString *)relyingPartyIdentifier
                                challenge:(NSData *)challenge
    __attribute__((objc_method_family(init)));
- (void)revenant_setClientData:(id)clientData;
- (id)revenant_clientData;
@end

NS_ASSUME_NONNULL_END
