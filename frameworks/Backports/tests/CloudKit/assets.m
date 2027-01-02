#import "RevenantCloudKit.h"
#import "../runtime/app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <CloudKit/CKFetchRecordZoneChangesOperation.h>
#import <objc/runtime.h>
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

@interface MemoryWebAuthStore : NSObject <RevenantCKWebAuthStore>
@end

@implementation MemoryWebAuthStore
{
    NSMutableDictionary *_tokens;
}

- (NSString *)tokenForAccount:(NSString *)account
{
    @synchronized (self) {
        return _tokens[account];
    }
}

- (int32_t)setToken:(NSString *)token forAccount:(NSString *)account
{
    @synchronized (self) {
        _tokens = _tokens ?: [NSMutableDictionary dictionary];
        [_tokens setValue:token forKey:account];
    }
    return 0;
}

@end

static NSString *const Container = @"iCloud.org.revenant.test";
static NSString *const OkFile = @"ok.bin";
static NSString *const FreshFile = @"fresh.bin";
static NSUInteger const OkBytes = 1024 * 1024;
static unsigned long long const BigBytes = 64ULL * 1024 * 1024;
static unsigned long long const SmallBytes = 64 * 1024;

static NSString *Folder;
static NSString *AssetsFolder;
static NSMutableDictionary *Downloads;
static NSLock *Lock;
static MemoryWebAuthStore *MemoryStore;
static NSUInteger ServerPort;
static NSOperationQueue *Queue;
static NSOperationQueue *ChangesQueue;

static NSDictionary *AssetDocument(NSString *file, unsigned long long size)
{
    return @{@"fileChecksum": [NSString stringWithFormat:@"sum-%@-%llu", file, size], @"size": @(size),
             @"downloadURL": [NSString stringWithFormat:@"https://cvws.apple-cloudkit.com/download/%@", file],
             @"referenceChecksum": @"reference", @"wrappingKey": @"wrap", @"receipt": @"receipt"};
}

static NSDictionary *PlainDocument(NSString *file, unsigned long long size)
{
    NSMutableDictionary *document = [AssetDocument(file, size) mutableCopy];
    document[@"downloadURL"] = [NSString stringWithFormat:@"http://127.0.0.1:%lu/download/%@", (unsigned long)ServerPort, file];
    return document;
}

static NSDictionary *RecordDocument(NSString *name, NSDictionary *fields)
{
    return @{@"recordName": name, @"recordType": @"Photo", @"fields": fields, @"recordChangeTag": @"tag-1",
             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
}

static NSUInteger const ManyZones = 6;
static NSUInteger const RecordsOfAZone = 20;

static NSDictionary *ManyZonesAnswer(void)
{
    NSMutableArray *zones = [NSMutableArray array];
    for (NSUInteger index = 0; index < ManyZones; index++) {
        NSDictionary *zoneID = @{@"zoneName": [NSString stringWithFormat:@"many-zone-%lu", (unsigned long)index], @"ownerRecordName": @"_owner"};
        NSMutableArray *records = [NSMutableArray array];
        for (NSUInteger item = 0; item < RecordsOfAZone; item++) {
            [records addObject:@{@"recordName": [NSString stringWithFormat:@"r-%lu-%lu", (unsigned long)index, (unsigned long)item],
                                 @"recordType": @"Photo", @"fields": @{}, @"recordChangeTag": @"tag", @"zoneID": zoneID}];
        }
        [records addObject:@{@"recordName": @"gone", @"recordType": @"Photo", @"deleted": @YES, @"zoneID": zoneID}];
        [zones addObject:@{@"zoneID": zoneID, @"syncToken": @"tok", @"moreComing": @NO, @"records": records}];
    }
    return @{@"zones": zones};
}

static NSDictionary *ChangeAnswer(NSString *zoneName, NSString *file, NSString *token, NSString *recordName)
{
    NSDictionary *fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(file, OkBytes)}};
    NSDictionary *record = @{@"recordName": recordName, @"recordType": @"Photo", @"fields": fields,
                             @"recordChangeTag": @"tag-2", @"zoneID": @{@"zoneName": zoneName, @"ownerRecordName": @"_owner"},
                             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
                             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
    return @{@"zones": @[@{@"zoneID": @{@"zoneName": zoneName, @"ownerRecordName": @"_owner"}, @"syncToken": token,
                           @"moreComing": @NO, @"records": @[record]}]};
}

