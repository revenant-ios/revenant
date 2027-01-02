#import "RevenantCloudKit.h"
#import "../runtime/app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <stdio.h>
#import <unistd.h>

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
static NSString *const OkSize = @"ok.bin";
static NSUInteger const OkBytes = 1024 * 1024;
static unsigned long long const BigBytes = 64ULL * 1024 * 1024;

static NSString *Folder;
static NSString *AssetsFolder;
static NSMutableDictionary *Downloads;
static NSLock *Lock;

static NSDictionary *AssetDocument(NSString *file, unsigned long long size)
{
    return @{@"fileChecksum": [NSString stringWithFormat:@"sum-%@-%llu", file, size], @"size": @(size),
             @"downloadURL": [NSString stringWithFormat:@"https://cvws.apple-cloudkit.com/download/%@", file],
             @"referenceChecksum": @"reference", @"wrappingKey": @"wrap", @"receipt": @"receipt"};
}

static NSDictionary *RecordDocument(NSString *name, NSDictionary *fields)
{
    return @{@"recordName": name, @"recordType": @"Photo", @"fields": fields, @"recordChangeTag": @"tag-1",
             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
}

static RevenantLoopbackResponse *AssetAnswer(RevenantLoopbackRequest *request)
{
    NSString *route = [request.path componentsSeparatedByString:@"?"].firstObject;
    if ([route hasPrefix:@"/download/"]) {
        NSString *file = [route substringFromIndex:[@"/download/" length]];
        NSString *path = [Folder stringByAppendingPathComponent:file];
        [Lock lock];
        Downloads[file] = @([Downloads[file] integerValue] + 1);
        [Lock unlock];
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            return nil;
        }
        RevenantLoopbackResponse *response = [RevenantLoopbackResponse responseWithFile:path];
        if ([file isEqualToString:@"big.bin"]) {
            response.secondsPerChunk = 0.01;
        }
        return response;
    }
    if (![route hasSuffix:@"/records/lookup"]) {
        return nil;
    }
    NSDictionary *body = [NSJSONSerialization JSONObjectWithData:request.body options:0 error:NULL];
    NSString *name = [body[@"records"] firstObject][@"recordName"];
    NSDictionary *zone = body[@"zoneID"];
    NSDictionary *fields = nil;
    if ([name isEqualToString:@"ok"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(OkSize, OkBytes)}};
    } else if ([name isEqualToString:@"short"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(OkSize, OkBytes + 1)}};
    } else if ([name isEqualToString:@"missing"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(@"nothing.bin", OkBytes)}};
    } else if ([name isEqualToString:@"slow"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(@"big.bin", BigBytes)}};
    } else if ([name isEqualToString:@"list"]) {
        fields = @{@"pictures": @{@"type": @"ASSET_LIST", @"value": @[AssetDocument(OkSize, OkBytes), AssetDocument(OkSize, OkBytes)]}};
    } else {
        return nil;
    }
    NSMutableDictionary *record = [RecordDocument(name, fields) mutableCopy];
    record[@"zoneID"] = zone ?: @{};
    return [RevenantLoopbackResponse responseWithJSON:@{@"records": @[record]}];
}

@interface AssetFetch : NSObject
@property (nonatomic, strong) CKFetchRecordsOperation *operation;
@property (nonatomic, strong) CKRecord *record;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, strong) NSMutableArray *events;
@property (nonatomic, assign) NSInteger deliveries;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) CFAbsoluteTime finishedAt;
@property (nonatomic, strong) dispatch_semaphore_t done;
@end

@implementation AssetFetch
@synthesize operation = _operation;
@synthesize record = _record;
@synthesize error = _error;
@synthesize events = _events;
@synthesize deliveries = _deliveries;
@synthesize finished = _finished;
@synthesize finishedAt = _finishedAt;
@synthesize done = _done;
@end

static NSOperationQueue *Queue;

