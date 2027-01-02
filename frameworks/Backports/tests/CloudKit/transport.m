#import "RevenantCloudKit.h"
#import "../runtime/app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <stdio.h>

static int failures;
static int checks;

static void expect(BOOL ok, const char *name)
{
    checks++;
    if (!ok) {
        failures++;
        printf("FAIL %s\n", name);
    }
}

static NSString *const Container = @"iCloud.org.revenant.test";
static NSString *const Account = @"iCloud.org.revenant.test/development";
static NSString *const FirstToken = @"first+/=token";
static const int32_t StoreFailure = -36;

@interface TransportStore : NSObject <RevenantCKWebAuthStore>
@property (nonatomic, strong) NSMutableDictionary *tokens;
@property (nonatomic, assign) int32_t failure;
@end

@implementation TransportStore

@synthesize tokens = _tokens;
@synthesize failure = _failure;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _tokens = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSString *)tokenForAccount:(NSString *)account
{
    return self.tokens[account];
}

- (int32_t)setToken:(NSString *)token forAccount:(NSString *)account
{
    if (self.failure) {
        return self.failure;
    }
    if (token) {
        self.tokens[account] = token;
    } else {
        [self.tokens removeObjectForKey:account];
    }
    return 0;
}

@end

@interface TransportServer : NSObject
@property (nonatomic, copy) NSString *acceptedToken;
@property (nonatomic, strong) NSMutableArray *script;
@property (nonatomic, assign) NSUInteger rotations;
@property (nonatomic, assign) NSUInteger arrivals;
- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request;
@end

@implementation TransportServer

@synthesize acceptedToken = _acceptedToken;
@synthesize script = _script;
@synthesize rotations = _rotations;
@synthesize arrivals = _arrivals;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _acceptedToken = FirstToken;
        _script = [NSMutableArray array];
    }
    return self;
}

static NSString *EscapedToken(NSString *token)
{
    NSString *text = [token stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    text = [text stringByReplacingOccurrencesOfString:@"/" withString:@"%2F"];
    return [text stringByReplacingOccurrencesOfString:@"=" withString:@"%3D"];
}

- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request
{
    @synchronized (self) {
        self.arrivals++;
        NSString *scripted = self.script.firstObject;
        if (scripted) {
            [self.script removeObjectAtIndex:0];
        }
        if ([scripted isEqualToString:@"close"]) {
            return [RevenantLoopbackResponse responseThatClosesWithoutAnswer];
        }
        if ([scripted isEqualToString:@"503"]) {
            return [RevenantLoopbackResponse responseWithStatus:503 body:[NSJSONSerialization dataWithJSONObject:
                     @{@"serverErrorCode": @"TRY_AGAIN_LATER", @"reason": @"try again"} options:0 error:NULL]];
        }
        NSString *suffix = [NSString stringWithFormat:@"ckWebAuthToken=%@", EscapedToken(self.acceptedToken)];
        BOOL accepted = ![scripted isEqualToString:@"refuse"] && [request.path hasSuffix:suffix];
        if (!accepted) {
            return [RevenantLoopbackResponse responseWithStatus:421 body:[NSJSONSerialization dataWithJSONObject:
                     @{@"serverErrorCode": @"AUTHENTICATION_REQUIRED", @"reason": @"request needs authorization",
                       @"redirectURL": @"https://icloud.example.invalid/signin"} options:0 error:NULL]];
        }
        self.rotations++;
        NSString *next = [NSString stringWithFormat:@"rotated-%lu+/=", (unsigned long)self.rotations];
        self.acceptedToken = next;
        return [RevenantLoopbackResponse responseWithStatus:200 body:[NSJSONSerialization dataWithJSONObject:
                 @{@"records": @[], @"ckWebAuthToken": next} options:0 error:NULL]];
    }
}

@end

static BOOL PerformLookup(RevenantCKTransport *transport, NSString *name, id *payload, NSError **error)
{
    CKContainer *container = [CKContainer containerWithIdentifier:Container];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block id answer = nil;
    __block NSError *failure = nil;
    [transport performContainer:container database:[container privateCloudDatabase] environment:@"development"
                         method:@"POST" path:@"records/lookup" body:@{@"records": @[@{@"recordName": name}]}
                     completion:^(id body, NSError *requestError) {
        answer = body;
        failure = requestError;
        dispatch_semaphore_signal(done);
    }];
    BOOL finished = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC)) == 0;
    if (payload) {
        *payload = answer;
    }
    if (error) {
        *error = failure;
    }
    return finished;
}

static RevenantCKTransport *TransportWith(TransportStore *store)
{
    RevenantCKCredentials *credentials = [[RevenantCKCredentials alloc] initWithStore:store];
    return [[RevenantCKTransport alloc] initWithCredentials:credentials];
}

static TransportStore *StoreWithFirstToken(void)
{
    TransportStore *store = [[TransportStore alloc] init];
    store.tokens[Account] = FirstToken;
    return store;
}