static NSInteger StressIndex(NSString *name)
{
    if (name.length < 2 || [name characterAtIndex:0] != 'f') {
        return -1;
    }
    NSInteger value = [[name substringFromIndex:1] integerValue];
    BOOL plain = [[NSString stringWithFormat:@"%ld", (long)value] isEqualToString:[name substringFromIndex:1]];
    return plain && value >= 0 && value < 40 ? value : -1;
}

static RevenantLoopbackResponse *AssetAnswer(RevenantLoopbackRequest *request)
{
    NSString *route = [request.path componentsSeparatedByString:@"?"].firstObject;
    if ([route hasPrefix:@"/download/"]) {
        NSString *file = [route substringFromIndex:[@"/download/" length]];
        [Lock lock];
        Downloads[file] = @([Downloads[file] integerValue] + 1);
        [Lock unlock];
        NSString *path = [Folder stringByAppendingPathComponent:file];
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            return nil;
        }
        RevenantLoopbackResponse *response = [RevenantLoopbackResponse responseWithFile:path];
        response.secondsPerChunk = [file isEqualToString:@"big.bin"] ? 0.01 : 0.002;
        return response;
    }
    NSDictionary *body = [NSJSONSerialization JSONObjectWithData:request.body options:0 error:NULL];
    if ([route hasSuffix:@"/changes/zone"]) {
        NSString *zoneName = [body[@"zones"] firstObject][@"zoneID"][@"zoneName"];
        if ([zoneName isEqualToString:@"many-zone-0"]) {
            return [RevenantLoopbackResponse responseWithJSON:ManyZonesAnswer()];
        }
        if ([zoneName isEqualToString:@"ok-zone"]) {
            return [RevenantLoopbackResponse responseWithJSON:ChangeAnswer(zoneName, FreshFile, @"tok-2", @"changed-ok")];
        }
        if ([zoneName isEqualToString:@"missing-zone"]) {
            return [RevenantLoopbackResponse responseWithJSON:ChangeAnswer(zoneName, @"nothing.bin", @"tok-3", @"changed-missing")];
        }
        return nil;
    }
    if (![route hasSuffix:@"/records/lookup"]) {
        return nil;
    }
    NSString *name = [body[@"records"] firstObject][@"recordName"];
    NSDictionary *fields = nil;
    if ([name isEqualToString:@"ok"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(OkFile, OkBytes)}};
    } else if (StressIndex(name) >= 0) {
        NSString *file = [NSString stringWithFormat:@"%@.bin", name];
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(file, SmallBytes)}};
    } else if ([name isEqualToString:@"fresh"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(FreshFile, OkBytes)}};
    } else if ([name isEqualToString:@"plain"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": PlainDocument(FreshFile, OkBytes)}};
    } else if ([name isEqualToString:@"short"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(OkFile, OkBytes + 1)}};
    } else if ([name isEqualToString:@"missing"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(@"nothing.bin", OkBytes)}};
    } else if ([name isEqualToString:@"slow"]) {
        fields = @{@"picture": @{@"type": @"ASSET", @"value": AssetDocument(@"big.bin", BigBytes)}};
    } else if ([name isEqualToString:@"list"]) {
        fields = @{@"pictures": @{@"type": @"ASSET_LIST", @"value": @[AssetDocument(OkFile, OkBytes),
                                                                     AssetDocument(OkFile, OkBytes)]}};
    } else {
        return nil;
    }
    NSMutableDictionary *record = [RecordDocument(name, fields) mutableCopy];
    record[@"zoneID"] = body[@"zoneID"] ?: @{};
    return [RevenantLoopbackResponse responseWithJSON:@{@"records": @[record]}];
}

@interface AssetFetch : NSObject
@property (nonatomic, strong) CKFetchRecordsOperation *operation;
@property (nonatomic, strong) CKRecord *record;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, strong) NSError *operationError;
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
@synthesize operationError = _operationError;
@synthesize events = _events;
@synthesize deliveries = _deliveries;
@synthesize finished = _finished;
@synthesize finishedAt = _finishedAt;
@synthesize done = _done;
@end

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
            fetch.operationError = error;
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

static void ClearCache(void)
{
    NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
    [[NSFileManager defaultManager] removeItemAtPath:[caches stringByAppendingPathComponent:@"org.revenant.cloudkit"] error:NULL];
}