static AssetFetch *StartFetch(CKDatabase *database, NSString *name)
{
    AssetFetch *fetch = [[AssetFetch alloc] init];
    fetch.events = [NSMutableArray array];
    fetch.done = dispatch_semaphore_create(0);
    CKFetchRecordsOperation *operation = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:name]]];
    operation.database = database;
    operation.perRecordProgressBlock = ^(CKRecordID *recordID, double progress) {
        @synchronized (fetch) {
            [fetch.events addObject:[NSString stringWithFormat:@"progress %.3f", progress]];
        }
    };
    operation.perRecordCompletionBlock = ^(CKRecord *record, CKRecordID *recordID, NSError *error) {
        @synchronized (fetch) {
            fetch.record = record;
            fetch.error = error;
            fetch.deliveries++;
            [fetch.events addObject:@"completion"];
        }
    };
    operation.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        @synchronized (fetch) {
            fetch.finished = YES;
            fetch.finishedAt = CFAbsoluteTimeGetCurrent();
        }
        dispatch_semaphore_signal(fetch.done);
    };
    fetch.operation = operation;
    [Queue addOperation:operation];
    return fetch;
}

static BOOL WaitFor(AssetFetch *fetch, NSTimeInterval seconds)
{
    return dispatch_semaphore_wait(fetch.done, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC))) == 0;
}

static NSArray *AssetFiles(void)
{
    return [[NSFileManager defaultManager] contentsOfDirectoryAtPath:AssetsFolder error:NULL] ?: @[];
}

static BOOL HasPartial(void)
{
    for (NSString *name in AssetFiles()) {
        if ([name hasSuffix:@".partial"]) {
            return YES;
        }
    }
    return NO;
}

static unsigned long long PartialBytes(void)
{
    unsigned long long bytes = 0;
    for (NSString *name in AssetFiles()) {
        if ([name hasSuffix:@".partial"]) {
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:[AssetsFolder stringByAppendingPathComponent:name] error:NULL];
            bytes += [attributes[NSFileSize] unsignedLongLongValue];
        }
    }
    return bytes;
}

static NSData *OkBytesData(void)
{
    NSMutableData *bytes = [NSMutableData dataWithLength:OkBytes];
    uint8_t *cursor = bytes.mutableBytes;
    for (NSUInteger index = 0; index < OkBytes; index++) {
        cursor[index] = (uint8_t)(index * 13 + 5);
    }
    return bytes;
}

static void WriteFixtures(void)
{
    [OkBytesData() writeToFile:[Folder stringByAppendingPathComponent:OkSize] atomically:NO];
    NSString *big = [Folder stringByAppendingPathComponent:@"big.bin"];
    [[NSFileManager defaultManager] createFileAtPath:big contents:nil attributes:nil];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:big];
    [handle truncateFileAtOffset:BigBytes];
    [handle closeFile];
}

static void CheckOk(CKDatabase *database)
{
    AssetFetch *fetch = StartFetch(database, @"ok");
    expect(WaitFor(fetch, 30) && fetch.error == nil && fetch.record != nil,
           "a fetched asset is delivered without error");
    NSURL *file = [fetch.record[@"picture"] fileURL];
    expect(file != nil, "a fetched asset gets a local fileURL");
    NSData *stored = file ? [NSData dataWithContentsOfURL:file] : nil;
    expect([stored isEqualToData:OkBytesData()], "the file holds the bytes the server sent, in full");
    NSArray *events = fetch.events;
    NSInteger completion = [events indexOfObject:@"completion"];
    NSString *lastProgress = nil;
    BOOL intermediate = NO;
    for (NSString *event in events) {
        if ([event hasPrefix:@"progress "]) {
            lastProgress = event;
            intermediate = intermediate || (![event isEqualToString:@"progress 1.000"] && ![event isEqualToString:@"progress 0.000"]);
        }
    }
    expect(intermediate, "progress reports values between 0 and 1 while the asset downloads");
    expect(completion != NSNotFound && lastProgress != nil && [lastProgress isEqualToString:@"progress 1.000"]
           && [events indexOfObject:lastProgress] < (NSUInteger)completion,
           "progress reaches 1.0 before the record's completion");
    NSInteger before = [Downloads[OkSize] integerValue];
    AssetFetch *again = StartFetch(database, @"ok");
    expect(WaitFor(again, 30) && again.error == nil && [again.record[@"picture"] fileURL] != nil,
           "a second fetch of the same asset is delivered");
    expect([Downloads[OkSize] integerValue] == before, "a second fetch reuses the cached file and downloads nothing");
}

static void CheckShort(CKDatabase *database)
{
    NSUInteger files = AssetFiles().count;
    AssetFetch *fetch = StartFetch(database, @"short");
    expect(WaitFor(fetch, 30) && fetch.error != nil && fetch.record == nil,
           "a download shorter than its answer's size fails its record");
    expect(AssetFiles().count == files && !HasPartial(),
           "a short download leaves neither a file nor a partial file");
}

