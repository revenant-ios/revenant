#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

#import <CommonCrypto/CommonDigest.h>

static NSOperationQueue *RevenantCKTransferQueue(void)
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 1;
    });
    return queue;
}

static NSMutableSet *RevenantCKActiveTransfers(void)
{
    static NSMutableSet *active;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        active = [NSMutableSet set];
    });
    return active;
}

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

static unsigned long long RevenantCKDocumentSize(NSDictionary *document)
{
    id size = document[@"size"];
    return [size isKindOfClass:[NSNumber class]] ? [size unsignedLongLongValue] : 0;
}

@interface RevenantCKAssetTransfer : NSObject <NSURLConnectionDataDelegate>
- (void)startWithAsset:(CKAsset *)asset document:(NSDictionary *)document operation:(CKOperation *)operation
              progress:(void (^)(double fraction))progress completion:(void (^)(NSError *error))completion;
@end

@implementation RevenantCKAssetTransfer
{
    CKAsset *_asset;
    NSDictionary *_document;
    NSURL *_destination;
    NSURL *_partial;
    NSFileHandle *_handle;
    NSURLConnection *_connection;
    CKOperation *_operation;
    BOOL _observing;
    BOOL _finished;
    unsigned long long _received;
    unsigned long long _expected;
    void (^_progress)(double fraction);
    void (^_completion)(NSError *error);
}

