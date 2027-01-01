#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <objc/runtime.h>

@implementation RevenantCKTransport

@synthesize containers = _containers;
@synthesize environments = _environments;

+ (instancetype)shared
{
    static RevenantCKTransport *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[self alloc] init];
        shared->_containers = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
                                                   valueOptions:NSPointerFunctionsObjectPointerPersonality];
        shared->_environments = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsObjectPointerPersonality
                                                      valueOptions:NSPointerFunctionsObjectPointerPersonality];
    });
    return shared;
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
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            completion(nil, RevenantCKBadContainer(nil));
        });
        return;
    }
    NSError *error = nil;
    NSString *token = [[RevenantCKCredentials shared] tokenForContainer:identifier error:&error];
    if (!token) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            completion(nil, error ?: RevenantCKNotAuthenticated());
        });
        return;
    }
    if (!database) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            completion(nil, RevenantCKError(CKErrorInvalidArguments, @"The request names no database", nil));
        });
        return;
    }
    NSString *requestPath = RevenantCKRequestPath(identifier, environment, RevenantCKDatabaseScopeName(database), path);
    NSURL *url = [NSURL URLWithString:[RevenantCKHost stringByAppendingFormat:@"/%@", requestPath]];
    if (!url) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            completion(nil, RevenantCKError(CKErrorInvalidArguments, @"The path is not a URL", nil));
        });
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = method;
    [request setValue:[NSString stringWithFormat:@"Bearer %@", token] forHTTPHeaderField:@"Authorization"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:identifier forHTTPHeaderField:@"X-CloudKit-Container"];
    if (body) {
        NSError *encoded = nil;
        NSData *json = [NSJSONSerialization dataWithJSONObject:body options:0 error:&encoded];
        if (!json) {
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                completion(nil, RevenantCKError(CKErrorInvalidArguments, @"The request is not JSON", nil));
            });
            return;
        }
        request.HTTPBody = json;
    }
    [self send:request completion:completion];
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

- (void)send:(NSURLRequest *)request completion:(RevenantCKCompletion)completion
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
    });
    [NSURLConnection sendAsynchronousRequest:request queue:queue
                           completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        if (error) {
            completion(nil, RevenantCKTransportError(error));
            return;
        }
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        id payload = nil;
        if (data.length) {
            NSError *decoded = nil;
            payload = [NSJSONSerialization JSONObjectWithData:data options:0 error:&decoded];
            if (!payload && status < 400) {
                completion(nil, RevenantCKTransportError(decoded));
                return;
            }
        }
        if (status >= 400) {
            completion(nil, RevenantCKErrorFromPayload([payload isKindOfClass:[NSDictionary class]] ? payload : nil, nil));
            return;
        }
        completion(payload, nil);
    }];
}


@end