static void checkNoAnswer(void)
{
    TransportStore *store = StoreWithFirstToken();
    TransportServer *server = [[TransportServer alloc] init];
    server.script = [@[@"close"] mutableCopy];
    RevenantLoopbackServer *loopback = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [server answer:request];
    }];
    expect([loopback start], "the loopback server starts for the no-answer check");
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:loopback.port];
    RevenantCKTransport *transport = TransportWith(store);

    NSError *error = nil;
    BOOL finished = PerformLookup(transport, @"no-answer", NULL, &error);
    expect(finished && error != nil, "a request that gets no answer fails with an error");
    expect([[store tokenForAccount:Account] isEqualToString:FirstToken],
           "a request that gets no answer keeps the web auth token the server has not refused");

    error = nil;
    id payload = nil;
    finished = PerformLookup(transport, @"after-no-answer", &payload, &error);
    expect(finished && error == nil && payload != nil,
           "the next request after a lost connection uses the kept token and succeeds");
    expect([[store tokenForAccount:Account] isEqualToString:@"rotated-1+/="],
           "the answer to that request replaces the kept token");
    [RevenantLoopbackProtocol unroute];
    [loopback stop];
}

static void checkServerError(void)
{
    TransportStore *store = StoreWithFirstToken();
    TransportServer *server = [[TransportServer alloc] init];
    server.script = [@[@"503"] mutableCopy];
    RevenantLoopbackServer *loopback = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [server answer:request];
    }];
    expect([loopback start], "the loopback server starts for the 503 check");
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:loopback.port];
    RevenantCKTransport *transport = TransportWith(store);

    NSError *error = nil;
    BOOL finished = PerformLookup(transport, @"unavailable", NULL, &error);
    expect(finished && error.code == CKErrorServiceUnavailable,
           "a 503 answers its error, TRY_AGAIN_LATER as CKErrorServiceUnavailable");
    expect([[store tokenForAccount:Account] isEqualToString:FirstToken],
           "a 503 without a new token keeps the web auth token");
    [RevenantLoopbackProtocol unroute];
    [loopback stop];
}

static void checkRefusal(void)
{
    TransportStore *store = StoreWithFirstToken();
    TransportServer *server = [[TransportServer alloc] init];
    server.script = [@[@"refuse"] mutableCopy];
    RevenantLoopbackServer *loopback = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [server answer:request];
    }];
    expect([loopback start], "the loopback server starts for the refusal check");
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:loopback.port];
    RevenantCKTransport *transport = TransportWith(store);

    NSError *error = nil;
    BOOL finished = PerformLookup(transport, @"refused", NULL, &error);
    expect(finished && error.code == CKErrorNotAuthenticated && [error.userInfo[RevenantCKRedirectURLKey] length] > 0,
           "a 421 refusal answers CKErrorNotAuthenticated with the sign-in URL");
    expect([store tokenForAccount:Account] == nil,
           "a refused web auth token is deleted");
    [RevenantLoopbackProtocol unroute];
    [loopback stop];
}

static void checkStoreFailure(void)
{
    TransportStore *store = StoreWithFirstToken();
    store.failure = StoreFailure;
    TransportServer *server = [[TransportServer alloc] init];
    RevenantLoopbackServer *loopback = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [server answer:request];
    }];
    expect([loopback start], "the loopback server starts for the store-failure check");
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:loopback.port];
    RevenantCKTransport *transport = TransportWith(store);

    id payload = nil;
    NSError *error = nil;
    BOOL finished = PerformLookup(transport, @"stored-late", &payload, &error);
    expect(finished && error == nil && payload != nil,
           "an operation the server carried out reports its own success when its token cannot be stored");
    expect(server.rotations == 1, "the server carried the operation out once");
    expect([[store tokenForAccount:Account] isEqualToString:FirstToken],
           "the token the store could not replace stays, so the next request is refused");

    store.failure = 0;
    error = nil;
    finished = PerformLookup(transport, @"refused-next", NULL, &error);
    expect(finished && error.code == CKErrorNotAuthenticated,
           "the next request with the token the server has replaced is refused");
    expect([store tokenForAccount:Account] == nil, "the refusal deletes the token");
    [RevenantLoopbackProtocol unroute];
    [loopback stop];
}

static void checkSecondRequestInCompletion(void)
{
    TransportStore *store = StoreWithFirstToken();
    TransportServer *server = [[TransportServer alloc] init];
    RevenantLoopbackServer *loopback = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [server answer:request];
    }];
    expect([loopback start], "the loopback server starts for the nested-request check");
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:loopback.port];
    RevenantCKTransport *transport = TransportWith(store);

    CKContainer *container = [CKContainer containerWithIdentifier:Container];
    dispatch_semaphore_t outer = dispatch_semaphore_create(0);
    __block BOOL innerFinished = NO;
    __block NSError *innerError = nil;
    [transport performContainer:container database:[container privateCloudDatabase] environment:@"development"
                         method:@"POST" path:@"records/lookup" body:@{@"records": @[@{@"recordName": @"outer"}]}
                     completion:^(id body, NSError *error) {
        innerFinished = PerformLookup(transport, @"inner", NULL, &innerError);
        dispatch_semaphore_signal(outer);
    }];
    dispatch_semaphore_wait(outer, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC));
    expect(innerFinished && innerError == nil,
           "a second private request awaited inside the first one's completion finishes");
    [RevenantLoopbackProtocol unroute];
    [loopback stop];
}

int main(int argc, char *argv[])
{
    @autoreleasepool {
        checkNoAnswer();
        checkServerError();
        checkRefusal();
        checkStoreFailure();
        checkSecondRequestInCompletion();
        printf("TRANSPORT checks=%d failures=%d\n", checks, failures);
    }
    return 0;
}
