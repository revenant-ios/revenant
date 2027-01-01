#import "RevenantPassKit.h"
#import "../setup.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static char revenant_chain_key;
static void (*revenant_system_set_delegate)(id, SEL, id);
static id (*revenant_system_delegate)(id, SEL);

@interface RevenantAddPassesChain : NSObject <PKAddPassesViewControllerDelegate>
@property (nonatomic, strong) NSArray *passes;
@property (nonatomic, strong) NSMutableArray *remaining;
@property (nonatomic, weak) PKAddPassesViewController *first;
@property (nonatomic, weak) id <PKAddPassesViewControllerDelegate> appDelegate;
@property (nonatomic, copy) void (^completion)(PKPassLibraryAddPassesStatus status);
@end

static void revenant_chain_attach(PKAddPassesViewController *controller, RevenantAddPassesChain *chain);

@implementation RevenantAddPassesChain

@synthesize passes = _passes;
@synthesize remaining = _remaining;
@synthesize first = _first;
@synthesize appDelegate = _appDelegate;
@synthesize completion = _completion;

- (void)addPassesViewControllerDidFinish:(PKAddPassesViewController *)controller
{
    while (self.remaining.count) {
        PKPass *next = self.remaining.firstObject;
        [self.remaining removeObjectAtIndex:0];
        PKAddPassesViewController *nextController = [[PKAddPassesViewController alloc] initWithPass:next];
        if (!nextController)
            continue;
        revenant_chain_attach(nextController, self);
        [controller presentViewController:nextController animated:YES completion:nil];
        return;
    }
    if (self.completion) {
        PKPassLibrary *library = [[PKPassLibrary alloc] init];
        PKPassLibraryAddPassesStatus status = PKPassLibraryDidAddPasses;
        for (PKPass *pass in self.passes) {
            if (![library containsPass:pass])
                status = PKPassLibraryDidCancelAddPasses;
        }
        void (^done)(PKPassLibraryAddPassesStatus) = self.completion;
        self.completion = nil;
        if (self.first)
            [self.first dismissViewControllerAnimated:YES completion:^{
                done(status);
            }];
        else
            done(status);
        return;
    }
    if ([self.appDelegate respondsToSelector:@selector(addPassesViewControllerDidFinish:)])
        [self.appDelegate addPassesViewControllerDidFinish:self.first];
}

@end

static void revenant_chain_attach(PKAddPassesViewController *controller, RevenantAddPassesChain *chain)
{
    objc_setAssociatedObject(controller, &revenant_chain_key, chain, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    revenant_system_set_delegate(controller, @selector(setDelegate:), chain);
}

static void revenant_set_delegate(PKAddPassesViewController *controller, SEL selector, id delegate)
{
    RevenantAddPassesChain *chain = objc_getAssociatedObject(controller, &revenant_chain_key);
    if (chain && chain.first == controller) {
        chain.appDelegate = delegate;
        revenant_system_set_delegate(controller, selector, chain);
        return;
    }
    revenant_system_set_delegate(controller, selector, delegate);
}

static id revenant_delegate(PKAddPassesViewController *controller, SEL selector)
{
    RevenantAddPassesChain *chain = objc_getAssociatedObject(controller, &revenant_chain_key);
    if (chain && chain.first == controller)
        return chain.appDelegate;
    return revenant_system_delegate(controller, selector);
}

static UIViewController *revenant_wallet_presenter(void)
{
    UIViewController *top = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (top.presentedViewController)
        top = top.presentedViewController;
    return top;
}

@interface RevenantWalletMethods : NSObject
@end

@implementation RevenantWalletMethods

+ (BOOL)canAddPasses
{
    return [PKPassLibrary isPassLibraryAvailable];
}

+ (BOOL)isSuppressingAutomaticPassPresentation
{
    return NO;
}

+ (PKSuppressionRequestToken)requestAutomaticPassPresentationSuppressionWithResponseHandler:
    (void (^)(PKAutomaticPassPresentationSuppressionResult result))responseHandler
{
    void (^answer)(PKAutomaticPassPresentationSuppressionResult) = [responseHandler copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (answer)
            answer(PKAutomaticPassPresentationSuppressionResultNotSupported);
    });
    return 0;
}

+ (void)endAutomaticPassPresentationSuppressionWithRequestToken:(PKSuppressionRequestToken)requestToken
{
    (void)requestToken;
}

- (NSArray *)passesOfType:(PKPassType)passType
{
    NSMutableArray *matching = [NSMutableArray array];
    for (PKPass *pass in [(id)self passes]) {
        if (passType == PKPassTypeAny || pass.passType == passType)
            [matching addObject:pass];
    }
    return matching;
}

- (NSSet *)passesWithReaderIdentifier:(NSString *)readerIdentifier
{
    (void)readerIdentifier;
    return [NSSet set];
}

- (NSArray *)remotePaymentPasses
{
    return @[];
}

- (NSArray *)remoteSecureElementPasses
{
    return @[];
}

- (BOOL)isSecureElementPassActivationAvailable
{
    return NO;
}

