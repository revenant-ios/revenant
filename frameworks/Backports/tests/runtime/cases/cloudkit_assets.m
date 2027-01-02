#import "../app/revenant_check.h"
#import "../app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <mach/mach.h>
#import <unistd.h>

static NSString *const AssetsContainer = @"iCloud.org.revenant.operations";
static NSUInteger const AssetsOkBytes = 8 * 1024 * 1024;
static unsigned long long const AssetsMidBytes = 32ULL * 1024 * 1024;
static unsigned long long const AssetsBigBytes = 64ULL * 1024 * 1024;

static NSString *AssetsFolder;
static NSString *AssetsCacheFolder;
static NSMutableDictionary *AssetsDownloads;
static NSLock *AssetsLock;

static void AssetsExpect(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail ?: @"(nil)");
}

static BOOL AssetsWait(BOOL (^done)(void), NSTimeInterval seconds)
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [limit timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return done();
}

static unsigned long long AssetsResidentBytes(void)
{
    struct task_basic_info info;
    mach_msg_type_number_t count = TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) {
        return 0;
    }
    return info.resident_size;
}

@interface AssetsSampler : NSObject
@property (nonatomic, assign) unsigned long long baseline;
@property (nonatomic, assign) unsigned long long peak;
@property (nonatomic, assign) BOOL running;
- (void)start;
- (void)stop;
@end

@implementation AssetsSampler

@synthesize baseline = _baseline;
@synthesize peak = _peak;
@synthesize running = _running;

- (void)start
{
    self.baseline = AssetsResidentBytes();
    self.peak = self.baseline;
    self.running = YES;
    [NSThread detachNewThreadSelector:@selector(sample) toTarget:self withObject:nil];
}

- (void)sample
{
    while (self.running) {
        unsigned long long now = AssetsResidentBytes();
        @synchronized (self) {
            if (now > self.peak) {
                self.peak = now;
            }
        }
        usleep(5000);
    }
}

- (void)stop
{
    self.running = NO;
}

@end

static NSData *AssetsPattern(NSUInteger size)
{
    NSMutableData *bytes = [NSMutableData dataWithLength:size];
    uint8_t *cursor = bytes.mutableBytes;
    for (NSUInteger index = 0; index < size; index++) {
        cursor[index] = (uint8_t)(index * 13 + 5);
    }
    return bytes;
}

static NSString *AssetsMD5OfFile(NSString *path)
{
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!handle) {
        return nil;
    }
    CC_MD5_CTX context;
    CC_MD5_Init(&context);
    for (;;) {
        NSData *chunk = [handle readDataOfLength:65536];
        if (!chunk.length) {
            break;
        }
        CC_MD5_Update(&context, chunk.bytes, (CC_LONG)chunk.length);
    }
    [handle closeFile];
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5_Final(digest, &context);
    NSMutableString *hex = [NSMutableString string];
    for (int index = 0; index < CC_MD5_DIGEST_LENGTH; index++) {
        [hex appendFormat:@"%02x", digest[index]];
    }
    return hex;
}

static NSDictionary *AssetsDocument(NSString *file, unsigned long long size)
{
    return @{@"fileChecksum": [NSString stringWithFormat:@"sum-%@-%llu", file, size], @"size": @(size),
             @"downloadURL": [NSString stringWithFormat:@"https://cvws.apple-cloudkit.com/download/%@", file],
             @"referenceChecksum": @"reference", @"wrappingKey": @"wrap", @"receipt": @"receipt"};
}

static NSDictionary *AssetsRecord(NSString *name, NSDictionary *fields)
{
    return @{@"recordName": name, @"recordType": @"Photo", @"fields": fields, @"recordChangeTag": @"tag-1",
             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
}

static RevenantLoopbackResponse *AssetsAnswer(RevenantLoopbackRequest *request)
{
    NSString *route = [request.path componentsSeparatedByString:@"?"].firstObject;
    if ([route hasPrefix:@"/download/"]) {
        NSString *file = [route substringFromIndex:[@"/download/" length]];
        [AssetsLock lock];
        AssetsDownloads[file] = @([AssetsDownloads[file] integerValue] + 1);
        [AssetsLock unlock];
        NSString *path = [AssetsFolder stringByAppendingPathComponent:file];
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
    NSDictionary *fields = nil;
    if ([name isEqualToString:@"ok"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetsDocument(@"ok.bin", AssetsOkBytes)}};
    } else if ([name isEqualToString:@"short"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetsDocument(@"ok.bin", AssetsOkBytes + 1)}};
    } else if ([name isEqualToString:@"missing"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetsDocument(@"nothing.bin", AssetsOkBytes)}};
    } else if ([name isEqualToString:@"mid"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetsDocument(@"mid.bin", AssetsMidBytes)}};
    } else if ([name isEqualToString:@"slow"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetsDocument(@"big.bin", AssetsBigBytes)}};
    } else if ([name isEqualToString:@"list"]) {
        fields = @{@"pictures": @{@"type": @"ASSET_LIST", @"value": @[AssetsDocument(@"ok.bin", AssetsOkBytes),
                                                                     AssetsDocument(@"ok.bin", AssetsOkBytes)]}};
    } else {
        return nil;
    }
    NSMutableDictionary *record = [AssetsRecord(name, fields) mutableCopy];
    record[@"zoneID"] = body[@"zoneID"] ?: @{};
    return [RevenantLoopbackResponse responseWithJSON:@{@"records": @[record]}];
}

