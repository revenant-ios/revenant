#import "../app/revenant_check.h"
#import "../app/revenant_loopback.h"
#import <CloudKit/CloudKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const OperationsContainer = @"iCloud.org.revenant.operations";
static NSString *const OperationsAPIToken = @"test-api-token";
static NSString *const OperationsSignInURL = @"https://icloud.example.invalid/signin";
static NSString *const OperationsInitialToken = @"seed+/=1";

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

static NSString *OperationsEscapeToken(NSString *token)
{
    NSString *text = [token stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    text = [text stringByReplacingOccurrencesOfString:@"/" withString:@"%2F"];
    return [text stringByReplacingOccurrencesOfString:@"=" withString:@"%3D"];
}

static NSDictionary *OperationsRecordDocument(NSString *name, NSDictionary *zone, NSDictionary *fields)
{
    return @{@"recordName": name, @"recordType": @"Note", @"zoneID": zone ?: @{}, @"fields": fields,
             @"recordChangeTag": @"tag-1",
             @"created": @{@"timestamp": @1700000000000LL, @"userRecordName": @"_user"},
             @"modified": @{@"timestamp": @1700000001000LL, @"userRecordName": @"_user"}};
}

static RevenantLoopbackResponse *OperationsJSON(NSInteger status, id json)
{
    return [RevenantLoopbackResponse responseWithStatus:status body:[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL]];
}

@interface OperationsFixture : NSObject
@property (nonatomic, strong) NSMutableArray *arrivals;
@property (nonatomic, strong) NSMutableArray *uploads;
@property (nonatomic, strong) NSMutableArray *modifies;
@property (nonatomic, strong) NSMutableArray *queryMarkers;
@property (nonatomic, strong) NSMutableArray *issuedTokens;
@property (nonatomic, copy) NSString *currentWebToken;
@property (nonatomic, copy) NSString *lastQuery;
@property (nonatomic, copy) NSString *lastPath;
@property (nonatomic, copy) NSString *firstPrivateQuery;
@property (nonatomic, assign) BOOL authorizationSeen;
@property (nonatomic, assign) NSUInteger refusals;
- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request;
- (NSUInteger)countOfArrivals;
- (NSArray *)arrivalsSince:(NSUInteger)mark;
- (NSUInteger)countOfIssuedTokens;
- (NSString *)latestIssuedToken;
- (NSString *)issuedTokenAt:(NSUInteger)index;
@end

@implementation OperationsFixture

@synthesize arrivals = _arrivals;
@synthesize uploads = _uploads;
@synthesize modifies = _modifies;
@synthesize queryMarkers = _queryMarkers;
@synthesize issuedTokens = _issuedTokens;
@synthesize currentWebToken = _currentWebToken;
@synthesize lastQuery = _lastQuery;
@synthesize lastPath = _lastPath;
@synthesize firstPrivateQuery = _firstPrivateQuery;
@synthesize authorizationSeen = _authorizationSeen;
@synthesize refusals = _refusals;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _arrivals = [NSMutableArray array];
        _uploads = [NSMutableArray array];
        _modifies = [NSMutableArray array];
        _queryMarkers = [NSMutableArray array];
        _issuedTokens = [NSMutableArray array];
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

- (NSUInteger)countOfIssuedTokens
{
    @synchronized (self) {
        return self.issuedTokens.count;
    }
}

- (NSString *)latestIssuedToken
{
    @synchronized (self) {
        return self.issuedTokens.lastObject;
    }
}

- (NSString *)issuedTokenAt:(NSUInteger)index
{
    @synchronized (self) {
        return index < self.issuedTokens.count ? self.issuedTokens[index] : nil;
    }
}

- (NSString *)rotateToken
{
    @synchronized (self) {
        NSString *next = [NSString stringWithFormat:@"next-%lu+/=", (unsigned long)(self.issuedTokens.count + 2)];
        [self.issuedTokens addObject:next];
        self.currentWebToken = next;
        return next;
    }
}

- (RevenantLoopbackResponse *)answer:(RevenantLoopbackRequest *)request
{
    NSRange mark = [request.path rangeOfString:@"?"];
    NSString *route = mark.location == NSNotFound ? request.path : [request.path substringToIndex:mark.location];
    NSString *query = mark.location == NSNotFound ? @"" : [request.path substringFromIndex:mark.location + 1];
    @synchronized (self) {
        self.lastPath = route;
        self.lastQuery = query;
        if (request.headers[@"authorization"]) {
            self.authorizationSeen = YES;
        }
    }
    if ([route hasPrefix:@"/upload/"]) {
        NSString *md5 = OperationsMD5Hex(request.body);
        @synchronized (self) {
            [self.uploads addObject:@{@"path": route, @"size": @(request.body.length), @"md5": md5}];
        }
        [self arrive:@"upload"];
        return OperationsJSON(200, @{@"singleFile": @{
            @"wrappingKey": @"wrap", @"fileChecksum": md5, @"receipt": @"receipt",
            @"referenceChecksum": @"reference", @"size": @(request.body.length)}});
    }
    NSArray *parts = [route componentsSeparatedByString:@"/"];
    if (parts.count < 7 || ![parts[1] isEqualToString:@"database"]) {
        return nil;
    }
    NSString *scope = parts[5];
    NSString *operation = [[parts subarrayWithRange:NSMakeRange(6, parts.count - 6)] componentsJoinedByString:@"/"];
    NSString *apiPart = [NSString stringWithFormat:@"ckAPIToken=%@", OperationsAPIToken];
    BOOL apiOK = [query isEqualToString:apiPart] || [query hasPrefix:[apiPart stringByAppendingString:@"&"]];
    if (!apiOK) {
        return OperationsJSON(401, @{@"serverErrorCode": @"AUTHENTICATION_FAILED", @"reason": @"Authentication was rejected."});
    }
    BOOL isPrivate = [scope isEqualToString:@"private"];
    if (isPrivate) {
        @synchronized (self) {
            if (!self.firstPrivateQuery) {
                self.firstPrivateQuery = query;
            }
        }
        NSString *current;
        @synchronized (self) {
            current = self.currentWebToken;
        }
        NSString *expected = current ? [apiPart stringByAppendingFormat:@"&ckWebAuthToken=%@", OperationsEscapeToken(current)] : nil;
        if (!expected || ![query isEqualToString:expected]) {
            @synchronized (self) {
                self.refusals++;
            }
            [self arrive:[NSString stringWithFormat:@"refused %@", operation]];
            return OperationsJSON(421, @{@"uuid": @"4f02f7aa-fbb5-4cf8ae8e-4dd463793841",
                                         @"serverErrorCode": @"AUTHENTICATION_REQUIRED",
                                         @"reason": @"request needs authorization",
                                         @"redirectURL": OperationsSignInURL});
        }
    }
    NSDictionary *body = [NSJSONSerialization JSONObjectWithData:request.body options:0 error:NULL];
    NSDictionary *zone = [body[@"zoneID"] isKindOfClass:[NSDictionary class]] ? body[@"zoneID"] : nil;
    NSString *zoneName = zone[@"zoneName"];
    NSInteger status = 200;
    NSMutableDictionary *answer = [NSMutableDictionary dictionary];
    if ([operation isEqualToString:@"assets/upload"]) {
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
        answer[@"tokens"] = tokens;
    } else if ([operation isEqualToString:@"records/lookup"]) {
        NSString *name = [body[@"records"] firstObject][@"recordName"];
        [self arrive:[NSString stringWithFormat:@"records/lookup name=%@ scope=%@", name, scope]];
        if ([name isEqualToString:@"slow"]) {
            [NSThread sleepForTimeInterval:1.5];
        }
        NSDictionary *fields = @{@"title": @{@"type": @"STRING", @"value": @"Milk"}};
        answer[@"records"] = @[OperationsRecordDocument(name, zone, fields)];
        if ([name isEqualToString:@"bad-request"]) {
            status = 400;
            answer = [@{@"serverErrorCode": @"BAD_REQUEST", @"reason": @"the request was refused"} mutableCopy];
        }
    } else if ([operation isEqualToString:@"records/query"]) {
        NSString *marker = body[@"continuationMarker"];
        @synchronized (self) {
            [self.queryMarkers addObject:marker ?: @""];
        }
        [self arrive:@"records/query"];
        NSDictionary *fields = @{@"title": @{@"type": @"STRING", @"value": @"Milk"}};
        if (marker) {
            answer[@"records"] = @[OperationsRecordDocument(@"second", zone, fields)];
        } else {
            answer[@"records"] = @[OperationsRecordDocument(@"first", zone, fields)];
            answer[@"continuationMarker"] = @"page-2";
        }
    } else if ([operation isEqualToString:@"records/modify"]) {
        [self arrive:@"records/modify"];
        @synchronized (self) {
            [self.modifies addObject:body];
        }
        NSMutableArray *records = [NSMutableArray array];
        for (NSDictionary *operationBody in body[@"operations"]) {
            NSDictionary *record = operationBody[@"record"];
            [records addObject:OperationsRecordDocument(record[@"recordName"], zone, record[@"fields"] ?: @{})];
        }
        answer[@"records"] = records;
    } else {
        return nil;
    }
    if (isPrivate) {
        NSString *next = [self rotateToken];
        answer[@"ckWebAuthToken"] = next;
    }
    return OperationsJSON(status, answer);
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

static id OperationsCredentials(void)
{
    return [NSClassFromString(@"RevenantCKCredentials") performSelector:@selector(shared)];
}

static NSString *OperationsStoredToken(void)
{
    return [OperationsCredentials() performSelector:@selector(webAuthTokenForContainer:environment:)
                                         withObject:OperationsContainer withObject:@"development"];
}

static int32_t OperationsSeedToken(NSString *token)
{
    typedef int32_t (*SetToken)(id, SEL, NSString *, NSString *, NSString *);
    return ((SetToken)objc_msgSend)(OperationsCredentials(), @selector(setWebAuthToken:forContainer:environment:),
                                    token, OperationsContainer, @"development");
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
    OperationsExpect(@"a private request names the API token and the web auth token, as the reference writes them",
                     [fixture.firstPrivateQuery isEqualToString:@"ckAPIToken=test-api-token&ckWebAuthToken=seed%2B%2F%3D1"],
                     fixture.firstPrivateQuery, negative);
    OperationsExpect(@"a request names its container and database in its path",
                     [fixture.lastPath hasPrefix:@"/database/1/iCloud.org.revenant.operations/development/"],
                     fixture.lastPath, negative);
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
    BOOL arrived = OperationsWait(^BOOL {
        return [[fixture arrivalsSince:0] containsObject:@"records/lookup name=slow scope=private"];
    }, 10);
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
    BOOL arrived = OperationsWait(^BOOL {
        return [[fixture arrivalsSince:mark] containsObject:@"assets/upload zone=slow"];
    }, 10);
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

static void OperationsAuthentication(NSOperationQueue *queue, OperationsFixture *fixture, int negative)
{
    CKContainer *container = [CKContainer containerWithIdentifier:OperationsContainer];
    CKDatabase *privateDatabase = [container privateCloudDatabase];

    NSString *beforeError = [fixture latestIssuedToken];
    __block NSError *badError = nil;
    __block BOOL badDone = NO;
    CKFetchRecordsOperation *bad = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"bad-request"]]];
    bad.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        badError = error;
        badDone = YES;
    };
    OperationsSetContainer(bad);
    [queue addOperation:bad];
    OperationsWait(^{ return badDone; }, 10);
    NSString *afterError = [fixture latestIssuedToken];
    OperationsExpect(@"an error response also replaces the web auth token with the one it carries",
                     ![afterError isEqualToString:beforeError] && [OperationsStoredToken() isEqualToString:afterError],
                     [NSString stringWithFormat:@"%@ -> %@, kept %@", beforeError, afterError, OperationsStoredToken()], negative);
    OperationsExpect(@"the refused request answers its error", badError != nil && badError.code == CKErrorInvalidArguments,
                     [badError description], negative);

    OperationsSeedToken([fixture issuedTokenAt:0]);
    __block NSError *staleError = nil;
    __block BOOL staleDone = NO;
    CKFetchRecordsOperation *stale = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"milk"]]];
    stale.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        staleError = error;
        staleDone = YES;
    };
    OperationsSetContainer(stale);
    [queue addOperation:stale];
    OperationsWait(^{ return staleDone; }, 10);
    OperationsExpect(@"a web auth token the server replaced is refused with CKErrorNotAuthenticated",
                     staleError != nil && staleError.code == CKErrorNotAuthenticated, [staleError description], negative);
    OperationsExpect(@"the refusal names the sign-in URL of the answer",
                     [staleError.userInfo[@"redirectURL"] isEqualToString:OperationsSignInURL], [staleError.userInfo description], negative);
    OperationsExpect(@"a refused web auth token is discarded, as the reference says it is no longer valid",
                     OperationsStoredToken() == nil, OperationsStoredToken(), negative);

    OperationsSeedToken([fixture latestIssuedToken]);
    NSUInteger issuedBefore = [fixture countOfIssuedTokens];
    __block NSError *firstError = nil;
    __block NSError *secondError = nil;
    __block NSInteger finished = 0;
    CKFetchRecordsOperation *one = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"one"]]];
    CKFetchRecordsOperation *two = [[CKFetchRecordsOperation alloc] initWithRecordIDs:@[[[CKRecordID alloc] initWithRecordName:@"two"]]];
    one.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        firstError = error;
        @synchronized (queue) {
            finished++;
        }
    };
    two.fetchRecordsCompletionBlock = ^(NSDictionary *records, NSError *error) {
        secondError = error;
        @synchronized (queue) {
            finished++;
        }
    };
    OperationsSetContainer(one);
    OperationsSetContainer(two);
    [queue addOperation:one];
    [queue addOperation:two];
    OperationsWait(^BOOL {
        @synchronized (queue) {
            return finished == 2;
        }
    }, 20);
    OperationsExpect(@"two concurrent operations with a web auth token both succeed, the second with the token the first returned",
                     finished == 2 && firstError == nil && secondError == nil && [fixture countOfIssuedTokens] == issuedBefore + 2,
                     [NSString stringWithFormat:@"%@ %@ issued %lu", firstError, secondError, (unsigned long)([fixture countOfIssuedTokens] - issuedBefore)], negative);

    __block CKAccountStatus withToken = -1;
    __block BOOL statusDone = NO;
    [container accountStatusWithCompletionHandler:^(CKAccountStatus accountStatus, NSError *error) {
        withToken = accountStatus;
        statusDone = YES;
    }];
    OperationsWait(^{ return statusDone; }, 10);
    OperationsExpect(@"an account with a web auth token is available", withToken == CKAccountStatusAvailable,
                     [NSString stringWithFormat:@"%ld", (long)withToken], negative);

    OperationsSeedToken(nil);
    __block CKAccountStatus withoutToken = -1;
    statusDone = NO;
    [container accountStatusWithCompletionHandler:^(CKAccountStatus accountStatus, NSError *error) {
        withoutToken = accountStatus;
        statusDone = YES;
    }];
    OperationsWait(^{ return statusDone; }, 10);
    OperationsExpect(@"a device without a web auth token has no account, as without an iCloud account",
                     withoutToken == CKAccountStatusNoAccount, [NSString stringWithFormat:@"%ld", (long)withoutToken], negative);

    __block CKRecord *publicRecord = nil;
    __block NSError *publicError = nil;
    __block BOOL publicDone = NO;
    [[container publicCloudDatabase] fetchRecordWithID:[[CKRecordID alloc] initWithRecordName:@"public-milk"]
                                     completionHandler:^(CKRecord *record, NSError *error) {
        publicRecord = record;
        publicError = error;
        publicDone = YES;
    }];
    OperationsWait(^{ return publicDone; }, 10);
    OperationsExpect(@"a public record is read without a user, with the API token alone",
                     publicRecord != nil && publicError == nil && [fixture.lastQuery isEqualToString:@"ckAPIToken=test-api-token"],
                     [NSString stringWithFormat:@"%@ query %@", publicError, fixture.lastQuery], negative);

    __block NSError *privateError = nil;
    __block BOOL privateDone = NO;
    [privateDatabase fetchRecordWithID:[[CKRecordID alloc] initWithRecordName:@"milk"] completionHandler:^(CKRecord *record, NSError *error) {
        privateError = error;
        privateDone = YES;
    }];
    OperationsWait(^{ return privateDone; }, 10);
    OperationsExpect(@"a private read without a user answers CKErrorNotAuthenticated",
                     privateError != nil && privateError.code == CKErrorNotAuthenticated, [privateError description], negative);

    OperationsSeedToken([fixture latestIssuedToken]);
    OperationsExpect(@"no request sent carries an Authorization header", !fixture.authorizationSeen,
                     @"an Authorization header was sent", negative);
}

REVENANT_CASE(cloudkit_operations)
{
    OperationsFixture *fixture = [[OperationsFixture alloc] init];
    fixture.currentWebToken = OperationsInitialToken;
    RevenantLoopbackServer *server = [[RevenantLoopbackServer alloc] initWithHandler:^RevenantLoopbackResponse *(RevenantLoopbackRequest *request) {
        return [fixture answer:request];
    }];
    OperationsExpect(@"the loopback server starts", [server start], @"no socket", negative);
    [RevenantLoopbackProtocol routeAppleCloudKitToPort:server.port];
    int32_t seeded = OperationsSeedToken(OperationsInitialToken);
    OperationsExpect(@"the web auth token is stored in the keychain", seeded == 0 && [OperationsStoredToken() isEqualToString:OperationsInitialToken],
                     [NSString stringWithFormat:@"OSStatus %d, read back %@", (int)seeded, OperationsStoredToken()], negative);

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
    OperationsAuthentication(queue, fixture, negative);

    [RevenantLoopbackProtocol unroute];
    [server stop];
}
