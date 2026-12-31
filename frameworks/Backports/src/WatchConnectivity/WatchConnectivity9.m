#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <WatchConnectivity/WatchConnectivity.h>

NSString *const BACKPORT_IMPL(WCErrorDomain) = @"WCErrorDomain";

static NSError *RevenantWatchConnectivityNotSupported(void)
{
    return [NSError errorWithDomain:BACKPORT_IMPL(WCErrorDomain) code:WCErrorCodeSessionNotSupported userInfo:nil];
}

@interface WCSessionFile ()
@property (nonatomic, readwrite) NSURL *fileURL;
@property (nonatomic, readwrite, copy, nullable) NSDictionary<NSString *, id> *metadata;
@end

@implementation WCSessionFile
@synthesize fileURL = _fileURL;
@synthesize metadata = _metadata;

- (instancetype)initWithFileURL:(NSURL *)fileURL metadata:(NSDictionary<NSString *, id> *)metadata
{
    if ((self = [super init])) {
        _fileURL = fileURL;
        _metadata = [metadata copy];
    }
    return self;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSURL *fileURL = [coder decodeObjectOfClass:[NSURL class] forKey:@"fileURL"];
    NSDictionary *metadata = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSDictionary class], [NSString class], [NSNumber class], [NSDate class], [NSData class], [NSArray class], nil] forKey:@"metadata"];
    return [self initWithFileURL:fileURL metadata:metadata];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_fileURL forKey:@"fileURL"];
    [coder encodeObject:_metadata forKey:@"metadata"];
}

@end

@interface WCSessionFileTransfer ()
@property (nonatomic, readwrite) WCSessionFile *file;
@end

@interface WCSessionUserInfoTransfer ()
@property (nonatomic, readwrite) BOOL currentComplicationInfo;
@end

@implementation WCSessionFileTransfer
@synthesize file = _file;

- (instancetype)initWithFile:(WCSessionFile *)file
{
    if ((self = [super init])) {
        _file = file;
    }
    return self;
}

- (NSProgress *)progress
{
    return nil;
}

- (BOOL)isTransferring
{
    return NO;
}

- (void)cancel
{
}

@end

@interface WCSessionUserInfoTransfer () <NSSecureCoding>
@property (nonatomic, readwrite, copy) NSDictionary<NSString *, id> *userInfo;
@end

@implementation WCSessionUserInfoTransfer
@synthesize userInfo = _userInfo;
@synthesize currentComplicationInfo = _currentComplicationInfo;

- (instancetype)initWithUserInfo:(NSDictionary<NSString *, id> *)userInfo currentComplicationInfo:(BOOL)currentComplicationInfo
{
    if ((self = [super init])) {
        _userInfo = [userInfo copy];
        _currentComplicationInfo = currentComplicationInfo;
    }
    return self;
}

- (BOOL)isCurrentComplicationInfo
{
    return _currentComplicationInfo;
}

- (BOOL)isTransferring
{
    return NO;
}

- (void)cancel
{
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _userInfo = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSDictionary class], [NSString class], [NSNumber class], [NSDate class], [NSData class], [NSArray class], nil] forKey:@"userInfo"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_userInfo forKey:@"userInfo"];
}

@end

@implementation WCSession {
    dispatch_queue_t _queue;
}

@synthesize delegate = _delegate;

+ (BOOL)isSupported
{
    return NO;
}

+ (WCSession *)defaultSession
{
    static WCSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        session = [[self alloc] initWithDefaultSession];
    });
    return session;
}