static NSArray *AssetsCacheFiles(void)
{
    return [[NSFileManager defaultManager] contentsOfDirectoryAtPath:AssetsCacheFolder error:NULL] ?: @[];
}

static BOOL AssetsHasPartial(void)
{
    for (NSString *name in AssetsCacheFiles()) {
        if ([name hasSuffix:@".partial"]) {
            return YES;
        }
    }
    return NO;
}

static unsigned long long AssetsPartialBytes(void)
{
    unsigned long long bytes = 0;
    for (NSString *name in AssetsCacheFiles()) {
        if ([name hasSuffix:@".partial"]) {
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:[AssetsCacheFolder stringByAppendingPathComponent:name] error:NULL];
            bytes += [attributes[NSFileSize] unsignedLongLongValue];
        }
    }
    return bytes;
}

@interface AssetsFetch : NSObject
@property (nonatomic, strong) CKFetchRecordsOperation *operation;
@property (nonatomic, strong) CKRecord *record;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, strong) NSError *operationError;
@property (nonatomic, strong) NSMutableArray *events;
@property (nonatomic, assign) NSInteger deliveries;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, assign) CFAbsoluteTime finishedAt;
@end

@implementation AssetsFetch

@synthesize operation = _operation;
@synthesize record = _record;
@synthesize error = _error;
@synthesize operationError = _operationError;
@synthesize events = _events;
@synthesize deliveries = _deliveries;
@synthesize finished = _finished;
@synthesize finishedAt = _finishedAt;

@end

static NSOperationQueue *AssetsQueue(void)
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
    });
    return queue;
}

static AssetsFetch *AssetsStartFetch(CKDatabase *database, NSString *name)
{
    AssetsFetch *fetch = [[AssetsFetch alloc] init];
    fetch.events = [NSMutableArray array];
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
            fetch.operationError = error;
            fetch.finished = YES;
            fetch.finishedAt = CFAbsoluteTimeGetCurrent();
        }
    };
    fetch.operation = operation;
    [AssetsQueue() addOperation:operation];
    return fetch;
}

static unsigned long long AssetsGrowth(AssetsSampler *sampler)
{
    return sampler.peak > sampler.baseline ? sampler.peak - sampler.baseline : 0;
}

static void AssetsCheckOk(CKDatabase *database, int negative, unsigned long long *growthOut)
{
    AssetsFetch *warm = AssetsStartFetch(database, @"missing");
    AssetsWait(^{ return warm.finished; }, 120);
    AssetsSampler *sampler = [[AssetsSampler alloc] init];
    [sampler start];
    AssetsFetch *fetch = AssetsStartFetch(database, @"ok");
    AssetsWait(^{ return fetch.finished; }, 120);
    [sampler stop];
    *growthOut = AssetsGrowth(sampler);
    AssetsExpect(@"a fetched asset is delivered without error", fetch.finished && fetch.error == nil && fetch.record != nil,
                 [fetch.error description], negative);
    NSURL *file = [fetch.record[@"picture"] fileURL];
    AssetsExpect(@"a fetched asset gets a local fileURL", file != nil, @"no fileURL", negative);
    NSString *expected = [NSString stringWithFormat:@"%@", AssetsMD5OfFile([AssetsFolder stringByAppendingPathComponent:@"ok.bin"])];
    NSString *received = file ? AssetsMD5OfFile(file.path) : nil;
    AssetsExpect(@"the file holds the bytes the server sent, in full",
                 received != nil && [received isEqualToString:expected], [NSString stringWithFormat:@"%@ vs %@", received, expected], negative);
    BOOL intermediate = NO;
    NSUInteger ones = 0;
    for (NSString *event in fetch.events) {
        if ([event hasPrefix:@"progress "] && ![event isEqualToString:@"progress 1.000"] && ![event isEqualToString:@"progress 0.000"]) {
            intermediate = YES;
        }
        if ([event isEqualToString:@"progress 1.000"]) {
            ones++;
        }
    }
    AssetsExpect(@"progress 1.0 is reported once for a record, not once per step", ones == 1,
                 [NSString stringWithFormat:@"%lu reports", (unsigned long)ones], negative);
    AssetsExpect(@"progress reports values between 0 and 1 while the asset downloads", intermediate, [fetch.events description], negative);
    NSInteger before = [AssetsDownloads[@"ok.bin"] integerValue];
    AssetsFetch *again = AssetsStartFetch(database, @"ok");
    AssetsWait(^{ return again.finished; }, 120);
    AssetsExpect(@"a second fetch of the same asset is delivered, from the cached file",
                 again.finished && again.error == nil && [again.record[@"picture"] fileURL] != nil
                 && [AssetsDownloads[@"ok.bin"] integerValue] == before, [again.error description], negative);
}