static void WriteFixtures(void)
{
    [OkBytesData() writeToFile:[Folder stringByAppendingPathComponent:OkFile] atomically:NO];
    [OkBytesData() writeToFile:[Folder stringByAppendingPathComponent:FreshFile] atomically:NO];
    for (NSUInteger index = 0; index < 40; index++) {
        [[OkBytesData() subdataWithRange:NSMakeRange(0, SmallBytes)]
         writeToFile:[Folder stringByAppendingPathComponent:[NSString stringWithFormat:@"f%lu.bin", (unsigned long)index]] atomically:NO];
    }
    NSString *big = [Folder stringByAppendingPathComponent:@"big.bin"];
    [[NSFileManager defaultManager] createFileAtPath:big contents:nil attributes:nil];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:big];
    [handle truncateFileAtOffset:BigBytes];
    [handle closeFile];
}

static void CheckOk(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"ok");
    BOOL waited = WaitFor(fetch, 30);
    expect(waited && fetch.error == nil && fetch.record != nil, "a fetched asset is delivered without error");
    NSURL *file = [fetch.record[@"picture"] fileURL];
    expect(file != nil, "a fetched asset gets a local fileURL");
    NSData *stored = file ? [NSData dataWithContentsOfURL:file] : nil;
    expect([stored isEqualToData:OkBytesData()], "the file holds the bytes the server sent, in full");
    NSArray *events = fetch.events;
    NSInteger completion = [events indexOfObject:@"completion"];
    BOOL intermediate = NO;
    for (NSString *event in events) {
        if ([event hasPrefix:@"progress "] && ![event isEqualToString:@"progress 1.000"] && ![event isEqualToString:@"progress 0.000"]) {
            intermediate = YES;
        }
    }
    expect(intermediate, "progress reports values between 0 and 1 while the asset downloads");
    expect(completion != NSNotFound && [events containsObject:@"progress 1.000"]
           && [events indexOfObject:@"progress 1.000"] < (NSUInteger)completion,
           "progress reaches 1.0 before the record's completion");
    NSInteger before = [Downloads[OkFile] integerValue];
    AssetFetch *again = StartFetch(database, @"ok");
    expect(WaitFor(again, 30) && again.error == nil && [again.record[@"picture"] fileURL] != nil,
           "a second fetch of the same asset is delivered");
    expect([Downloads[OkFile] integerValue] == before, "a second fetch reuses the cached file and downloads nothing");
}

static void CheckProgressOnce(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"fresh");
    WaitFor(fetch, 30);
    NSUInteger ones = 0;
    for (NSString *event in fetch.events) {
        if ([event isEqualToString:@"progress 1.000"]) {
            ones++;
        }
    }
    expect(fetch.error == nil && ones == 1, "progress 1.0 is reported once for a record, not once per step");
}

static void CheckPlainHTTP(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"plain");
    WaitFor(fetch, 30);
    expect(fetch.finished && fetch.error != nil && fetch.record == nil,
           "a plain http download address is refused while the server is https");
    expect(AssetFiles().count == 0 && !HasPartial(), "a refused plain http download leaves no file");
}

static void CheckShort(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"short");
    expect(WaitFor(fetch, 30) && fetch.error != nil && fetch.record == nil,
           "a download shorter than its answer's size fails its record");
    expect(AssetFiles().count == 0 && !HasPartial(), "a short download leaves neither a file nor a partial file");
}

static void CheckMissing(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"missing");
    expect(WaitFor(fetch, 30) && fetch.error != nil && fetch.error.code == CKErrorNetworkFailure,
           "a download the server refuses fails its record with CKErrorNetworkFailure");
    expect(AssetFiles().count == 0 && !HasPartial(), "a refused download leaves no file");
}

static void CheckCancel(CKDatabase *database)
{
    ClearCache();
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
           "a cancelled download answers its record with CKErrorOperationCancelled");
    expect(finished && fetch.finishedAt - cancelledAt < 5, "a cancelled download stops at once, not at the end of the file");
    expect(!HasPartial(), "a cancelled download leaves no partial file");
}

static void CheckCancelTopLevel(CKDatabase *database)
{
    ClearCache();
    AssetFetch *fetch = StartFetch(database, @"slow");
    for (int attempt = 0; attempt < 500 && PartialBytes() == 0; attempt++) {
        usleep(20000);
    }
    [fetch.operation cancel];
    WaitFor(fetch, 10);
    expect(fetch.finished && fetch.operationError != nil && fetch.operationError.domain == CKErrorDomain
           && fetch.operationError.code == CKErrorOperationCancelled,
           "a cancelled fetch reports CKErrorOperationCancelled as its operation error, not a partial failure");
}

