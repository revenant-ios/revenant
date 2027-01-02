#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <CommonCrypto/CommonDigest.h>

static NSURL *RevenantCKAssetCacheURL(NSDictionary *document)
{
    id key = document[@"fileChecksum"];
    NSString *text = [key isKindOfClass:[NSString class]] ? key : document[@"downloadURL"];
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *name = [NSMutableString string];
    for (int index = 0; index < CC_SHA256_DIGEST_LENGTH; index++) {
        [name appendFormat:@"%02x", digest[index]];
    }
    NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
    NSString *folder = [caches stringByAppendingPathComponent:@"org.revenant.cloudkit/assets"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    return [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:name]];
}

static unsigned long long RevenantCKFileSize(NSString *path)
{
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    return [attributes[NSFileSize] unsignedLongLongValue];
}

static BOOL RevenantCKTransferURLAllowed(NSURL *url)
{
    if ([url.scheme isEqualToString:@"https"]) {
        return YES;
    }
    return [url.scheme isEqualToString:@"http"] && [RevenantCKHost hasPrefix:@"http:"];
}

@interface RevenantCKAssetTransfer : NSObject <NSURLConnectionDataDelegate>
- (void)startWithAsset:(CKAsset *)asset document:(NSDictionary *)document operation:(CKOperation *)operation
         callbackQueue:(dispatch_queue_t)callbackQueue progress:(void (^)(double fraction))progress
            completion:(void (^)(NSError *error))completion;
@end

@implementation RevenantCKAssetTransfer
{
    CKAsset *_asset;
    NSURL *_destination;
    NSURL *_partial;
    NSOperationQueue *_queue;
    NSFileHandle *_handle;
    NSURLConnection *_connection;
    CKOperation *_operation;
    dispatch_queue_t _callbackQueue;
    void (^_progress)(double fraction);
    void (^_completion)(NSError *error);
    unsigned long long _received;
    unsigned long long _expected;
    BOOL _observing;
    BOOL _finished;
    RevenantCKAssetTransfer *_keepAlive;
}

- (void)startWithAsset:(CKAsset *)asset document:(NSDictionary *)document operation:(CKOperation *)operation
         callbackQueue:(dispatch_queue_t)callbackQueue progress:(void (^)(double fraction))progress
            completion:(void (^)(NSError *error))completion
{
    _asset = asset;
    _operation = operation;
    _callbackQueue = callbackQueue;
    _progress = [progress copy];
    _completion = [completion copy];
    _destination = RevenantCKAssetCacheURL(document);
    _keepAlive = self;
    _queue = [[NSOperationQueue alloc] init];
    _queue.maxConcurrentOperationCount = 1;
    NSURL *url = [document[@"downloadURL"] isKindOfClass:[NSString class]] ? [NSURL URLWithString:document[@"downloadURL"]] : nil;
    if (!url || !RevenantCKTransferURLAllowed(url)) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset answer names no downloadURL this backport may fetch", nil)];
        return;
    }
    id size = document[@"size"];
    if (![size isKindOfClass:[NSNumber class]]) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset answer names no size", nil)];
        return;
    }
    _expected = [size unsignedLongLongValue];
    [_queue addOperationWithBlock:^{
        [self setUpWithURL:url];
    }];
}

