#import "../app/revenant_check.h"
#import "../app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <math.h>

static NSString *const OperationsContainer = @"iCloud.org.revenant.operations";

static NSString *OperationsMD5Hex(NSData *data)
{
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString string];
    for (int index = 0; index < CC_MD5_DIGEST_LENGTH; index++) {
        [hex appendFormat:@"%02x", digest[index]];
    }
    return hex;
}

static NSDictionary *OperationsRecordDocument(NSString *name, NSDictionary *zone, NSDictionary *fields)
{
    return @{@"recordName": name, @"recordType": @"Note", @"zoneID": zone ?: @{}, @"fields": fields,
             @"recordChangeTag": @"tag-1",
             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
}

@interface OperationsFixture : NSObject
@property (nonatomic, strong) NSMutableArray *arrivals;
@property (nonatomic, strong) NSMutableArray *uploads;
@property (nonatomic, strong) NSMutableArray *modifies;
@property (nonatomic, strong) NSMutableArray *queryMarkers;
@property (nonatomic, copy) NSString *authorization;
@property (nonatomic, copy) NSString *containerHeader;
- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request;
- (NSUInteger)countOfArrivals;
- (NSArray *)arrivalsSince:(NSUInteger)mark;
@end

@implementation OperationsFixture

@synthesize arrivals = _arrivals;
@synthesize uploads = _uploads;
@synthesize modifies = _modifies;
@synthesize queryMarkers = _queryMarkers;
@synthesize authorization = _authorization;
@synthesize containerHeader = _containerHeader;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _arrivals = [NSMutableArray array];
        _uploads = [NSMutableArray array];
        _modifies = [NSMutableArray array];
        _queryMarkers = [NSMutableArray array];
    }
    return self;
}

- (void)arrive:(NSString *)event
{
    @synchronized (self) {
        [self.arrivals addObject:event];
    }
}

- (NSUInteger)countOfArrivals
{
    @synchronized (self) {
        return self.arrivals.count;
    }
}

- (NSArray *)arrivalsSince:(NSUInteger)mark
{
    @synchronized (self) {
        return [self.arrivals subarrayWithRange:NSMakeRange(mark, self.arrivals.count - mark)];
    }
}

- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request
{
    @synchronized (self) {
        self.authorization = request.headers[@"authorization"];
        self.containerHeader = request.headers[@"x-cloudkit-container"];
    }
    if ([request.path hasPrefix:@"/upload/"]) {
        NSString *md5 = OperationsMD5Hex(request.body);
        @synchronized (self) {
            [self.uploads addObject:@{@"path": request.path, @"size": @(request.body.length), @"md5": md5}];
        }
        [self arrive:@"upload"];
        return [RevenantLoopbackResponse responseWithJSON:@{@"singleFile": @{
            @"wrappingKey": @"wrap", @"fileChecksum": md5, @"receipt": @"receipt",
            @"referenceChecksum": @"reference", @"size": @(request.body.length)}}];
    }
    NSDictionary *body = [NSJSONSerialization JSONObjectWithData:request.body options:0 error:NULL];
    NSDictionary *zone = [body[@"zoneID"] isKindOfClass:[NSDictionary class]] ? body[@"zoneID"] : nil;
    NSString *zoneName = zone[@"zoneName"];
    if ([request.path hasSuffix:@"/assets/upload"]) {
        [self arrive:[NSString stringWithFormat:@"assets/upload zone=%@", zoneName]];
        if ([zoneName isEqualToString:@"slow"]) {
            [NSThread sleepForTimeInterval:1.5];
        }
        NSMutableArray *tokens = [NSMutableArray array];
        for (NSDictionary *token in body[@"tokens"]) {
            NSString *url = [NSString stringWithFormat:@"https://upload.apple-cloudkit.com/upload/%@/%@",
                             token[@"recordName"], token[@"fieldName"]];
            [tokens addObject:@{@"recordName": token[@"recordName"], @"fieldName": token[@"fieldName"], @"url": url}];
        }
        return [RevenantLoopbackResponse responseWithJSON:@{@"tokens": tokens}];
    }
    if ([request.path hasSuffix:@"/records/lookup"]) {
        NSString *name = [body[@"records"] firstObject][@"recordName"];
        [self arrive:[NSString stringWithFormat:@"records/lookup name=%@", name]];
        if ([name isEqualToString:@"slow"]) {
            [NSThread sleepForTimeInterval:1.5];
        }
        NSDictionary *fields = @{@"title": @{@"type": @"STRING", @"value": @"Milk"}};
        return [RevenantLoopbackResponse responseWithJSON:@{@"records": @[OperationsRecordDocument(name, zone, fields)]}];
    }
    if ([request.path hasSuffix:@"/records/query"]) {
        NSString *marker = body[@"continuationMarker"];
        @synchronized (self) {
            [self.queryMarkers addObject:marker ?: @""];
        }
        [self arrive:@"records/query"];
        NSDictionary *fields = @{@"title": @{@"type": @"STRING", @"value": @"Milk"}};
        if (marker) {
            return [RevenantLoopbackResponse responseWithJSON:@{@"records": @[OperationsRecordDocument(@"second", zone, fields)]}];
        }
        return [RevenantLoopbackResponse responseWithJSON:@{
            @"records": @[OperationsRecordDocument(@"first", zone, fields)], @"continuationMarker": @"page-2"}];
    }
    if ([request.path hasSuffix:@"/records/modify"]) {
        [self arrive:@"records/modify"];
        @synchronized (self) {
            [self.modifies addObject:body];
        }
        NSMutableArray *records = [NSMutableArray array];
        for (NSDictionary *operation in body[@"operations"]) {
            NSDictionary *record = operation[@"record"];
            [records addObject:OperationsRecordDocument(record[@"recordName"], zone, record[@"fields"] ?: @{})];
        }
        return [RevenantLoopbackResponse responseWithJSON:@{@"records": records}];
    }
    return nil;
}