static void AssetsCheckMemory(CKDatabase *database, unsigned long long okGrowth, int negative)
{
    AssetsSampler *sampler = [[AssetsSampler alloc] init];
    [sampler start];
    AssetsFetch *fetch = AssetsStartFetch(database, @"mid");
    AssetsWait(^{ return fetch.finished; }, 240);
    [sampler stop];
    unsigned long long midGrowth = AssetsGrowth(sampler);
    AssetsExpect(@"a 32 MB download grows the resident size no more than an 8 MB one does, plus 4 MB: the file is streamed, not held",
                 fetch.finished && fetch.error == nil && midGrowth < okGrowth + 4ULL * 1024 * 1024,
                 [NSString stringWithFormat:@"8 MB grows %llu bytes, 32 MB grows %llu bytes", okGrowth, midGrowth], negative);
}

static void AssetsCheckShort(CKDatabase *database, int negative)
{
    NSUInteger files = AssetsCacheFiles().count;
    AssetsFetch *fetch = AssetsStartFetch(database, @"short");
    AssetsWait(^{ return fetch.finished; }, 120);
    AssetsExpect(@"a download shorter than its answer's size fails its record",
                 fetch.finished && fetch.error != nil && fetch.record == nil, [fetch.error description], negative);
    AssetsExpect(@"a short download leaves neither a file nor a partial file",
                 AssetsCacheFiles().count == files && !AssetsHasPartial(), [AssetsCacheFiles() description], negative);
}

static void AssetsCheckMissing(CKDatabase *database, int negative)
{
    NSUInteger files = AssetsCacheFiles().count;
    AssetsFetch *fetch = AssetsStartFetch(database, @"missing");
    AssetsWait(^{ return fetch.finished; }, 120);
    AssetsExpect(@"a download the server refuses fails its record with CKErrorNetworkFailure",
                 fetch.finished && fetch.error.code == CKErrorNetworkFailure, [fetch.error description], negative);
    AssetsExpect(@"a refused download leaves no file", AssetsCacheFiles().count == files && !AssetsHasPartial(),
                 [AssetsCacheFiles() description], negative);
}

static void AssetsCheckCancel(CKDatabase *database, int negative)
{
    AssetsFetch *fetch = AssetsStartFetch(database, @"slow");
    BOOL started = AssetsWait(^BOOL {
        return AssetsPartialBytes() > 0;
    }, 60);
    AssetsExpect(@"the download has begun when the operation is cancelled", started, @"no bytes arrived", negative);
    CFAbsoluteTime cancelledAt = CFAbsoluteTimeGetCurrent();
    [fetch.operation cancel];
    BOOL finished = AssetsWait(^{ return fetch.finished; }, 30);
    AssetsExpect(@"a cancelled download answers CKErrorOperationCancelled",
                 finished && fetch.error.code == CKErrorOperationCancelled, [fetch.error description], negative);
    AssetsExpect(@"a cancelled download stops at once, not at the end of the file",
                 finished && fetch.finishedAt - cancelledAt < 5, [NSString stringWithFormat:@"%.1f s", fetch.finishedAt - cancelledAt], negative);
    AssetsExpect(@"a cancelled download leaves no partial file", !AssetsHasPartial(), @"a partial file remains", negative);
    AssetsExpect(@"a cancelled fetch reports CKErrorOperationCancelled as its operation error, not a partial failure",
                 finished && fetch.operationError.domain == CKErrorDomain && fetch.operationError.code == CKErrorOperationCancelled,
                 [fetch.operationError description], negative);
}