- (void)addPasses:(NSArray *)passes withCompletionHandler:(void (^)(PKPassLibraryAddPassesStatus status))completion
{
    void (^done)(PKPassLibraryAddPassesStatus) = [completion copy];
    if (passes.count == 0) {
        if (done)
            done(PKPassLibraryDidAddPasses);
        return;
    }
    NSArray *offered = [passes copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *presenter = revenant_wallet_presenter();
        if (![PKPassLibrary isPassLibraryAvailable] || !presenter) {
            if (done)
                done(PKPassLibraryDidCancelAddPasses);
            return;
        }
        PKAddPassesViewController *controller = [[PKAddPassesViewController alloc] initWithPasses:offered];
        if (!controller) {
            if (done)
                done(PKPassLibraryDidCancelAddPasses);
            return;
        }
        RevenantAddPassesChain *chain = objc_getAssociatedObject(controller, &revenant_chain_key);
        chain.completion = done ?: ^(PKPassLibraryAddPassesStatus status) {};
        [presenter presentViewController:controller animated:YES completion:nil];
    });
}

- (PKPassLibraryAuthorizationStatus)authorizationStatusForCapability:(PKPassLibraryCapability)capability
{
    (void)capability;
    return PKPassLibraryAuthorizationStatusNotDetermined;
}

- (void)requestAuthorizationForCapability:(PKPassLibraryCapability)capability
                                   completion:(void (^)(PKPassLibraryAuthorizationStatus status))completion
{
    (void)capability;
    if (completion) {
        completion(PKPassLibraryAuthorizationStatusNotDetermined);
    }
}

- (void)openPaymentSetup
{
}

- (BOOL)presentPaymentPass:(PKPaymentPass *)paymentPass
{
    (void)paymentPass;
    return NO;
}

- (id)initWithPasses:(NSArray *)passes
{
    if (passes.count == 0)
        return nil;
    id controller = [(id)self initWithPass:passes.firstObject];
    if (!controller)
        return nil;
    RevenantAddPassesChain *chain = [[RevenantAddPassesChain alloc] init];
    chain.passes = [passes copy];
    chain.remaining = [[passes subarrayWithRange:NSMakeRange(1, passes.count - 1)] mutableCopy];
    chain.first = controller;
    revenant_chain_attach(controller, chain);
    return controller;
}

- (id)initWithIssuerData:(NSData *)issuerData
               signature:(NSData *)signature
                   error:(NSError **)error
{
    (void)issuerData;
    (void)signature;
    if (error) {
        *error = RevenantPassKitNoHardwareError();
    }
    return nil;
}

- (BOOL)isRemotePass
{
    return NO;
}

- (NSString *)deviceName
{
    return nil;
}

- (PKSecureElementPass *)secureElementPass
{
    return nil;
}

- (PKPaymentPass *)paymentPass
{
    return nil;
}

@end

static BOOL revenant_wallet_has_member(Class target, SEL selector, BOOL classMethod)
{
    Method member = classMethod ? class_getClassMethod(target, selector) : class_getInstanceMethod(target, selector);
    if (!member)
        return NO;
    const char *types = method_getTypeEncoding(member);
    return types && *types;
}

static void revenant_wallet_install(Class target, SEL selector, BOOL classMethod)
{
    if (revenant_wallet_has_member(target, selector, classMethod))
        return;
    Class source = [RevenantWalletMethods class];
    Method ours = classMethod ? class_getClassMethod(source, selector) : class_getInstanceMethod(source, selector);
    Class cls = classMethod ? object_getClass(target) : target;
    class_replaceMethod(cls, selector, method_getImplementation(ours), method_getTypeEncoding(ours));
}

REVENANT_SETUP(start, revenant_wallet_start)
{
    Class controller = [PKAddPassesViewController class];
    Class library = [PKPassLibrary class];
    Class pass = [PKPass class];
    if (!revenant_wallet_has_member(controller, @selector(initWithPasses:), NO)) {
        Method setter = class_getInstanceMethod(controller, @selector(setDelegate:));
        Method getter = class_getInstanceMethod(controller, @selector(delegate));
        revenant_system_set_delegate = (void (*)(id, SEL, id))method_getImplementation(setter);
        revenant_system_delegate = (id (*)(id, SEL))method_getImplementation(getter);
        method_setImplementation(setter, (IMP)revenant_set_delegate);
        method_setImplementation(getter, (IMP)revenant_delegate);
    }
    revenant_wallet_install(controller, @selector(canAddPasses), YES);
    revenant_wallet_install(controller, @selector(initWithPasses:), NO);
    revenant_wallet_install(controller, @selector(initWithIssuerData:signature:error:), NO);
    revenant_wallet_install(library, @selector(isSuppressingAutomaticPassPresentation), YES);
    revenant_wallet_install(library, @selector(requestAutomaticPassPresentationSuppressionWithResponseHandler:), YES);
    revenant_wallet_install(library, @selector(endAutomaticPassPresentationSuppressionWithRequestToken:), YES);
    revenant_wallet_install(library, @selector(passesOfType:), NO);
    revenant_wallet_install(library, @selector(passesWithReaderIdentifier:), NO);
    revenant_wallet_install(library, @selector(remotePaymentPasses), NO);
    revenant_wallet_install(library, @selector(remoteSecureElementPasses), NO);
    revenant_wallet_install(library, @selector(isSecureElementPassActivationAvailable), NO);
    revenant_wallet_install(library, @selector(addPasses:withCompletionHandler:), NO);
    revenant_wallet_install(library, @selector(authorizationStatusForCapability:), NO);
    revenant_wallet_install(library, @selector(requestAuthorizationForCapability:completion:), NO);
    revenant_wallet_install(library, @selector(openPaymentSetup), NO);
    revenant_wallet_install(library, @selector(presentPaymentPass:), NO);
    revenant_wallet_install(pass, @selector(isRemotePass), NO);
    revenant_wallet_install(pass, @selector(deviceName), NO);
    revenant_wallet_install(pass, @selector(secureElementPass), NO);
    revenant_wallet_install(pass, @selector(paymentPass), NO);
}