@end

static BOOL OperationsWait(BOOL (^done)(void), NSTimeInterval seconds)
{
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [limit timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    return done();
}

static void OperationsExpect(NSString *check, BOOL ok, NSString *detail, int negative)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail ?: @"(nil)");
}

static CKRecordZoneID *OperationsZone(NSString *name)
{
    return [[CKRecordZoneID alloc] initWithZoneName:name ownerName:CKOwnerDefaultName];
}

static void OperationsSetContainer(CKOperation *operation)
{
    CKOperationConfiguration *configuration = [[CKOperationConfiguration alloc] init];
    configuration.container = [CKContainer containerWithIdentifier:OperationsContainer];
    operation.configuration = configuration;
}

static NSURL *OperationsAssetFile(NSString *name, NSUInteger size)
{
    NSMutableData *bytes = [NSMutableData dataWithLength:size];
    uint8_t *cursor = bytes.mutableBytes;
    for (NSUInteger index = 0; index < size; index++) {
        cursor[index] = (uint8_t)(index * 31 + 7);
    }
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    [bytes writeToURL:url atomically:NO];
    return url;
}

static void OperationsFetch(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    __block CKRecord *fetched = nil;
    __block NSError *fetchError = nil;
    __block BOOL fetchDone = NO;
    __block BOOL progressed = NO;
    CKFetchRecordsOperation *fetch = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"milk"]]];
    fetch.perRecordProgressBlock = ^(CKRecordID *recordID, double progress) {
        if (progress == 1.0) {
            progressed = YES;
        }
    };
    fetch.perRecordCompletionBlock = ^(CKRecord *record, CKRecordID *recordID, NSError *error) {
        fetched = record;
    };
    fetch.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        fetchError = error;
        fetchDone = YES;
    };
    OperationsSetContainer(fetch);
    [queue addOperation:fetch];
    OperationsWait(^{ return fetchDone; }, 10);
    OperationsExpect(@"a fetch on a queue finishes without error", fetchError == nil, [fetchError description], negative);
    OperationsExpect(@"a fetched record has its title", [fetched[@"title"] isEqual:@"Milk"], [fetched[@"title"] description], negative);
    OperationsExpect(@"a fetched record has its creation date from the answer",
                     fabs(fetched.creationDate.timeIntervalSince1970 - 1700000000.0) < 0.5,
                     [fetched.creationDate description], negative);
    OperationsExpect(@"a fetched record names its creator", [fetched.creatorUserRecordID.recordName isEqual:@"_user"],
                     fetched.creatorUserRecordID.recordName, negative);
    OperationsExpect(@"a fetch reports progress 1.0 for each record", progressed, @"no progress", negative);
    OperationsExpect(@"a request carries the bearer token of the container",
                     [fixture.authorization hasPrefix:@"Bearer "] && [[fixture.authorization componentsSeparatedByString:@"."] count] == 3,
                     fixture.authorization, negative);
    OperationsExpect(@"a request names its container", [fixture.containerHeader isEqual:OperationsContainer],
                     fixture.containerHeader, negative);
}