- (void)setUpWithURL:(NSURL *)url
{
    if (_operation.isCancelled) {
        [self finishWithError:RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled before an asset was downloaded", nil)];
        return;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    if ([files fileExistsAtPath:_destination.path] && RevenantCKFileSize(_destination.path) == _expected) {
        [self finishWithError:nil];
        return;
    }
    NSString *partialName = [NSString stringWithFormat:@"%@.%@.partial", _destination.lastPathComponent, [[NSUUID UUID] UUIDString]];
    _partial = [_destination.URLByDeletingLastPathComponent URLByAppendingPathComponent:partialName];
    if (![files createFileAtPath:_partial.path contents:nil attributes:nil]) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset file could not be created", nil)];
        return;
    }
    NSError *opened = nil;
    _handle = [NSFileHandle fileHandleForWritingToURL:_partial error:&opened];
    if (!_handle) {
        [self finishWithError:opened ?: RevenantCKError(CKErrorInternalError, @"The asset file could not be opened", nil)];
        return;
    }
    if (_operation) {
        [_operation addObserver:self forKeyPath:@"isCancelled" options:NSKeyValueObservingOptionInitial context:NULL];
        _observing = YES;
    }
    if (_operation.isCancelled) {
        [self finishWithError:RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled during an asset download", nil)];
        return;
    }
    _connection = [[NSURLConnection alloc] initWithRequest:[NSURLRequest requestWithURL:url] delegate:self startImmediately:NO];
    [_connection setDelegateQueue:_queue];
    [_connection start];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if ([keyPath isEqualToString:@"isCancelled"] && _operation.isCancelled) {
        [_queue addOperationWithBlock:^{
            [self finishWithError:RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled during an asset download", nil)];
        }];
    }
}

- (void)finishWithError:(NSError *)error
{
    if (_finished) {
        return;
    }
    _finished = YES;
    [_connection cancel];
    _connection = nil;
    if (_observing) {
        [_operation removeObserver:self forKeyPath:@"isCancelled"];
        _observing = NO;
    }
    [_handle closeFile];
    _handle = nil;
    if (error) {
        if (_partial) {
            [[NSFileManager defaultManager] removeItemAtURL:_partial error:NULL];
        }
    } else {
        RevenantCKAssetSetFileURL(_asset, _destination);
    }
    void (^completion)(NSError *) = _completion;
    _completion = nil;
    _progress = nil;
    dispatch_async(_callbackQueue, ^{
        completion(error);
    });
    _keepAlive = nil;
}

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response
{
    if (_finished) {
        return;
    }
    NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
    if (status >= 400) {
        [self finishWithError:RevenantCKError(CKErrorNetworkFailure,
                                              [NSString stringWithFormat:@"The asset download answered status %ld", (long)status], nil)];
        return;
    }
    if (response.expectedContentLength >= 0 && (unsigned long long)response.expectedContentLength != _expected) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset download is not the size its answer names", nil)];
    }
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data
{
    if (_finished) {
        return;
    }
    _received += data.length;
    if (_received > _expected) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset download is larger than the size its answer names", nil)];
        return;
    }
    @try {
        [_handle writeData:data];
    }
    @catch (NSException *exception) {
        [self finishWithError:RevenantCKError(CKErrorInternalError,
                                              [NSString stringWithFormat:@"The asset file could not be written: %@", exception.reason], nil)];
        return;
    }
    double fraction = (double)_received / (double)_expected;
    if (_progress && fraction < 1.0) {
        void (^progress)(double) = _progress;
        dispatch_async(_callbackQueue, ^{
            progress(fraction);
        });
    }
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection
{
    if (_finished) {
        return;
    }
    [_handle closeFile];
    _handle = nil;
    NSFileManager *files = [NSFileManager defaultManager];
    if (_received != _expected || RevenantCKFileSize(_partial.path) != _expected) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset download ended before the size its answer names", nil)];
        return;
    }
    NSError *placed = nil;
    if ([files fileExistsAtPath:_destination.path]) {
        if (RevenantCKFileSize(_destination.path) == _expected) {
            [files removeItemAtURL:_partial error:NULL];
            [self finishWithError:nil];
            return;
        }
        if (![files replaceItemAtURL:_destination withItemAtURL:_partial backupItemName:nil
                             options:0 resultingItemURL:nil error:&placed]) {
            [self finishWithError:placed ?: RevenantCKError(CKErrorInternalError, @"The asset file could not be replaced", nil)];
            return;
        }
    } else if (![files moveItemAtURL:_partial toURL:_destination error:&placed]) {
        [self finishWithError:placed ?: RevenantCKError(CKErrorInternalError, @"The asset file could not be placed", nil)];
        return;
    }
    [self finishWithError:nil];
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error
{
    [self finishWithError:RevenantCKTransportError(error)];
}

@end

@interface RevenantCKPipeline : NSObject
- (instancetype)initWithRecords:(NSArray<CKRecord *> *)records operation:(CKOperation *)operation
                       progress:(RevenantCKRecordProgress)progress deliver:(RevenantCKRecordDelivery)deliver
                       finished:(void (^)(void))finished;
- (void)start;
@end

@implementation RevenantCKPipeline
{
    NSArray<CKRecord *> *_records;
    CKOperation *_operation;
    RevenantCKRecordProgress _progress;
    RevenantCKRecordDelivery _deliver;
    void (^_finished)(void);
    dispatch_queue_t _queue;
    NSUInteger _index;
    CKRecord *_current;
    NSArray<CKAsset *> *_assets;
    NSUInteger _assetIndex;
}

- (instancetype)initWithRecords:(NSArray<CKRecord *> *)records operation:(CKOperation *)operation
                       progress:(RevenantCKRecordProgress)progress deliver:(RevenantCKRecordDelivery)deliver
                       finished:(void (^)(void))finished
{
    self = [super init];
    if (self) {
        _records = [records copy];
        _operation = operation;
        _progress = [progress copy];
        _deliver = [deliver copy];
        _finished = [finished copy];
        _queue = dispatch_queue_create("org.revenant.cloudkit.callbacks", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)start
{
    dispatch_async(_queue, ^{
        [self run];
    });
}

static NSArray<CKAsset *> *RevenantCKDownloadableAssets(CKRecord *record)
{
    NSMutableArray *assets = [NSMutableArray array];
    NSDictionary *fields = RevenantCKFieldsSnapshot(record);
    for (NSString *key in fields) {
        id value = fields[key];
        for (id item in [value isKindOfClass:[NSArray class]] ? value : @[value]) {
            if ([item isKindOfClass:[CKAsset class]] && !((CKAsset *)item).fileURL && RevenantCKAssetServerDocument(item)) {
                [assets addObject:item];
            }
        }
    }
    return assets;
}

- (void)run
{
    while (_index < _records.count) {
        CKRecord *record = _records[_index];
        if (_operation.isCancelled) {
            _deliver(record, RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled", nil));
            _index++;
            continue;
        }
        NSArray<CKAsset *> *assets = RevenantCKDownloadableAssets(record);
        if (!assets.count) {
            if (_progress) {
                _progress(record, 1.0);
            }
            _deliver(record, nil);
            _index++;
            continue;
        }
        _current = record;
        _assets = assets;
        _assetIndex = 0;
        [self startAsset];
        return;
    }
    void (^finished)(void) = _finished;
    _finished = nil;
    finished();
}

- (void)startAsset
{
    CKAsset *asset = _assets[_assetIndex];
    NSDictionary *document = RevenantCKAssetServerDocument(asset);
    NSUInteger recordIndex = _index;
    NSUInteger count = _assets.count;
    NSUInteger assetIndex = _assetIndex;
    CKRecord *record = _current;
    RevenantCKAssetTransfer *transfer = [[RevenantCKAssetTransfer alloc] init];
    [transfer startWithAsset:asset document:document operation:_operation callbackQueue:_queue
                    progress:^(double fraction) {
        if (self->_progress && recordIndex == self->_index) {
            self->_progress(record, ((double)assetIndex + fraction) / (double)count);
        }
    }
                  completion:^(NSError *error) {
        [self assetDone:error];
    }];
}

- (void)assetDone:(NSError *)error
{
    if (error) {
        _deliver(_current, error);
        _index++;
        [self run];
        return;
    }
    _assetIndex++;
    if (_assetIndex < _assets.count) {
        [self startAsset];
        return;
    }
    if (_progress) {
        _progress(_current, 1.0);
    }
    _deliver(_current, nil);
    _index++;
    [self run];
}

@end

void RevenantCKPrepareRecords(NSArray<CKRecord *> *records, CKOperation *operation, RevenantCKRecordProgress progress,
                              RevenantCKRecordDelivery deliver, void (^finished)(void))
{
    [[[RevenantCKPipeline alloc] initWithRecords:records operation:operation progress:progress deliver:deliver
                                        finished:finished] start];
}
