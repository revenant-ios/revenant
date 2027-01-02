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
        UIViewController *presenter = self.first.presentingViewController;
        if (presenter)
            [presenter dismissViewControllerAnimated:YES completion:^{
                done(status);
            }];
        else
            done(status);
        return;
    }
    if ([self.appDelegate respondsToSelector:@selector(addPassesViewControllerDidFinish:)]) {
        id <PKAddPassesViewControllerDelegate> appDelegate = self.appDelegate;
        PKAddPassesViewController *first = self.first;
        if (first.presentedViewController)
            [first dismissViewControllerAnimated:NO completion:^{
                [appDelegate addPassesViewControllerDidFinish:first];
            }];
        else
            [appDelegate addPassesViewControllerDidFinish:first];
    }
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

@implementation PKAddPassesViewController (RevenantWallet)

+ (BOOL)canAddPasses
{
    return [PKPassLibrary isPassLibraryAvailable];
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

@end

@implementation PKPassLibrary (RevenantWallet)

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

@end

@implementation PKPass (RevenantWallet)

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

REVENANT_SETUP(load, revenant_wallet_load)
{
    if (class_getInstanceMethod([PKAddPassesViewController class], @selector(initWithPasses:)))
        return;
    Class controller = [PKAddPassesViewController class];
    Method setter = class_getInstanceMethod(controller, @selector(setDelegate:));
    Method getter = class_getInstanceMethod(controller, @selector(delegate));
    revenant_system_set_delegate = (void (*)(id, SEL, id))method_getImplementation(setter);
    revenant_system_delegate = (id (*)(id, SEL))method_getImplementation(getter);
    method_setImplementation(setter, (IMP)revenant_set_delegate);
    method_setImplementation(getter, (IMP)revenant_delegate);
}