static void CheckNested(CKDatabase *database)
{
    ClearCache();
    __block BOOL innerFinished = NO;
    __block NSError *innerError = nil;
    dispatch_semaphore_t outerDone = dispatch_semaphore_create(0);
    CKFetchRecordsOperation *outer = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"ok"]]];
    outer.database = database;
    outer.perRecordCompletionBlock = ^(CKRecord *record, CKRecordID *recordID, NSError *error) {
        AssetFetch *inner = StartFetch(database, @"fresh");
        innerFinished = WaitFor(inner, 20);
        innerError = inner.error;
    };
    outer.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        dispatch_semaphore_signal(outerDone);
    };
    [Queue addOperation:outer];
    dispatch_semaphore_wait(outerDone, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC));
    expect(innerFinished && innerError == nil,
           "a second fetch that downloads, awaited inside the first one's completion, finishes");
}

static void CheckConcurrentSame(CKDatabase *database)
{
    ClearCache();
    AssetFetch *one = StartFetch(database, @"fresh");
    AssetFetch *two = StartFetch(database, @"fresh");
    BOOL firstDone = WaitFor(one, 30);
    BOOL secondDone = WaitFor(two, 30);
    NSData *first = [one.record[@"picture"] fileURL] ? [NSData dataWithContentsOfURL:[one.record[@"picture"] fileURL]] : nil;
    NSData *second = [two.record[@"picture"] fileURL] ? [NSData dataWithContentsOfURL:[two.record[@"picture"] fileURL]] : nil;
    expect(firstDone && secondDone && one.error == nil && two.error == nil, "two fetches of one asset at once both succeed");
    expect([first isEqualToData:OkBytesData()] && [second isEqualToData:OkBytesData()],
           "two fetches of one asset at once each hold the whole file, with its bytes");
    expect(!HasPartial(), "two fetches of one asset at once leave no partial file");
}

static void CheckManyConcurrent(CKDatabase *database)
{
    ClearCache();
    NSMutableArray *fetches = [NSMutableArray array];
    for (NSUInteger index = 0; index < 40; index++) {
        [fetches addObject:StartFetch(database, [NSString stringWithFormat:@"f%lu", (unsigned long)index])];
    }
    BOOL all = YES;
    for (AssetFetch *fetch in fetches) {
        all = WaitFor(fetch, 60) && fetch.error == nil && fetch.record != nil && all;
    }
    NSUInteger intact = 0;
    for (AssetFetch *fetch in fetches) {
        NSURL *file = [fetch.record[@"picture"] fileURL];
        if (file && [[NSData dataWithContentsOfURL:file] isEqualToData:[OkBytesData() subdataWithRange:NSMakeRange(0, SmallBytes)]]) {
            intact++;
        }
    }
    expect(all && intact == 40, "forty assets fetched at once are all delivered with their bytes");
}

static void CheckCancelStorm(CKDatabase *database)
{
    ClearCache();
    NSUInteger late = 0;
    for (NSUInteger index = 0; index < 40; index++) {
        AssetFetch *fetch = StartFetch(database, @"slow");
        usleep((useconds_t)((index * 53) % 2000));
        [fetch.operation cancel];
        CFAbsoluteTime cancelledAt = CFAbsoluteTimeGetCurrent();
        if (!WaitFor(fetch, 3) || fetch.finishedAt - cancelledAt > 3) {
            late++;
            WaitFor(fetch, 15);
        }
    }
    expect(late == 0, "a cancel at any moment of a download ends it within 3 seconds");
    expect(!HasPartial(), "cancelled downloads leave no partial file");
}

static void CheckManyRecords(void)
{
    NSMutableArray *records = [NSMutableArray array];
    for (NSUInteger index = 0; index < 6000; index++) {
        [records addObject:[[CKRecord alloc] initWithRecordType:@"Photo" recordID:[[CKRecordID alloc] initWithRecordName:[NSString stringWithFormat:@"r%05lu", (unsigned long)index]]]];
    }
    __block NSUInteger delivered = 0;
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    NSThread *thread = [[NSThread alloc] initWithBlock:^{
        RevenantCKPrepareRecords(records, nil, nil, ^(CKRecord *record, NSError *error) {
            @synchronized (records) {
                delivered++;
            }
        }, ^{
            dispatch_semaphore_signal(finished);
        });
    }];
    thread.stackSize = 512 * 1024;
    [thread start];
    BOOL done = dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC)) == 0;
    expect(done && delivered == 6000, "six thousand records without assets are delivered one by one on a 512 KB thread");
}

