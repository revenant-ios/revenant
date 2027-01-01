#import "../app/revenant_check.h"
#import <WatchConnectivity/WatchConnectivity.h>

@interface RevenantWatchConnectivityCaseDelegate : NSObject <WCSessionDelegate>
@property (nonatomic, strong) dispatch_semaphore_t finished;
@property (nonatomic, strong) NSError *transferError;
@end

@implementation RevenantWatchConnectivityCaseDelegate

- (void)session:(WCSession *)session activationDidCompleteWithState:(WCSessionActivationState)activationState error:(NSError *)error
{
}

- (void)session:(WCSession *)session didFinishUserInfoTransfer:(WCSessionUserInfoTransfer *)userInfoTransfer error:(NSError *)error
{
    self.transferError = error;
    dispatch_semaphore_signal(self.finished);
}

@end

REVENANT_CASE(watch_connectivity)
{
    revenant_expect_true(@"WCSession is not supported on an iOS 6 device", ([WCSession isSupported] == NO) != (BOOL)negative, @"isSupported is YES");

    WCSession *session = [WCSession defaultSession];
    revenant_expect_true(@"the default session is one object", (session != nil && session == [WCSession defaultSession]) != (BOOL)negative, @"defaultSession differs");
    revenant_expect_integer(@"the session is not activated", session.activationState, negative ? 2 : WCSessionActivationStateNotActivated);
    revenant_expect_true(@"the session is not reachable", session.reachable == (BOOL)negative, @"reachable");

    RevenantWatchConnectivityCaseDelegate *delegate = [[RevenantWatchConnectivityCaseDelegate alloc] init];
    delegate.finished = dispatch_semaphore_create(0);
    session.delegate = delegate;
    WCSessionUserInfoTransfer *transfer = [session transferUserInfo:@{@"key": @"value"}];
    revenant_expect_true(@"the user info transfer returns an object that is not transferring", (transfer != nil && !transfer.transferring) != (BOOL)negative, @"transfer is nil or transferring");
    long waited = dispatch_semaphore_wait(delegate.finished, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    revenant_expect_true(@"the delegate reports the transfer completion", (waited == 0) != (BOOL)negative, @"no completion within 10 seconds");
    revenant_expect_string(@"the transfer error is in WCErrorDomain", delegate.transferError.domain ?: @"nil", negative ? @"NSCocoaErrorDomain" : @"WCErrorDomain");
    revenant_expect_integer(@"the transfer error is session not supported", delegate.transferError.code, WCErrorCodeSessionNotSupported);

    dispatch_semaphore_t answered = dispatch_semaphore_create(0);
    __block NSError *messageError = nil;
    [session sendMessage:@{@"ping": @1} replyHandler:nil errorHandler:^(NSError *error) {
        messageError = error;
        dispatch_semaphore_signal(answered);
    }];
    waited = dispatch_semaphore_wait(answered, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    revenant_expect_true(@"the message error handler is called", (waited == 0) != (BOOL)negative, @"no error handler call");
    revenant_expect_integer(@"the message error is session not supported", messageError.code, WCErrorCodeSessionNotSupported);

    NSError *updateError = nil;
    BOOL updated = [session updateApplicationContext:@{@"state": @1} error:&updateError];
    revenant_expect_true(@"updating the application context fails", (updated == NO && updateError != nil) != (BOOL)negative, @"update succeeded");
    revenant_expect_integer(@"the update error is session not supported", updateError.code, WCErrorCodeSessionNotSupported);
    session.delegate = nil;
}