- (instancetype)initWithDefaultSession
{
    if ((self = [super init])) {
        _queue = dispatch_queue_create("org.revenant.watchconnectivity.delegate", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)activateSession
{
    id<WCSessionDelegate> delegate = self.delegate;
    if (!delegate)
        return;
    NSError *error = RevenantWatchConnectivityNotSupported();
    dispatch_async(_queue, ^{
        [delegate session:self activationDidCompleteWithState:WCSessionActivationStateNotActivated error:error];
    });
}

- (WCSessionActivationState)activationState
{
    return WCSessionActivationStateNotActivated;
}

- (BOOL)hasContentPending
{
    return NO;
}

- (BOOL)isPaired
{
    return NO;
}

- (BOOL)isWatchAppInstalled
{
    return NO;
}

- (BOOL)isComplicationEnabled
{
    return NO;
}

- (NSUInteger)remainingComplicationUserInfoTransfers
{
    return 0;
}

- (NSURL *)watchDirectoryURL
{
    return nil;
}

- (BOOL)isReachable
{
    return NO;
}

- (void)sendMessage:(NSDictionary<NSString *, id> *)message replyHandler:(void (^)(NSDictionary<NSString *, id> *))replyHandler errorHandler:(void (^)(NSError *))errorHandler
{
    if (errorHandler) {
        NSError *error = RevenantWatchConnectivityNotSupported();
        dispatch_async(_queue, ^{
            errorHandler(error);
        });
    }
}

- (void)sendMessageData:(NSData *)data replyHandler:(void (^)(NSData *))replyHandler errorHandler:(void (^)(NSError *))errorHandler
{
    if (errorHandler) {
        NSError *error = RevenantWatchConnectivityNotSupported();
        dispatch_async(_queue, ^{
            errorHandler(error);
        });
    }
}

- (NSDictionary<NSString *, id> *)applicationContext
{
    return @{};
}

- (BOOL)updateApplicationContext:(NSDictionary<NSString *, id> *)applicationContext error:(NSError **)error
{
    if (error)
        *error = RevenantWatchConnectivityNotSupported();
    return NO;
}

- (NSDictionary<NSString *, id> *)receivedApplicationContext
{
    return @{};
}

- (void)failUserInfoTransfer:(WCSessionUserInfoTransfer *)transfer
{
    id<WCSessionDelegate> delegate = self.delegate;
    if (!delegate || ![delegate respondsToSelector:@selector(session:didFinishUserInfoTransfer:error:)])
        return;
    NSError *error = RevenantWatchConnectivityNotSupported();
    dispatch_async(_queue, ^{
        [delegate session:self didFinishUserInfoTransfer:transfer error:error];
    });
}

- (WCSessionUserInfoTransfer *)transferUserInfo:(NSDictionary<NSString *, id> *)userInfo
{
    WCSessionUserInfoTransfer *transfer = [[WCSessionUserInfoTransfer alloc] initWithUserInfo:userInfo currentComplicationInfo:NO];
    [self failUserInfoTransfer:transfer];
    return transfer;
}

- (WCSessionUserInfoTransfer *)transferCurrentComplicationUserInfo:(NSDictionary<NSString *, id> *)userInfo
{
    WCSessionUserInfoTransfer *transfer = [[WCSessionUserInfoTransfer alloc] initWithUserInfo:userInfo currentComplicationInfo:YES];
    [self failUserInfoTransfer:transfer];
    return transfer;
}

- (NSArray<WCSessionUserInfoTransfer *> *)outstandingUserInfoTransfers
{
    return @[];
}

- (WCSessionFileTransfer *)transferFile:(NSURL *)file metadata:(NSDictionary<NSString *, id> *)metadata
{
    WCSessionFileTransfer *transfer = [[WCSessionFileTransfer alloc] initWithFile:[[WCSessionFile alloc] initWithFileURL:file metadata:metadata]];
    id<WCSessionDelegate> delegate = self.delegate;
    if (delegate && [delegate respondsToSelector:@selector(session:didFinishFileTransfer:error:)]) {
        NSError *error = RevenantWatchConnectivityNotSupported();
        dispatch_async(_queue, ^{
            [delegate session:self didFinishFileTransfer:transfer error:error];
        });
    }
    return transfer;
}

- (NSArray<WCSessionFileTransfer *> *)outstandingFileTransfers
{
    return @[];
}

@end
