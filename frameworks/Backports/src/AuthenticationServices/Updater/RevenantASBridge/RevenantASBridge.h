#import <AuthenticationServices/AuthenticationServices.h>

@interface RevenantASRequestBase : ASAuthorizationRequest
- (instancetype)initWithProvider:(id<ASAuthorizationProvider>)provider;
@end

@interface ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest (RevenantASBridge)
+ (instancetype)revenant_requestWithProvider:(id<ASAuthorizationProvider>)provider
                                   challenge:(NSData *)challenge
                                        name:(NSString *)name
                                      userID:(NSData *)userID;
@end