static void AssetsCheckList(CKDatabase *database, int negative)
{
    AssetsFetch *fetch = AssetsStartFetch(database, @"list");
    AssetsWait(^{ return fetch.finished; }, 120);
    NSArray *items = fetch.record[@"pictures"];
    BOOL every = items.count == 2;
    for (CKAsset *item in items) {
        every = every && item.fileURL != nil && [[NSData dataWithContentsOfURL:item.fileURL] length] == AssetsOkBytes;
    }
    AssetsExpect(@"each item of a fetched list of assets is downloaded like a single asset", fetch.error == nil && every,
                 [NSString stringWithFormat:@"%lu items", (unsigned long)items.count], negative);
}

static void AssetsCheckSaveList(CKDatabase *database, int negative)
{
    CKRecord *record = [[CKRecord alloc] initWithRecordType:@"Photo" recordID:[[CKRecordID alloc] initWithRecordName:@"list-save"]];
    record[@"pictures"] = @[[[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:[AssetsFolder stringByAppendingPathComponent:@"ok.bin"]]]];
    __block NSError *saveError = nil;
    __block BOOL done = NO;
    CKModifyRecordsOperation *save = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:@[record] recordIDsToDelete:nil];
    save.database = database;
    save.modifyRecordsCompletionBlock = ^(NSArray *records, NSArray *deleted, NSError *error) {
        saveError = error;
        done = YES;
    };
    [AssetsQueue() addOperation:save];
    AssetsWait(^{ return done; }, 60);
    NSError *itemError = [saveError.userInfo[CKPartialErrorsByItemIDKey] allValues].firstObject;
    AssetsExpect(@"saving a list of assets is refused for its record with CKErrorInvalidArguments, which names the list",
                 saveError.code == CKErrorPartialFailure && itemError.code == CKErrorInvalidArguments
                 && [itemError.localizedDescription rangeOfString:@"list of assets"].location != NSNotFound,
                 [saveError description], negative);
}

REVENANT_CASE(cloudkit_assets)
{
    NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
    AssetsCacheFolder = [caches stringByAppendingPathComponent:@"org.revenant.cloudkit/assets"];
    [[NSFileManager defaultManager] removeItemAtPath:[caches stringByAppendingPathComponent:@"org.revenant.cloudkit"] error:NULL];
    AssetsFolder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"cloudkit-assets-fixtures"];
    [[NSFileManager defaultManager] createDirectoryAtPath:AssetsFolder withIntermediateDirectories:YES attributes:nil error:NULL];
    [AssetsPattern(AssetsOkBytes) writeToFile:[AssetsFolder stringByAppendingPathComponent:@"ok.bin"] atomically:NO];
    NSString *mid = [AssetsFolder stringByAppendingPathComponent:@"mid.bin"];
    [[NSFileManager defaultManager] createFileAtPath:mid contents:nil attributes:nil];
    NSFileHandle *midHandle = [NSFileHandle fileHandleForWritingAtPath:mid];
    [midHandle truncateFileAtOffset:AssetsMidBytes];
    [midHandle closeFile];
    NSString *big = [AssetsFolder stringByAppendingPathComponent:@"big.bin"];
    [[NSFileManager defaultManager] createFileAtPath:big contents:nil attributes:nil];
    NSFileHandle *bigHandle = [NSFileHandle fileHandleForWritingAtPath:big];
    [bigHandle truncateFileAtOffset:AssetsBigBytes];
    [bigHandle closeFile];
    AssetsDownloads = [NSMutableDictionary dictionary];
    AssetsLock = [[NSLock alloc] init];

    RevenantLoopbackServer *server = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return AssetsAnswer(request);
    }];
    AssetsExpect(@"the loopback server starts for the asset checks", [server start], @"no socket", negative);
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:server.port];
    CKDatabase *database = [[CKContainer containerWithIdentifier:AssetsContainer] publicCloudDatabase];

    unsigned long long okGrowth = 0;
    AssetsCheckOk(database, negative, &okGrowth);
    AssetsCheckMemory(database, okGrowth, negative);
    AssetsCheckShort(database, negative);
    AssetsCheckMissing(database, negative);
    AssetsCheckCancel(database, negative);
    AssetsCheckList(database, negative);
    AssetsCheckSaveList(database, negative);

    [RevenantLoopbackProtocol unroute];
    [server stop];
}