static void CheckChangesOK(CKDatabase *database)
{
    ClearCache();
    __block CKRecord *changed = nil;
    __block CKServerChangeToken *token = nil;
    __block NSError *error = nil;
    __block BOOL done = NO;
    CKFetchRecordChangesOperation *operation = [[CKFetchRecordChangesOperation alloc] initWithRecordZoneID:[[CKRecordZoneID alloc] initWithZoneName:@"ok-zone" ownerName:CKOwnerDefaultName] previousServerChangeToken:nil];
    operation.database = database;
    operation.recordChangedBlock = ^(CKRecord *record) {
        changed = record;
    };
    operation.fetchRecordChangesCompletionBlock = ^(CKServerChangeToken *newToken, NSData *data, NSError *operationError) {
        token = newToken;
        error = operationError;
        done = YES;
    };
    [ChangesQueue addOperation:operation];
    for (int attempt = 0; attempt < 3000 && !done; attempt++) {
        usleep(10000);
    }
    NSURL *file = [changed[@"picture"] fileURL];
    expect(done && error == nil && changed != nil && file != nil, "a changed record with an asset is delivered with a local fileURL");
    expect([[NSData dataWithContentsOfURL:file] isEqualToData:OkBytesData()], "the changed record's file holds its bytes");
    expect([[[NSString alloc] initWithData:RevenantCKSystemFieldsSnapshotToken(token) encoding:NSUTF8StringEncoding] isEqualToString:@"tok-2"],
           "the changes answer hands out its token when every download succeeded");
}

static void CheckChangesFailure(CKDatabase *database)
{
    ClearCache();
    __block NSError *error = nil;
    __block CKServerChangeToken *token = nil;
    __block BOOL done = NO;
    CKFetchRecordChangesOperation *operation = [[CKFetchRecordChangesOperation alloc] initWithRecordZoneID:[[CKRecordZoneID alloc] initWithZoneName:@"missing-zone" ownerName:CKOwnerDefaultName] previousServerChangeToken:nil];
    operation.database = database;
    operation.fetchRecordChangesCompletionBlock = ^(CKServerChangeToken *newToken, NSData *data, NSError *operationError) {
        token = newToken;
        error = operationError;
        done = YES;
    };
    [ChangesQueue addOperation:operation];
    for (int attempt = 0; attempt < 3000 && !done; attempt++) {
        usleep(10000);
    }
    NSString *handedOut = token ? [[NSString alloc] initWithData:RevenantCKSystemFieldsSnapshotToken(token) encoding:NSUTF8StringEncoding] : nil;
    expect(done && error != nil, "a changed record whose download fails is reported in the operation's error");
    expect(![handedOut isEqualToString:@"tok-3"],
           "a failed download does not hand out the changes token that would skip the record");
}

static void CheckZoneChangesFailure(CKDatabase *database)
{
    ClearCache();
    __block NSError *zoneError = nil;
    __block CKServerChangeToken *token = nil;
    __block BOOL done = NO;
    CKRecordZoneID *zone = [[CKRecordZoneID alloc] initWithZoneName:@"missing-zone" ownerName:CKOwnerDefaultName];
    CKFetchRecordZoneChangesOperation *operation = [[CKFetchRecordZoneChangesOperation alloc] initWithRecordZoneIDs:@[zone]
        configurationsByRecordZoneID:@{zone: [[CKFetchRecordZoneChangesConfiguration alloc] init]}];
    operation.database = database;
    operation.recordZoneFetchCompletionBlock = ^(CKRecordZoneID *zoneID, CKServerChangeToken *newToken, NSData *data, BOOL moreComing, NSError *recordZoneError) {
        token = newToken;
        zoneError = recordZoneError;
        done = YES;
    };
    [ChangesQueue addOperation:operation];
    for (int attempt = 0; attempt < 3000 && !done; attempt++) {
        usleep(10000);
    }
    NSString *handedOut = token ? [[NSString alloc] initWithData:RevenantCKSystemFieldsSnapshotToken(token) encoding:NSUTF8StringEncoding] : nil;
    expect(done && zoneError != nil, "a zone whose changed record's download fails reports the error for the zone");
    expect(![handedOut isEqualToString:@"tok-3"],
           "a zone with a failed download does not hand out the token that would skip the record");
}