- (void)startWithAsset:(CKAsset *)asset document:(NSDictionary *)document operation:(CKOperation *)operation
              progress:(void (^)(double fraction))progress completion:(void (^)(NSError *error))completion
{
    _asset = asset;
    _document = document;
    _progress = [progress copy];
    _completion = [completion copy];
    _destination = RevenantCKAssetCacheURL(document);
    _partial = [NSURL fileURLWithPath:[_destination.path stringByAppendingPathExtension:@"partial"]];
    _expected = RevenantCKDocumentSize(document);
    NSURL *url = [document[@"downloadURL"] isKindOfClass:[NSString class]] ? [NSURL URLWithString:document[@"downloadURL"]] : nil;
    if (!url || !([url.scheme isEqualToString:@"https"] || [url.scheme isEqualToString:@"http"])) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset answer names no http downloadURL", nil)];
        return;
    }
    if (![document[@"size"] isKindOfClass:[NSNumber class]]) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset answer names no size", nil)];
        return;
    }
    if (operation.isCancelled) {
        [self finishWithError:RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled before an asset was downloaded", nil)];
        return;
    }
    NSFileManager *files = [NSFileManager defaultManager];
    NSDictionary *cached = [files attributesOfItemAtPath:_destination.path error:NULL];
    if (cached && [cached[NSFileSize] unsignedLongLongValue] == _expected) {
        [self finishWithError:nil];
        return;
    }
    [files removeItemAtURL:_partial error:NULL];
    NSError *opened = nil;
    if (![files createFileAtPath:_partial.path contents:nil attributes:nil]) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset file could not be created", nil)];
        return;
    }
    _handle = [NSFileHandle fileHandleForWritingToURL:_partial error:&opened];
    if (!_handle) {
        [self finishWithError:opened ?: RevenantCKError(CKErrorInternalError, @"The asset file could not be opened", nil)];
        return;
    }
    [RevenantCKActiveTransfers() addObject:self];
    if (operation) {
        _operation = operation;
        [operation addObserver:self forKeyPath:@"isCancelled" options:0 context:NULL];
        _observing = YES;
    }
    _connection = [[NSURLConnection alloc] initWithRequest:[NSURLRequest requestWithURL:url] delegate:self startImmediately:NO];
    [_connection setDelegateQueue:RevenantCKTransferQueue()];
    [_connection start];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if ([keyPath isEqualToString:@"isCancelled"] && _operation.isCancelled) {
        [RevenantCKTransferQueue() addOperationWithBlock:^{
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
        [[NSFileManager defaultManager] removeItemAtURL:_partial error:NULL];
    } else {
        RevenantCKAssetSetFileURL(_asset, _destination);
    }
    [RevenantCKActiveTransfers() removeObject:self];
    void (^completion)(NSError *) = _completion;
    _completion = nil;
    _progress = nil;
    completion(error);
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
    if (_expected && _received > _expected) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset download is larger than the size its answer names", nil)];
        return;
    }
    @try {
        [_handle writeData:data];
    }
    @catch (NSException *exception) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, [NSString stringWithFormat:@"The asset file could not be written: %@", exception.reason], nil)];
        return;
    }
    if (_expected && _progress) {
        _progress(MIN(1.0, (double)_received / (double)_expected));
    }
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection
{
    if (_finished) {
        return;
    }
    if (_received != _expected) {
        [self finishWithError:RevenantCKError(CKErrorInternalError, @"The asset download ended before the size its answer names", nil)];
        return;
    }
    [_handle closeFile];
    _handle = nil;
    NSFileManager *files = [NSFileManager defaultManager];
    [files removeItemAtURL:_destination error:NULL];
    NSError *moved = nil;
    if (![files moveItemAtURL:_partial toURL:_destination error:&moved]) {
        [self finishWithError:moved ?: RevenantCKError(CKErrorInternalError, @"The asset file could not be placed", nil)];
        return;
    }
    if (_progress) {
        _progress(1.0);
    }
    [self finishWithError:nil];
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error
{
    [self finishWithError:RevenantCKTransportError(error)];
}

@end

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

static void RevenantCKPrepareFrom(NSArray<CKRecord *> *records, NSUInteger index, CKOperation *operation,
                                  RevenantCKRecordProgress progress, RevenantCKRecordDelivery deliver,
                                  void (^finished)(void));

static void RevenantCKDownloadFrom(CKRecord *record, NSArray<CKAsset *> *assets, NSUInteger index, NSUInteger count,
                                   NSArray<CKRecord *> *records, NSUInteger recordIndex, CKOperation *operation,
                                   RevenantCKRecordProgress progress, RevenantCKRecordDelivery deliver,
                                   void (^finished)(void))
{
    if (index == assets.count) {
        if (progress) {
            progress(record, 1.0);
        }
        deliver(record, nil);
        RevenantCKPrepareFrom(records, recordIndex + 1, operation, progress, deliver, finished);
        return;
    }
    CKAsset *asset = assets[index];
    NSDictionary *document = RevenantCKAssetServerDocument(asset);
    if (![document[@"downloadURL"] isKindOfClass:[NSString class]]) {
        deliver(record, RevenantCKError(CKErrorInternalError, @"The answer gives no downloadURL for an asset of this record", nil));
        RevenantCKPrepareFrom(records, recordIndex + 1, operation, progress, deliver, finished);
        return;
    }
    RevenantCKAssetTransfer *transfer = [[RevenantCKAssetTransfer alloc] init];
    [transfer startWithAsset:asset document:document operation:operation
                    progress:^(double fraction) {
        if (progress) {
            progress(record, ((double)index + fraction) / (double)count);
        }
    }
                  completion:^(NSError *error) {
        if (error) {
            deliver(record, error);
            RevenantCKPrepareFrom(records, recordIndex + 1, operation, progress, deliver, finished);
            return;
        }
        RevenantCKDownloadFrom(record, assets, index + 1, count, records, recordIndex, operation, progress, deliver, finished);
    }];
}

static void RevenantCKPrepareFrom(NSArray<CKRecord *> *records, NSUInteger index, CKOperation *operation,
                                  RevenantCKRecordProgress progress, RevenantCKRecordDelivery deliver,
                                  void (^finished)(void))
{
    if (index == records.count) {
        finished();
        return;
    }
    CKRecord *record = records[index];
    if (operation.isCancelled) {
        deliver(record, RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled", nil));
        RevenantCKPrepareFrom(records, index + 1, operation, progress, deliver, finished);
        return;
    }
    NSArray<CKAsset *> *assets = RevenantCKDownloadableAssets(record);
    if (!assets.count) {
        if (progress) {
            progress(record, 1.0);
        }
        deliver(record, nil);
        RevenantCKPrepareFrom(records, index + 1, operation, progress, deliver, finished);
        return;
    }
    RevenantCKDownloadFrom(record, assets, 0, assets.count, records, index, operation, progress, deliver, finished);
}

void RevenantCKPrepareRecords(NSArray<CKRecord *> *records, CKOperation *operation, RevenantCKRecordProgress progress,
                              RevenantCKRecordDelivery deliver, void (^finished)(void))
{
    RevenantCKPrepareFrom(records, 0, operation, progress, deliver, finished);
}
