#import <AuthenticationServices/AuthenticationServices.h>

@implementation ASAuthorizationWebBrowserPublicKeyCredentialManager

+ (BOOL)isDeviceConfiguredForPasskeys
{
    return NO;
}

- (instancetype)init
{
    return [super init];
}

- (void)requestAuthorizationForPublicKeyCredentials:(void (^)(ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationState))completionHandler
{
    completionHandler(ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateDenied);
}

- (void)platformCredentialsForRelyingParty:(NSString *)relyingParty completionHandler:(void (^)(NSArray<ASAuthorizationWebBrowserPlatformPublicKeyCredential *> *))completionHandler
{
    completionHandler(@[]);
}

- (ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationState)authorizationStateForPlatformCredentials
{
    return ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateDenied;
}

@end