static void CheckMissing(CKDatabase *database)
{
    NSUInteger files = AssetFiles().count;
    AssetFetch *fetch = StartFetch(database, @"missing");
    expect(WaitFor(fetch, 30) && fetch.error != nil && fetch.error.code == CKErrorNetworkFailure,
           "a download the server refuses fails its record with CKErrorNetworkFailure");
    expect(AssetFiles().count == files && !HasPartial(), "a refused download leaves no file");
}

static void CheckCancel(CKDatabase *database)
{
    AssetFetch *fetch = StartFetch(database, @"slow");
    BOOL started = NO;
    for (int attempt = 0; attempt < 500 && !started; attempt++) {
        started = PartialBytes() > 0;
        usleep(20000);
    }
    expect(started, "the download has begun when the operation is cancelled");
    CFAbsoluteTime cancelledAt = CFAbsoluteTimeGetCurrent();
    [fetch.operation cancel];
    BOOL finished = WaitFor(fetch, 10);
    expect(finished && fetch.error != nil && fetch.error.code == CKErrorOperationCancelled,
           "a cancelled download answers CKErrorOperationCancelled");
    expect(finished && fetch.finishedAt - cancelledAt < 5, "a cancelled download stops at once, not at the end of the file");
    expect(!HasPartial(), "a cancelled download leaves no partial file");
}

static void CheckList(CKDatabase *database)
{
    AssetFetch *fetch = StartFetch(database, @"list");
    expect(WaitFor(fetch, 30) && fetch.error == nil && fetch.record != nil,
           "a record with a list of assets is delivered");
    NSArray *items = fetch.record[@"pictures"];
    BOOL every = items.count == 2;
    for (CKAsset *item in items) {
        every = every && item.fileURL != nil && [[NSData dataWithContentsOfURL:item.fileURL] length] == OkBytes;
    }
    expect(every, "each item of a fetched list of assets is downloaded like a single asset");
}

static void CheckSaveList(CKDatabase *database)
{
    CKRecord *record = [[CKRecord alloc] initWithRecordType:@"Photo" recordID:[[CKRecordID alloc] initWithRecordName:@"list-save"]];
    record[@"pictures"] = @[[[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:[Folder stringByAppendingPathComponent:OkSize]]]];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSError *saveError = nil;
    CKModifyRecordsOperation *save = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:@[record] recordIDsToDelete:nil];
    save.database = database;
    save.modifyRecordsCompletionBlock = ^(NSArray *records, NSArray *deleted, NSError *error) {
        saveError = error;
        dispatch_semaphore_signal(done);
    };
    [Queue addOperation:save];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC));
    NSError *itemError = [saveError.userInfo[CKPartialErrorsByItemIDKey] allValues].firstObject;
    expect(saveError.code == CKErrorPartialFailure && itemError.code == CKErrorInvalidArguments
           && [itemError.localizedDescription rangeOfString:@"list of assets"].location != NSNotFound,
           "saving a list of assets is refused for its record with CKErrorInvalidArguments, which names the list");
}

int main(int argc, char *argv[])
{
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        Folder = [NSString stringWithUTF8String:argv[1]];
        Downloads = [NSMutableDictionary dictionary];
        Lock = [[NSLock alloc] init];
        NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
        AssetsFolder = [caches stringByAppendingPathComponent:@"org.revenant.cloudkit/assets"];
        [[NSFileManager defaultManager] removeItemAtPath:[caches stringByAppendingPathComponent:@"org.revenant.cloudkit"] error:NULL];
        WriteFixtures();

        RevenantLoopbackServer *server = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
            return AssetAnswer(request);
        }];
        expect([server start], "the loopback server starts for the asset checks");
        [RevenantLoopbackProtocol routeAppleCloudKitToPort:server.port];
        Queue = [[NSOperationQueue alloc] init];
        CKDatabase *database = [[CKContainer containerWithIdentifier:Container] publicCloudDatabase];

        CheckOk(database);
        CheckShort(database);
        CheckMissing(database);
        CheckCancel(database);
        CheckList(database);
        CheckSaveList(database);

        [RevenantLoopbackProtocol unroute];
        [server stop];
        printf("ASSETS checks=%d failures=%d\n", checks, failures);
    }
    return 0;
}