static void CheckZoneOptions(void)
{
    CKRecordZoneID *zone = [[CKRecordZoneID alloc] initWithZoneName:@"options-zone" ownerName:CKOwnerDefaultName];
    CKFetchRecordZoneChangesOptions *options = [[CKFetchRecordZoneChangesOptions alloc] init];
    options.resultsLimit = 7;
    CKFetchRecordZoneChangesOperation *operation = [[CKFetchRecordZoneChangesOperation alloc] initWithRecordZoneIDs:@[zone]
                                                                                              optionsByRecordZoneID:@{zone: options}];
    expect(operation.optionsByRecordZoneID[zone].resultsLimit == 7, "the options given for a zone are kept by the operation");
}

static void CheckZonesOneAtATime(CKDatabase *database)
{
    NSMutableArray *zones = [NSMutableArray array];
    for (NSUInteger index = 0; index < ManyZones; index++) {
        [zones addObject:[[CKRecordZoneID alloc] initWithZoneName:[NSString stringWithFormat:@"many-zone-%lu", (unsigned long)index]
                                                        ownerName:CKOwnerDefaultName]];
    }
    NSLock *lock = [[NSLock alloc] init];
    __block NSInteger inside = 0;
    __block BOOL overlapped = NO;
    __block NSUInteger calls = 0;
    void (^enter)(void) = ^{
        [lock lock];
        inside++;
        calls++;
        overlapped = overlapped || inside > 1;
        [lock unlock];
        usleep(500);
        [lock lock];
        inside--;
        [lock unlock];
    };
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    CKFetchRecordZoneChangesOperation *operation = [[CKFetchRecordZoneChangesOperation alloc] initWithRecordZoneIDs:zones
                                                                                       configurationsByRecordZoneID:nil];
    operation.database = database;
    operation.recordChangedBlock = ^(CKRecord *record) { enter(); };
    operation.recordWithIDWasDeletedBlock = ^(CKRecordID *recordID, CKRecordType type) { enter(); };
    operation.recordZoneFetchCompletionBlock = ^(CKRecordZoneID *zoneID, CKServerChangeToken *token, NSData *data, BOOL more, NSError *error) { enter(); };
    operation.fetchRecordZoneChangesCompletionBlock = ^(NSError *error) { dispatch_semaphore_signal(done); };
    [ChangesQueue addOperation:operation];
    BOOL finished = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC)) == 0;
    expect(finished && calls == ManyZones * (RecordsOfAZone + 2), "every record, deletion and completion of six changed zones is delivered");
    expect(!overlapped, "the blocks of a changes operation never run at the same time, whatever the number of zones");
}

static void CheckList(CKDatabase *database)
{
    ClearCache();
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
    record[@"pictures"] = @[[[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:[Folder stringByAppendingPathComponent:OkFile]]]];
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
        MemoryStore = [[MemoryWebAuthStore alloc] init];
        NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) firstObject];
        AssetsFolder = [caches stringByAppendingPathComponent:@"org.revenant.cloudkit/assets"];
        WriteFixtures();

        RevenantLoopbackServer *server = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
            return AssetAnswer(request);
        }];
        expect([server start], "the loopback server starts for the asset checks");
        ServerPort = server.port;
        [RevenantLoopbackProtocol routeAppleCloudKitToPort:server.port];
        Queue = [[NSOperationQueue alloc] init];
        ChangesQueue = [[NSOperationQueue alloc] init];
        CKDatabase *database = [[CKContainer containerWithIdentifier:Container] publicCloudDatabase];
        CKDatabase *privateDatabase = [[CKContainer containerWithIdentifier:Container] privateCloudDatabase];
        object_setIvar([RevenantCKCredentials shared], class_getInstanceVariable([RevenantCKCredentials class], "_store"), MemoryStore);
        [[RevenantCKCredentials shared] setWebAuthToken:@"host-web+/=" forContainer:Container environment:@"development"];

        CheckOk(database);
        CheckProgressOnce(database);
        CheckPlainHTTP(database);
        CheckShort(database);
        CheckMissing(database);
        CheckCancel(database);
        CheckCancelTopLevel(database);
        CheckNested(database);
        CheckConcurrentSame(database);
        CheckChangesOK(privateDatabase);
        CheckChangesFailure(privateDatabase);
        CheckZoneChangesFailure(privateDatabase);
        CheckZoneOptions();
        CheckZonesOneAtATime(privateDatabase);
        CheckList(database);
        CheckSaveList(database);
        CheckManyConcurrent(database);
        CheckCancelStorm(database);
        CheckManyRecords();

        [RevenantLoopbackProtocol unroute];
        [server stop];
        printf("ASSETS checks=%d failures=%d\n", checks, failures);
    }
    return 0;
}
