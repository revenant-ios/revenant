#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <Security/Security.h>
#import <objc/runtime.h>

static void RevenantCKAnswerLater(RevenantCKCompletion completion, NSError *error)
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(nil, error);
    });
}

static dispatch_queue_t RevenantCKLane(NSString *containerIdentifier, NSString *environment)
{
    static NSMutableDictionary *lanes;
    @synchronized ([RevenantCKTransport class]) {
        if (!lanes) {
            lanes = [NSMutableDictionary dictionary];
        }
        NSString *key = [NSString stringWithFormat:@"%@/%@", containerIdentifier, environment];
        dispatch_queue_t lane = lanes[key];
        if (!lane) {
            lane = dispatch_queue_create("org.revenant.cloudkit.lane", DISPATCH_QUEUE_SERIAL);
            lanes[key] = lane;
        }
        return lane;
    }
}

static NSURLRequest *RevenantCKURLRequest(NSString *requestPath, NSString *method, NSData *json,
                                          NSString *apiToken, NSString *webToken)
{
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@/%@?ckAPIToken=%@", RevenantCKHost, requestPath,
                             RevenantCKQueryEscape(apiToken)];
    if (webToken) {
        [text appendFormat:@"&ckWebAuthToken=%@", RevenantCKQueryEscape(webToken)];
    }
    NSURL *url = [NSURL URLWithString:text];
    if (!url) {
        return nil;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = json;
    return request;
}

@interface RevenantCKTransport ()
@property (nonatomic, strong) RevenantCKCredentials *credentials;
@end

@implementation RevenantCKTransport

@synthesize containers = _containers;
@synthesize environments = _environments;
@synthesize credentials = _credentials;

+ (instancetype)shared
{
    static RevenantCKTransport *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] initWithCredentials:[RevenantCKCredentials shared]];
    });
    return shared;
}

- (instancetype)initWithCredentials:(RevenantCKCredentials *)credentials
{
    self = [super init];
    if (self) {
        _credentials = credentials;
        _containers = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
                                            valueOptions:NSPointerFunctionsObjectPointerPersonality];
        _environments = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
                                              valueOptions:NSPointerFunctionsObjectPointerPersonality];
    }
    return self;
}

- (void)setContainer:(CKContainer *)container forDatabase:(CKDatabase *)database environment:(NSString *)environment
{
    [self.containers setObject:container forKey:database];
    [self.environments setObject:environment forKey:database];
}

- (NSMapTable *)containerForDatabase
{
    return self.containers;
}

- (NSMapTable *)environmentForDatabase
{
    return self.environments;
}

- (NSString *)environmentForContainer:(CKContainer *)container
{
    id declared = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CKContainerEnvironment"];
    if ([declared isKindOfClass:[NSString class]] &&
        ([declared caseInsensitiveCompare:@"Production"] == NSOrderedSame ||
         [declared caseInsensitiveCompare:@"production"] == NSOrderedSame)) {
        return RevenantCKProductionEnvironment;
    }
    return RevenantCKDevelopmentEnvironment;
}