static void OperationsReleased(CKDatabase *database, int negative)
{
    __block BOOL queued = NO;
    __block BOOL started = NO;
    __block CKRecord *queuedRecord = nil;
    __block CKRecord *startedRecord = nil;
    @autoreleasepool {
        CKFetchRecordsOperation *released = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"milk"]]];
        released.perRecordCompletionBlock = ^(CKRecord *record, CKRecordID *recordID, NSError *error) {
            queuedRecord = record;
        };
        released.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
            queued = YES;
        };
        [database addOperation:released];
        CKFetchRecordsOperation *direct = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"milk"]]];
        direct.perRecordCompletionBlock = ^(CKRecord *record, CKRecordID *recordID, NSError *error) {
            startedRecord = record;
        };
        direct.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
            started = YES;
        };
        OperationsSetContainer(direct);
        [direct start];
    }
    OperationsWait(^BOOL {
        return queued && started;
    }, 10);
    OperationsExpect(@"an operation released by its caller still answers on a database queue", queued && queuedRecord != nil,
                     @"no answer", negative);
    OperationsExpect(@"an operation started without a queue and released still answers", started && startedRecord != nil,
                     @"no answer", negative);
}

static void OperationsQuery(NSOperationQueue *queue, CKDatabase *database, OperationsFixture *fixture, int negative)
{
    __block NSMutableArray *names = [NSMutableArray array];
    __block CKQueryCursor *firstCursor = nil;
    __block CKQueryCursor *lastCursor = nil;
    __block NSError *firstError = nil;
    __block NSError *lastError = nil;
    __block BOOL firstDone = NO;
    __block BOOL lastDone = NO;
    CKQuery *query = [[CKQuery alloc] initWithRecordType:@"Note" predicate:[NSPredicate predicateWithFormat:@"title == %@", @"Milk"]];
    CKQueryOperation *first = [[CKQueryOperation alloc] initWithQuery:query];
    first.zoneID = OperationsZone(@"Notes");
    first.recordFetchedBlock = ^(CKRecord *record) {
        @synchronized (names) {
            [names addObject:record.recordID.recordName];
        }
    };
    first.queryCompletionBlock = ^(CKQueryCursor *cursor, NSError *error) {
        firstCursor = cursor;
        firstError = error;
        firstDone = YES;
    };
    OperationsSetContainer(first);
    [queue addOperation:first];
    OperationsWait(^{ return firstDone; }, 10);
    CKQueryOperation *second = [[CKQueryOperation alloc] initWithCursor:firstCursor];
    second.recordFetchedBlock = ^(CKRecord *record) {
        @synchronized (names) {
            [names addObject:record.recordID.recordName];
        }
    };
    second.queryCompletionBlock = ^(CKQueryCursor *cursor, NSError *error) {
        lastCursor = cursor;
        lastError = error;
        lastDone = YES;
    };
    OperationsSetContainer(second);
    [queue addOperation:second];
    OperationsWait(^{ return lastDone; }, 10);
    OperationsExpect(@"a query follows its continuation to the end", firstError == nil && lastError == nil && firstCursor != nil,
                     [NSString stringWithFormat:@"%@ %@", firstError, lastError], negative);
    OperationsExpect(@"a query returns the records of both pages in order",
                     [names isEqualToArray:@[@"first", @"second"]], [names componentsJoinedByString:@","], negative);
    OperationsExpect(@"the last page has no cursor", lastCursor == nil, @"a cursor remains", negative);
    OperationsExpect(@"the continuation sends the marker of the first page",
                     [fixture.queryMarkers containsObject:@"page-2"], [fixture.queryMarkers componentsJoinedByString:@","], negative);
}

