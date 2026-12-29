#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <stdatomic.h>
#include <sys/sysctl.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

NSURLSessionConfiguration *revenant_task_configuration(NSURLSessionTask *task);

static char RevenantCookieLedgerKey;
static NSDate *revenant_ledger_origin;

static NSString *revenant_cookie_key(NSHTTPCookie *cookie)
{
    return [NSString stringWithFormat:@"%@\n%@\n%@", cookie.name, cookie.domain.lowercaseString, cookie.path ?: @"/"];
}

static void revenant_ledger_record(NSHTTPCookieStorage *storage, NSDate *seen)
{
    NSMutableDictionary *ledger = objc_getAssociatedObject(storage, &RevenantCookieLedgerKey);
    if (!ledger) {
        ledger = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(storage, &RevenantCookieLedgerKey, ledger, OBJC_ASSOCIATION_RETAIN);
    }
    NSMutableSet *current = [NSMutableSet set];
    for (NSHTTPCookie *cookie in storage.cookies) {
        NSString *key = revenant_cookie_key(cookie);
        [current addObject:key];
        if (!ledger[key])
            ledger[key] = seen;
    }
    for (NSString *key in [ledger allKeys]) {
        if (![current containsObject:key])
            [ledger removeObjectForKey:key];
    }
}

static NSDate *revenant_cookie_created(NSHTTPCookieStorage *storage, NSHTTPCookie *cookie)
{
    id created = cookie.properties[@"Created"];
    if ([created isKindOfClass:[NSNumber class]] || ([created isKindOfClass:[NSString class]] && [created length]))
        return [NSDate dateWithTimeIntervalSinceReferenceDate:[created doubleValue]];
    @synchronized ([NSHTTPCookieStorage class]) {
        NSMutableDictionary *ledger = objc_getAssociatedObject(storage, &RevenantCookieLedgerKey);
        return ledger[revenant_cookie_key(cookie)] ?: revenant_ledger_origin;
    }
}

static NSHTTPCookieStorage *(*revenant_shared_storage)(id, SEL);
static atomic_bool revenant_ledger_started;

static NSDate *revenant_process_start(void)
{
    struct kinfo_proc process;
    size_t size = sizeof process;
    int name[] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(name, sizeof name / sizeof *name, &process, &size, NULL, 0) != 0 || size == 0)
        return [NSDate date];
    struct timeval start = process.kp_proc.p_starttime;
    return [NSDate dateWithTimeIntervalSince1970:start.tv_sec + start.tv_usec / 1e6];
}

static void revenant_cookie_ledger_start(NSHTTPCookieStorage *storage)
{
    @synchronized ([NSHTTPCookieStorage class]) {
        if (atomic_load_explicit(&revenant_ledger_started, memory_order_relaxed))
            return;
        atomic_store_explicit(&revenant_ledger_started, true, memory_order_release);
        revenant_ledger_origin = revenant_process_start();
        revenant_ledger_record(storage, revenant_ledger_origin);
        [[NSNotificationCenter defaultCenter] addObserverForName:NSHTTPCookieManagerCookiesChangedNotification object:nil queue:nil usingBlock:^(NSNotification *note) {
            if ([note.object isKindOfClass:[NSHTTPCookieStorage class]]) {
                @synchronized ([NSHTTPCookieStorage class]) {
                    revenant_ledger_record(note.object, [NSDate date]);
                }
            }
        }];
    }
}

static NSHTTPCookieStorage *revenant_shared_cookie_storage(id self, SEL _cmd)
{
    NSHTTPCookieStorage *storage = revenant_shared_storage(self, _cmd);
    if (storage && !atomic_load_explicit(&revenant_ledger_started, memory_order_acquire))
        revenant_cookie_ledger_start(storage);
    return storage;
}

__attribute__((constructor)) static void revenant_cookie_ledger_install(void)
{
    Method shared = class_getClassMethod([NSHTTPCookieStorage class], @selector(sharedHTTPCookieStorage));
    revenant_shared_storage = (NSHTTPCookieStorage *(*)(id, SEL))method_getImplementation(shared);
    method_setImplementation(shared, (IMP)revenant_shared_cookie_storage);
}

@implementation NSHTTPCookieStorage (RevenantTask8)

- (void)removeCookiesSinceDate:(NSDate *)date
{
    for (NSHTTPCookie *cookie in [self.cookies copy]) {
        NSDate *created = revenant_cookie_created(self, cookie);
        if (!created || [created compare:date] != NSOrderedAscending)
            [self deleteCookie:cookie];
    }
}

- (void)storeCookies:(NSArray<NSHTTPCookie *> *)cookies forTask:(NSURLSessionTask *)task
{
    NSURLRequest *request = task.currentRequest ?: task.originalRequest;
    if (revenant_task_configuration(task).HTTPCookieAcceptPolicy == NSHTTPCookieAcceptPolicyNever || !request.URL)
        return;
    [self setCookies:cookies forURL:request.URL mainDocumentURL:request.mainDocumentURL];
}

- (void)getCookiesForTask:(NSURLSessionTask *)task completionHandler:(void (^)(NSArray<NSHTTPCookie *> *cookies))completionHandler
{
    NSURLSessionConfiguration *configuration = revenant_task_configuration(task);
    NSURLRequest *request = task.currentRequest ?: task.originalRequest;
    NSArray *cookies = nil;
    if (configuration.HTTPCookieAcceptPolicy != NSHTTPCookieAcceptPolicyNever && configuration.HTTPShouldSetCookies && request.URL)
        cookies = [self cookiesForURL:request.URL];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completionHandler(cookies);
    });
}

@end