- (void)performContainer:(CKContainer *)container
                database:(CKDatabase *)database
             environment:(NSString *)environment
                  method:(NSString *)method
                    path:(NSString *)path
                    body:(NSDictionary *)body
              completion:(RevenantCKCompletion)completion
{
    if (!completion) {
        return;
    }
    NSString *identifier = container.containerIdentifier;
    if (!identifier.length) {
        RevenantCKAnswerLater(completion, RevenantCKBadContainer(nil));
        return;
    }
    if (!database) {
        RevenantCKAnswerLater(completion, RevenantCKError(CKErrorInvalidArguments, @"The request names no database", nil));
        return;
    }
    NSString *apiToken = [self.credentials apiTokenForContainer:identifier];
    if (!apiToken) {
        RevenantCKAnswerLater(completion, RevenantCKNotAuthenticated());
        return;
    }
    NSData *json = nil;
    if (body) {
        NSError *encodeError = nil;
        json = [NSJSONSerialization dataWithJSONObject:body options:0 error:&encodeError];
        if (!json) {
            RevenantCKAnswerLater(completion, RevenantCKError(CKErrorInvalidArguments, @"The request is not JSON", nil));
            return;
        }
    }
    NSString *scope = RevenantCKDatabaseScopeName(database);
    NSString *requestPath = RevenantCKRequestPath(identifier, environment, scope, path);
    if ([scope isEqualToString:@"public"]) {
        NSURLRequest *request = RevenantCKURLRequest(requestPath, method, json, apiToken, nil);
        if (!request) {
            RevenantCKAnswerLater(completion, RevenantCKError(CKErrorInvalidArguments, @"The path is not a URL", nil));
            return;
        }
        [self send:request completion:^(id payload, NSError *error) {
            completion(error ? nil : payload, error);
        }];
        return;
    }
    dispatch_async(RevenantCKLane(identifier, environment), ^{
        NSString *webToken = [self.credentials webAuthTokenForContainer:identifier environment:environment];
        NSURLRequest *request = RevenantCKURLRequest(requestPath, method, json, apiToken, webToken);
        if (!request) {
            RevenantCKAnswerLater(completion, RevenantCKError(CKErrorInvalidArguments, @"The path is not a URL", nil));
            return;
        }
        dispatch_semaphore_t answered = dispatch_semaphore_create(0);
        __block id answer = nil;
        __block NSError *failure = nil;
        [self sendAnswer:request completion:^(id payload, NSInteger status, NSError *error) {
            answer = payload;
            failure = error;
            if (webToken) {
                [self rotateWebAuthToken:payload status:status error:error container:identifier environment:environment];
            }
            dispatch_semaphore_signal(answered);
        }];
        dispatch_semaphore_wait(answered, DISPATCH_TIME_FOREVER);
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            completion(failure ? nil : answer, failure);
        });
    });
}

- (void)rotateWebAuthToken:(id)payload status:(NSInteger)status error:(NSError *)error
                 container:(NSString *)identifier environment:(NSString *)environment
{
    RevenantCKCredentials *credentials = self.credentials;
    if ((status == 401 || status == 421) && error) {
        int32_t removed = [credentials setWebAuthToken:nil forContainer:identifier environment:environment];
        if (removed != errSecSuccess) {
            NSLog(@"CloudKit: the web auth token the server refused could not be deleted, OSStatus %d", (int)removed);
        }
        return;
    }
    NSString *next = [payload isKindOfClass:[NSDictionary class]] ? payload[@"ckWebAuthToken"] : nil;
    if ([next isKindOfClass:[NSString class]] && next.length) {
        int32_t stored = [credentials setWebAuthToken:next forContainer:identifier environment:environment];
        if (stored != errSecSuccess) {
            NSLog(@"CloudKit: the web auth token the server returned could not be stored, OSStatus %d; the previous token is kept, and the next request is refused if the server has used it up", (int)stored);
        }
    }
}

NSString *RevenantCKDatabaseScopeName(CKDatabase *database)
{
    CKDatabaseScope scope = database.databaseScope;
    return (scope == CKDatabaseScopePublic) ? @"public"
           : (scope == CKDatabaseScopeShared) ? @"shared" : @"private";
}

NSString *RevenantCKRequestPath(NSString *containerIdentifier, NSString *environment, NSString *scope, NSString *path)
{
    return [NSString stringWithFormat:@"database/1/%@/%@/%@/%@", containerIdentifier, environment, scope, path];
}

- (void)send:(NSURLRequest *)request completion:(void (^)(id payload, NSError *error))completion
{
    [self sendAnswer:request completion:^(id payload, NSInteger status, NSError *error) {
        completion(payload, error);
    }];
}

- (void)sendAnswer:(NSURLRequest *)request completion:(void (^)(id payload, NSInteger status, NSError *error))completion
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
    });
    [NSURLConnection sendAsynchronousRequest:request queue:queue
                           completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        if (error) {
            completion(nil, 0, RevenantCKTransportError(error));
            return;
        }
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        id payload = nil;
        if (data.length) {
            NSError *decoded = nil;
            payload = [NSJSONSerialization JSONObjectWithData:data options:0 error:&decoded];
            if (!payload && status < 400) {
                completion(nil, status, RevenantCKTransportError(decoded));
                return;
            }
        }
        NSDictionary *document = [payload isKindOfClass:[NSDictionary class]] ? payload : nil;
        if (status == 421 && !document[@"serverErrorCode"]) {
            NSMutableDictionary *named = [document mutableCopy] ?: [NSMutableDictionary dictionary];
            named[@"serverErrorCode"] = @"AUTHENTICATION_REQUIRED";
            document = named;
        }
        if (status >= 400) {
            completion(document, status, RevenantCKErrorFromPayload(document, nil));
            return;
        }
        completion(payload, status, nil);
    }];
}

@end