static void OperationsModifyWithAsset(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    NSUInteger size = 300 * 1024;
    NSURL *file = OperationsAssetFile(@"operations-photo.bin", size);
    NSData *expected = [NSData dataWithContentsOfURL:file];
    CKRecord *note = [[CKRecord alloc] initWithRecordType:@"Note" recordID:[[CKRecordID alloc] initWithRecordName:@"photo" zoneID:OperationsZone(@"Notes")]];
    note[@"picture"] = [[CKAsset alloc] initWithFileURL:file];
    note[@"title"] = @"Photo";
    __block NSArray *saved = nil;
    __block NSError *saveError = nil;
    __block BOOL saveDone = NO;
    CKModifyRecordsOperation *save = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:@[note] recordIDsToDelete:nil];
    save.modifyRecordsCompletionBlock = ^(NSArray *records, NSArray *deleted, NSError *error) {
        saved = records;
        saveError = error;
        saveDone = YES;
    };
    OperationsSetContainer(save);
    [queue addOperation:save];
    OperationsWait(^{ return saveDone; }, 20);
    OperationsExpect(@"a save with an asset finishes without error", saveError == nil, [saveError description], negative);
    OperationsExpect(@"the saved record comes back", saved.count == 1, [NSString stringWithFormat:@"%lu records", (unsigned long)saved.count], negative);
    NSString *digest = OperationsMD5Hex(expected);
    __block BOOL uploaded = NO;
    @synchronized (fixture) {
        for (NSDictionary *upload in fixture.uploads) {
            uploaded = uploaded || ([upload[@"md5"] isEqual:digest] && [upload[@"size"] unsignedIntegerValue] == size);
        }
    }
    OperationsExpect(@"the file reaches the upload URL with its bytes and size", uploaded, @"no matching upload", negative);
    NSDictionary *sent = nil;
    @synchronized (fixture) {
        sent = [[fixture.modifies lastObject][@"operations"] firstObject];
    }
    NSDictionary *picture = sent[@"record"][@"fields"][@"picture"][@"value"];
    OperationsExpect(@"the save names the uploaded file by its checksum", [picture[@"fileChecksum"] isEqual:digest],
                     [picture description], negative);
}

static void OperationsCancelBeforeStart(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    NSUInteger mark = [fixture countOfArrivals];
    __block NSError *cancelError = nil;
    __block BOOL done = NO;
    CKFetchRecordsOperation *cancelled = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"cancelled"]]];
    cancelled.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        cancelError = error;
        done = YES;
    };
    OperationsSetContainer(cancelled);
    [cancelled cancel];
    [queue addOperation:cancelled];
    OperationsWait(^{ return done; }, 10);
    OperationsExpect(@"an operation cancelled before it starts answers CKErrorOperationCancelled",
                     [cancelError.domain isEqual:CKErrorDomain] && cancelError.code == CKErrorOperationCancelled,
                     [cancelError description], negative);
    OperationsExpect(@"an operation cancelled before it starts sends no request",
                     [[fixture arrivalsSince:mark] count] == 0, [[fixture arrivalsSince:mark] componentsJoinedByString:@","], negative);
}

static void OperationsCancelInFlight(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    __block NSInteger calls = 0;
    __block BOOL done = NO;
    CKFetchRecordsOperation *slow = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"slow"]]];
    slow.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        calls++;
        done = YES;
    };
    OperationsSetContainer(slow);
    [queue addOperation:slow];
    BOOL arrived = OperationsWait(^{ return [[fixture arrivalsSince:0] containsObject:@"records/lookup name=slow"]; }, 10);
    [slow cancel];
    OperationsWait(^BOOL {
        return done && slow.isFinished;
    }, 10);
    OperationsExpect(@"a request is in flight when its operation is cancelled", arrived, @"the request did not arrive", negative);
    OperationsExpect(@"a cancelled operation in flight finishes once", calls == 1 && slow.isFinished,
                     [NSString stringWithFormat:@"%ld calls, finished %d", (long)calls, slow.isFinished], negative);
}

static void OperationsCancelBetweenUploads(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    NSUInteger mark = [fixture countOfArrivals];
    NSURL *slowFile = OperationsAssetFile(@"operations-slow.bin", 64 * 1024);
    NSURL *fastFile = OperationsAssetFile(@"operations-fast.bin", 64 * 1024);
    CKRecord *slowNote = [[CKRecord alloc] initWithRecordType:@"Note" recordID:[[CKRecordID alloc] initWithRecordName:@"slow-note" zoneID:OperationsZone(@"slow")]];
    slowNote[@"picture"] = [[CKAsset alloc] initWithFileURL:slowFile];
    CKRecord *fastNote = [[CKRecord alloc] initWithRecordType:@"Note" recordID:[[CKRecordID alloc] initWithRecordName:@"fast-note" zoneID:OperationsZone(@"fast")]];
    fastNote[@"picture"] = [[CKAsset alloc] initWithFileURL:fastFile];
    __block NSInteger calls = 0;
    __block NSError *cancelError = nil;
    __block BOOL done = NO;
    CKModifyRecordsOperation *both = [[CKModifyRecordsOperation alloc] initWithRecordsToSave:@[slowNote, fastNote] recordIDsToDelete:nil];
    both.modifyRecordsCompletionBlock = ^(NSArray *records, NSArray *deleted, NSError *error) {
        calls++;
        cancelError = error;
        done = YES;
    };
    OperationsSetContainer(both);
    [queue addOperation:both];
    BOOL arrived = OperationsWait(^{ return [[fixture arrivalsSince:mark] containsObject:@"assets/upload zone=slow"]; }, 10);
    [both cancel];
    OperationsWait(^BOOL {
        return done && both.isFinished;
    }, 10);
    NSArray *later = [fixture arrivalsSince:mark];
    OperationsExpect(@"the upload of the first zone is in flight when the save is cancelled", arrived, @"no upload arrived", negative);
    OperationsExpect(@"a save cancelled between uploads answers CKErrorOperationCancelled once",
                     calls == 1 && [cancelError.domain isEqual:CKErrorDomain] && cancelError.code == CKErrorOperationCancelled,
                     [cancelError description], negative);
    OperationsExpect(@"a save cancelled between uploads sends no later upload or modify",
                     ![later containsObject:@"assets/upload zone=fast"] && ![later containsObject:@"records/modify"] && ![later containsObject:@"upload"],
                     [later componentsJoinedByString:@","], negative);
}

static void OperationsDatabaseConvenience(CKDatabase *database, int negative)
{
    __block CKRecord *fetched = nil;
    __block NSError *fetchError = nil;
    __block BOOL fetchDone = NO;
    [database fetchRecordWithID:[[CKRecordID alloc] initWithRecordName:@"milk"] completionHandler:^(CKRecord *record, NSError *error) {
        fetched = record;
        fetchError = error;
        fetchDone = YES;
    }];
    OperationsWait(^{ return fetchDone; }, 10);
    OperationsExpect(@"fetchRecordWithID returns the record", fetched != nil && fetchError == nil, [fetchError description], negative);
    CKRecord *note = [[CKRecord alloc] initWithRecordType:@"Note" recordID:[[CKRecordID alloc] initWithRecordName:@"second-note"]];
    note[@"title"] = @"Second";
    __block CKRecord *saved = nil;
    __block NSError *saveError = nil;
    __block BOOL saveDone = NO;
    [database saveRecord:note completionHandler:^(CKRecord *record, NSError *error) {
        saved = record;
        saveError = error;
        saveDone = YES;
    }];
    OperationsWait(^{ return saveDone; }, 10);
    OperationsExpect(@"saveRecord returns the saved record with its change tag",
                     saved != nil && saveError == nil && [saved.recordChangeTag isEqual:@"tag-1"], [saveError description], negative);
}

REVENANT_CASE(cloudkit_operations)
{
    OperationsFixture *fixture = [[OperationsFixture alloc] init];
    RevenantLoopbackServer *server = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [fixture answer:request];
    }];
    OperationsExpect(@"the loopback server starts", [server start], @"no socket", negative);
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:server.port];

    CKContainer *container = [CKContainer containerWithIdentifier:OperationsContainer];
    CKDatabase *database = [container privateCloudDatabase];
    NSOperationQueue *queue = [[NSOperationQueue alloc] init];
    queue.maxConcurrentOperationCount = 2;

    OperationsFetch(queue, fixture, negative);
    OperationsReleased(database, negative);
    OperationsQuery(queue, database, fixture, negative);
    OperationsModifyWithAsset(queue, fixture, negative);
    OperationsCancelBeforeStart(queue, fixture, negative);
    OperationsCancelInFlight(queue, fixture, negative);
    OperationsCancelBetweenUploads(queue, fixture, negative);
    OperationsDatabaseConvenience(database, negative);

    [RevenantLoopbackProtocol unroute];
    [server stop];
}
