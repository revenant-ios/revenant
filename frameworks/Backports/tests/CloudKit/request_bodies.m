#import "RevenantCloudKit.h"
#import "RevenantCKRecordPrivate.h"
#import <CloudKit/CloudKit.h>
#import <CoreLocation/CoreLocation.h>
#import <CommonCrypto/CommonDigest.h>
#import <arpa/inet.h>
#import <netinet/in.h>
#import <pthread.h>
#import <sys/resource.h>
#import <sys/socket.h>
#import <unistd.h>
#import <string.h>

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

static CKRecordZoneID *zoneNamed(NSString *name)
{
    return [[CKRecordZoneID alloc] initWithZoneName:name ownerName:CKOwnerDefaultName];
}

static CKRecord *recordNamed(NSString *name, NSString *zone)
{
    CKRecordID *identifier = [[CKRecordID alloc] initWithRecordName:name zoneID:zoneNamed(zone)];
    return [[CKRecord alloc] initWithRecordType:@"Note" recordID:identifier];
}

static NSDictionary *operationOf(NSDictionary *body, NSUInteger index)
{
    return body[@"operations"][index];
}

static void checkShape(NSDictionary *body)
{
    expect(body != nil, "the body is built");
    expect(body[@"records"] == nil, "the body has no records key, which Web Services does not document");
    expect([body[@"operations"] isKindOfClass:[NSArray class]] && [body[@"operations"] count] == 3,
           "the body carries one operation per record or deletion");
    expect([body[@"zoneID"][@"zoneName"] isEqualToString:@"Notes"], "the zone is one top-level zoneID");
    expect([body[@"atomic"] boolValue], "atomic is sent at the top level");
    expect(body[@"zoneID"] != nil && operationOf(body, 0)[@"record"][@"zoneID"] == nil,
           "a record does not carry its own zoneID");
}

static CKRecordZone *zoneObject(NSString *name)
{
    return [[CKRecordZone alloc] initWithZoneID:zoneNamed(name)];
}

static void checkZoneModify(void)
{
    NSError *error = nil;
    NSDictionary *body = RevenantCKModifyZonesDocument(@[zoneObject(@"Notes")], @[zoneNamed(@"Old")], &error);
    expect(body != nil && error == nil, "a zone save and a zone deletion make one zones/modify body");
    expect(body[@"zones"] == nil && body[@"zoneIDs"] == nil && body[@"atomic"] == nil,
           "zones/modify has no zones, zoneIDs or atomic key, which the reference does not document");
    NSDictionary *create = body[@"operations"][0];
    expect([create[@"operationType"] isEqualToString:@"create"] && [create[@"zone"][@"zoneID"][@"zoneName"] isEqualToString:@"Notes"],
           "a zone save is a create operation naming the zone in zone.zoneID");
    expect([create[@"zone"][@"zoneID"][@"ownerRecordName"] isEqualToString:CKOwnerDefaultName],
           "a zone ID names its owner with ownerRecordName, as the Zone ID Dictionary does");
    NSDictionary *remove = body[@"operations"][1];
    expect([remove[@"operationType"] isEqualToString:@"delete"] && [remove[@"zone"][@"zoneID"][@"zoneName"] isEqualToString:@"Old"],
           "a zone deletion is a delete operation");
    NSError *twice = nil;
    expect(RevenantCKModifyZonesDocument(@[zoneObject(@"Notes")], @[zoneNamed(@"Notes")], &twice) == nil
           && twice.code == CKErrorInvalidArguments, "one zone takes one operation per request");
}

static void checkSubscriptionModify(void)
{
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"title == %@", @"Milk"];
    CKQuerySubscription *query = [[CKQuerySubscription alloc] initWithRecordType:@"Note" predicate:predicate
                                                                   subscriptionID:@"watch"
                                                                          options:CKQuerySubscriptionOptionsFiresOnRecordCreation
                                                                                  | CKQuerySubscriptionOptionsFiresOnRecordUpdate];
    CKNotificationInfo *info = [[CKNotificationInfo alloc] init];
    info.alertBody = @"Changed";
    info.shouldSendContentAvailable = YES;
    info.soundName = @"ping.caf";
    query.notificationInfo = info;
    NSError *error = nil;
    NSDictionary *body = RevenantCKModifySubscriptionsDocument(@[query], @[@"old"], &error);
    expect(body != nil && error == nil, "a query subscription and a deletion make one subscriptions/modify body");
    expect(body[@"subscriptions"] == nil && body[@"subscriptionIDs"] == nil, "subscriptions/modify has no subscriptions or subscriptionIDs key");
    NSDictionary *create = body[@"operations"][0];
    NSDictionary *sent = create[@"subscription"];
    expect([create[@"operationType"] isEqualToString:@"create"], "a subscription save is a create operation");
    expect([sent[@"subscriptionType"] isEqualToString:@"query"] && [sent[@"subscriptionID"] isEqualToString:@"watch"],
           "a query subscription names its type and ID");
    expect([sent[@"query"][@"recordType"] isEqualToString:@"Note"] && sent[@"recordType"] == nil && sent[@"predicate"] == nil,
           "the record type and the filter sit inside query");
    expect([sent[@"query"][@"filterBy"][0][@"comparator"] isEqualToString:@"EQUALS"]
           && [sent[@"query"][@"filterBy"][0][@"fieldName"] isEqualToString:@"title"]
           && [sent[@"query"][@"filterBy"][0][@"fieldValue"][@"value"] isEqualToString:@"Milk"],
           "the predicate becomes a filterBy entry with a comparator, fieldName and fieldValue");
    expect([sent[@"firesOn"] isEqualToArray:@[@"create", @"update"]], "the options become firesOn");
    expect([sent[@"zoneID"][@"zoneName"] isEqualToString:CKRecordZoneDefaultName] && sent[@"zoneWide"] == nil,
           "a query subscription names the zone it watches, and zoneWide is left out as the reference says");
    expect([sent[@"notificationInfo"][@"shouldSendContentAvailable"] boolValue] && [sent[@"notificationInfo"][@"soundName"] isEqualToString:@"ping.caf"],
           "the notification keys are the ones the reference documents, soundName included");
    expect(sent[@"content-available"] == nil && sent[@"notificationInfo"][@"sound"] == nil,
           "no key outside the reference is sent");
    NSDictionary *removal = body[@"operations"][1];
    expect([removal[@"operationType"] isEqualToString:@"delete"] && [removal[@"subscription"][@"subscriptionID"] isEqualToString:@"old"],
           "a deletion names the subscription in subscription.subscriptionID");
    CKRecordZoneSubscription *zoneSubscription = [[CKRecordZoneSubscription alloc] initWithZoneID:zoneNamed(@"Notes") subscriptionID:@"zone"];
    NSDictionary *zoneBody = RevenantCKModifySubscriptionsDocument(@[zoneSubscription], @[], NULL);
    NSDictionary *zoneSent = zoneBody[@"operations"][0][@"subscription"];
    expect([zoneSent[@"subscriptionType"] isEqualToString:@"zone"] && zoneSent[@"query"] == nil && zoneSent[@"zoneID"] == nil
           && zoneSent[@"firesOn"] == nil, "a zone subscription omits query, zoneID and firesOn, as the reference says");
    NSError *database = nil;
    expect(RevenantCKModifySubscriptionsDocument(@[[[CKDatabaseSubscription alloc] initWithSubscriptionID:@"db"]], @[], &database) == nil
           && database.code == CKErrorInvalidArguments, "a database subscription has no form in the reference and is refused");
    CKNotificationInfo *titled = [[CKNotificationInfo alloc] init];
    titled.title = @"Title";
    query.notificationInfo = titled;
    NSError *titleError = nil;
    expect(RevenantCKModifySubscriptionsDocument(@[query], @[], &titleError) == nil && titleError.code == CKErrorInvalidArguments,
           "a notification title, which the reference does not document, is refused rather than sent");
}

static void checkLookupAndChanges(void)
{
    NSError *error = nil;
    NSDictionary *lookup = RevenantCKLookupRecordsDocument(@[[[CKRecordID alloc] initWithRecordName:@"a" zoneID:zoneNamed(@"Notes")],
                                                           [[CKRecordID alloc] initWithRecordName:@"b" zoneID:zoneNamed(@"Notes")]],
                                                           @[@"title"], &error);
    expect(lookup != nil && lookup[@"recordIDs"] == nil, "records/lookup has no recordIDs key");
    expect([lookup[@"records"][1][@"recordName"] isEqualToString:@"b"] && [lookup[@"zoneID"][@"zoneName"] isEqualToString:@"Notes"],
           "records/lookup names each record and its one zone at the top level");
    expect([lookup[@"desiredKeys"] isEqualToArray:@[@"title"]], "records/lookup takes desiredKeys");
    NSError *mixed = nil;
    expect(RevenantCKLookupRecordsDocument(@[[[CKRecordID alloc] initWithRecordName:@"a" zoneID:zoneNamed(@"Notes")],
                                             [[CKRecordID alloc] initWithRecordName:@"b" zoneID:zoneNamed(@"Other")]], nil, &mixed) == nil
           && mixed.code == CKErrorInvalidArguments, "records of two zones are not one lookup");

    NSDictionary *changes = RevenantCKFetchChangesDocument(zoneNamed(@"Notes"), @"t9", 50, @[@"title"]);
    NSDictionary *zone = changes[@"zones"][0];
    expect(changes[@"continuationMarker"] == nil && changes[@"syncToken"] == nil, "changes/zone has its keys inside zones, not at the top");
    expect([zone[@"zoneID"][@"zoneName"] isEqualToString:@"Notes"] && [zone[@"syncToken"] isEqualToString:@"t9"]
           && [zone[@"resultsLimit"] unsignedIntegerValue] == 50 && [zone[@"desiredKeys"] count] == 1,
           "changes/zone names the zone, its syncToken, resultsLimit and desiredKeys");
}

static void checkQueryDocument(void)
{
    NSPredicate *predicate = [NSPredicate predicateWithFormat:@"title == %@ AND when > %@", @"Milk",
                              [NSDate dateWithTimeIntervalSince1970:5]];
    CKQuery *query = [[CKQuery alloc] initWithRecordType:@"Note" predicate:predicate];
    query.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"title" ascending:NO]];
    NSError *error = nil;
    NSDictionary *body = RevenantCKQueryDocument(query, @"Notes", @[@"title"], 20, &error);
    expect(body != nil && error == nil, "a query with an AND predicate has a form");
    expect(body[@"recordType"] == nil && body[@"filter"] == nil && body[@"sort"] == nil, "records/query has no top-level recordType, filter or sort");
    expect([body[@"query"][@"recordType"] isEqualToString:@"Note"], "records/query names the record type inside query");
    expect([body[@"query"][@"filterBy"] count] == 2, "each AND term is one filterBy entry");
    expect([body[@"query"][@"filterBy"][1][@"comparator"] isEqualToString:@"GREATER_THAN"]
           && [body[@"query"][@"filterBy"][1][@"fieldName"] isEqualToString:@"when"]
           && [body[@"query"][@"filterBy"][1][@"fieldValue"][@"value"] doubleValue] == 5000.0,
           "a date is sent in milliseconds since 1970, as the reference's Date/Time type says");
    expect([body[@"query"][@"sortBy"][0][@"fieldName"] isEqualToString:@"title"] && [body[@"query"][@"sortBy"][0][@"ascending"] boolValue] == NO,
           "a sort descriptor is a sortBy entry with fieldName and ascending");
    expect([body[@"zoneID"][@"zoneName"] isEqualToString:@"Notes"] && [body[@"desiredKeys"] count] == 1 && [body[@"resultsLimit"] unsignedIntegerValue] == 20,
           "zoneID, desiredKeys and resultsLimit are top-level keys");
    NSPredicate *either = [NSPredicate predicateWithFormat:@"title == %@ OR title == %@", @"a", @"b"];
    NSError *orError = nil;
    expect(RevenantCKQueryDocument([[CKQuery alloc] initWithRecordType:@"Note" predicate:either], nil, nil, 0, &orError) == nil
           && orError.code == CKErrorInvalidArguments, "an OR predicate has no form in the reference and is refused");
    NSPredicate *recordPredicate = [NSPredicate predicateWithFormat:@"recordID == %@", [[CKRecordID alloc] initWithRecordName:@"r1"]];
    NSDictionary *byName = RevenantCKQueryDocument([[CKQuery alloc] initWithRecordType:@"Note" predicate:recordPredicate], nil, nil, 0, NULL);
    expect([byName[@"query"][@"filterBy"][0][@"systemFieldName"] isEqualToString:@"recordName"]
           && [byName[@"query"][@"filterBy"][0][@"fieldValue"][@"value"] isEqualToString:@"r1"],
           "a record name is the system field recordName, with the name as its value");
    expect(byName[@"zoneID"] == nil, "a query without a zone sends no zoneID");
}

static void checkAnswers(void)
{
    NSDictionary *dated = @{@"recordName": @"dated", @"recordType": @"Note",
                            @"fields": @{@"when": @{@"value": @5000}},
                            @"created": @{@"timestamp": @1000, @"userRecordName": @"_user"},
                            @"modified": @{@"timestamp": @2500, @"userRecordName": @"_editor"},
                            @"recordChangeTag": @"t2"};
    CKRecord *record = RevenantCKRecordFromResult(dated, nil);
    expect(record.creationDate.timeIntervalSince1970 == 1.0 && record.modificationDate.timeIntervalSince1970 == 2.5,
           "the creation and modification dates come from created.timestamp and modified.timestamp in milliseconds");
    expect([record.creatorUserRecordID.recordName isEqualToString:@"_user"]
           && [record.lastModifiedUserRecordID.recordName isEqualToString:@"_editor"],
           "the creator and the last editor come from created.userRecordName and modified.userRecordName");
    expect([record[@"when"] isKindOfClass:[NSNumber class]] && [record[@"when"] doubleValue] == 5000.0,
           "a number field is read as a number: the answer gives no type that would mark a date");
    NSDictionary *textual = @{@"recordName": @"textual", @"recordType": @"Note",
                              @"created": @{@"timestamp": @"2020-01-01T00:00:00.000Z"},
                              @"modified": @{@"timestamp": @"2020-01-01T00:00:00.000Z"}};
    CKRecord *textualRecord = RevenantCKRecordFromResult(textual, nil);
    expect(textualRecord.creationDate == nil && textualRecord.modificationDate == nil,
           "a timestamp that is text is not read as a date: the reference gives timestamps as numbers only");
    NSError *itemError = RevenantCKItemError(@{@"recordName": @"gone", @"serverErrorCode": @"NOT_FOUND", @"reason": @"missing"});
    expect(itemError != nil && itemError.code == CKErrorUnknownItem, "an answer entry with serverErrorCode is an error");
    expect(RevenantCKItemError(dated) == nil, "an answer entry without serverErrorCode is not an error");
    CKSubscription *answered = RevenantCKSubscriptionWithDocument(@{@"subscriptionID": @"watch", @"subscriptionType": @"query",
                                                                    @"query": @{@"recordType": @"Note"},
                                                                    @"firesOn": @[@"update"], @"zoneWide": @YES,
                                                                    @"notificationInfo": @{@"alertBody": @"Hi", @"soundName": @"ping.caf"}});
    CKQuerySubscription *answeredQuery = (CKQuerySubscription *)answered;
    expect([answered isKindOfClass:[CKQuerySubscription class]] && [answeredQuery.recordType isEqualToString:@"Note"]
           && (answeredQuery.querySubscriptionOptions & CKQuerySubscriptionOptionsFiresOnRecordUpdate)
           && answered.notificationInfo.soundName && [answered.notificationInfo.soundName isEqualToString:@"ping.caf"],
           "a query subscription answer names its record type, firesOn and notification sound");
    expect([RevenantCKRequestPath(@"iCloud.example", @"development", @"private", @"records/modify")
           isEqualToString:@"database/1/iCloud.example/development/private/records/modify"],
           "a request path names the database scope between environment and operation");
}

struct AssetServer {
    int listener;
    size_t received;
    size_t declared;
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    char method[16];
};

static void *assetServerRun(void *argument)
{
    struct AssetServer *server = argument;
    int client = accept(server->listener, NULL, NULL);
    if (client < 0) {
        return NULL;
    }
    char head[8192];
    size_t have = 0;
    char *end = NULL;
    while (!end && have < sizeof head - 1) {
        ssize_t count = recv(client, head + have, sizeof head - 1 - have, 0);
        if (count <= 0) {
            break;
        }
        have += (size_t)count;
        head[have] = 0;
        end = strstr(head, "\r\n\r\n");
    }
    if (end) {
        size_t headLength = (size_t)(end + 4 - head);
        sscanf(head, "%15s", server->method);
        char *length = strcasestr(head, "Content-Length:");
        server->declared = length ? strtoull(length + 15, NULL, 10) : 0;
        CC_MD5_CTX context;
        CC_MD5_Init(&context);
        if (have > headLength) {
            CC_MD5_Update(&context, head + headLength, (CC_LONG)(have - headLength));
            server->received += have - headLength;
        }
        unsigned char buffer[65536];
        while (server->received < server->declared) {
            size_t want = server->declared - server->received;
            if (want > sizeof buffer) {
                want = sizeof buffer;
            }
            ssize_t count = recv(client, buffer, want, 0);
            if (count <= 0) {
                break;
            }
            CC_MD5_Update(&context, buffer, (CC_LONG)count);
            server->received += (size_t)count;
        }
        CC_MD5_Final(server->digest, &context);
        char body[256];
        int bodyLength = snprintf(body, sizeof body,
            "{\"singleFile\":{\"wrappingKey\":\"key\",\"fileChecksum\":\"signature\",\"receipt\":\"receipt\","
            "\"referenceChecksum\":\"reference\",\"size\":%zu}}", server->received);
        char response[512];
        int responseLength = snprintf(response, sizeof response,
            "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s",
            bodyLength, body);
        send(client, response, (size_t)responseLength, 0);
    }
    close(client);
    return NULL;
}

static void checkAssetDocuments(void)
{
    CKRecord *photo = recordNamed(@"photo", @"Notes");
    photo[@"title"] = @"Sunrise";
    CKAsset *image = [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"asset.bin"]];
    photo[@"image"] = image;
    NSError *error = nil;
    NSArray *tokens = RevenantCKAssetTokens(@[photo], &error);
    expect(tokens.count == 1 && [tokens[0][@"fieldName"] isEqualToString:@"image"] && [tokens[0][@"recordName"] isEqualToString:@"photo"]
           && [tokens[0][@"recordType"] isEqualToString:@"Note"], "an asset field is one upload token, with its record name, type and field");
    expect([RevenantCKAssetUploadURL(@{@"tokens": @[@{@"recordName": @"photo", @"fieldName": @"image", @"url": @"https://upload.example/1"}]},
                                     @"photo", @"image") isEqualToString:@"https://upload.example/1"],
           "the upload URL of a token is found by its record name and field");
    NSDictionary *single = @{@"wrappingKey": @"wk", @"fileChecksum": @"sig", @"receipt": @"rc", @"referenceChecksum": @"rf", @"size": @42};
    NSDictionary *body = RevenantCKModifyRecordsDocumentWithAssets(@[photo], @[], CKRecordSaveAllKeys, YES, @{photo.recordID: @{@"image": single}}, NULL, &error);
    NSDictionary *fields = body[@"operations"][0][@"record"][@"fields"];
    expect([fields[@"image"][@"value"] isEqualToDictionary:single], "an uploaded asset is saved as its singleFile dictionary under value");
    expect(fields[@"image"][@"value"][@"singleFile"] == nil && [fields[@"title"][@"value"] isEqualToString:@"Sunrise"],
           "the asset keeps no singleFile wrapper, and the other fields are sent");
    NSError *notUploaded = nil;
    NSDictionary *unsent = RevenantCKModifyRecordsDocumentWithAssets(@[photo], @[], CKRecordSaveAllKeys, YES, @{}, NULL, &notUploaded);
    NSError *itemError = notUploaded.userInfo[CKPartialErrorsByItemIDKey][photo.recordID];
    expect(unsent == nil && notUploaded.code == CKErrorPartialFailure && itemError.code == CKErrorInvalidArguments,
           "an asset that is not uploaded is not sent, and its record fails with CKErrorInvalidArguments");
    CKRecord *album = recordNamed(@"album", @"Notes");
    album[@"photos"] = @[image];
    NSError *listError = nil;
    expect(RevenantCKAssetTokens(@[album], &listError) == nil && listError.code == CKErrorInvalidArguments,
           "a list of assets is refused, as the upload steps of the reference do not describe it");
}

static void checkAssetUpload(const char *directory)
{
    const size_t size = 64 * 1024 * 1024;
    const size_t chunkSize = 1024 * 1024;
    NSString *path = [[NSString stringWithUTF8String:directory] stringByAppendingPathComponent:@"asset-upload.bin"];
    unsigned char chunk[chunkSize];
    for (size_t index = 0; index < chunkSize; index++) {
        chunk[index] = (unsigned char)(index * 31 + 7);
    }
    CC_MD5_CTX expected;
    CC_MD5_Init(&expected);
    FILE *file = fopen(path.fileSystemRepresentation, "wb");
    for (size_t written = 0; file && written < size; written += chunkSize) {
        fwrite(chunk, 1, chunkSize, file);
        CC_MD5_Update(&expected, chunk, (CC_LONG)chunkSize);
    }
    if (file) {
        fclose(file);
    }
    unsigned char expectedDigest[CC_MD5_DIGEST_LENGTH];
    CC_MD5_Final(expectedDigest, &expected);

    struct AssetServer server;
    memset(&server, 0, sizeof server);
    server.listener = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in address;
    memset(&address, 0, sizeof address);
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = 0;
    socklen_t addressLength = sizeof address;
    bind(server.listener, (struct sockaddr *)&address, sizeof address);
    getsockname(server.listener, (struct sockaddr *)&address, &addressLength);
    listen(server.listener, 1);
    pthread_t thread;
    pthread_create(&thread, NULL, assetServerRun, &server);
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%u/upload/asset", ntohs(address.sin_port)]];

    struct rusage before, after;
    getrusage(RUSAGE_SELF, &before);
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSDictionary *answer = nil;
    __block NSError *answerError = nil;
    RevenantCKUploadAssetFile([NSURL fileURLWithPath:path], url, ^(NSDictionary *singleFile, NSError *error) {
        answer = singleFile;
        answerError = error;
        dispatch_semaphore_signal(done);
    });
    long waited = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC));
    getrusage(RUSAGE_SELF, &after);
    pthread_join(thread, NULL);
    close(server.listener);
    unlink(path.fileSystemRepresentation);

    long long growth = (long long)after.ru_maxrss - (long long)before.ru_maxrss;
    expect(waited == 0 && answerError == nil && answer != nil, "the upload answers a singleFile");
    expect([answer[@"receipt"] isEqualToString:@"receipt"] && [answer[@"size"] unsignedLongLongValue] == size,
           "the singleFile of the upload carries its receipt and the size of the file");
    expect(server.received == size && server.declared == size && strcmp(server.method, "POST") == 0,
           "the server receives the whole file, as a POST with its Content-Length");
    expect(memcmp(server.digest, expectedDigest, CC_MD5_DIGEST_LENGTH) == 0, "the server receives the bytes of the file");
    expect(growth < 32LL * 1024 * 1024, "the file is streamed: a 64 MB upload grows the peak memory by less than 32 MB");
}

static void checkSeveralZones(void)
{
    CKRecord *inNotes = recordNamed(@"same", @"Notes");
    inNotes[@"image"] = [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"a.bin"]];
    CKRecord *inOther = recordNamed(@"same", @"Other");
    inOther[@"image"] = [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"b.bin"]];
    NSDictionary *receiptNotes = @{@"receipt": @"notes", @"size": @1};
    NSDictionary *receiptOther = @{@"receipt": @"other", @"size": @2};
    NSArray *sameNamePlans = RevenantCKModifyRecordsPlans(@[inNotes, inOther], @[], CKRecordSaveAllKeys, YES,
                                                          @{inNotes.recordID: @{@"image": receiptNotes}, inOther.recordID: @{@"image": receiptOther}}, NULL);
    expect(sameNamePlans.count == 2 && [sameNamePlans[0][@"body"][@"operations"][0][@"record"][@"fields"][@"image"][@"value"][@"receipt"] isEqualToString:@"notes"]
           && [sameNamePlans[1][@"body"][@"operations"][0][@"record"][@"fields"][@"image"][@"value"][@"receipt"] isEqualToString:@"other"],
           "two records with one name in two zones keep the uploads of their own zones");
    CKRecord *first = recordNamed(@"first", @"Notes");
    first[@"title"] = @"One";
    CKRecord *second = recordNamed(@"second", @"Other");
    second[@"title"] = @"Two";
    CKRecord *third = recordNamed(@"third", @"Notes");
    CKRecordID *gone = [[CKRecordID alloc] initWithRecordName:@"gone" zoneID:zoneNamed(@"Notes")];
    NSDictionary *refused = nil;
    NSArray *plans = RevenantCKModifyRecordsPlans(@[first, second, third], @[gone], CKRecordSaveAllKeys, YES, @{}, &refused);
    expect(plans.count == 2, "records of two zones make two requests, one per zone");
    expect([plans[0][@"zoneID"] isEqual:zoneNamed(@"Notes")] && [plans[1][@"zoneID"] isEqual:zoneNamed(@"Other")],
           "the requests are in the order of the zones of the records");
    expect([plans[0][@"body"][@"zoneID"][@"zoneName"] isEqualToString:@"Notes"] && [plans[0][@"body"][@"operations"] count] == 3,
           "the Notes request holds its two saves and the deletion, and no other zone's record");
    expect([plans[1][@"body"][@"zoneID"][@"zoneName"] isEqualToString:@"Other"] && [plans[1][@"body"][@"operations"] count] == 1,
           "the Other request holds only its record");
    expect([plans[0][@"body"][@"atomic"] boolValue] && [plans[1][@"body"][@"atomic"] boolValue],
           "each request carries atomic: one zone is one request, so atomicity is per zone");
    expect(refused.count == 0, "no record is refused when every record can be sent");
    CKRecord *child = recordNamed(@"child", @"Notes");
    [child setParentReferenceFromRecordID:[[CKRecordID alloc] initWithRecordName:@"root" zoneID:zoneNamed(@"Notes")]];
    CKRecord *lonely = recordNamed(@"lonely", @"Other");
    lonely.encryptedValues[@"pin"] = @"1";
    NSDictionary *partlyRefused = nil;
    NSArray *partial = RevenantCKModifyRecordsPlans(@[first, child, lonely], @[], CKRecordSaveAllKeys, NO, @{}, &partlyRefused);
    expect(partial.count == 1 && [partial[0][@"body"][@"operations"] count] == 1 && ![partial[0][@"body"][@"atomic"] boolValue],
           "a record refused in one zone does not stop the other records of that zone, nor the other zones");
    expect(partlyRefused.count == 2 && [partlyRefused[child.recordID] code] == CKErrorInvalidArguments
           && [partlyRefused[lonely.recordID] code] == CKErrorInvalidArguments,
           "each refused record is reported with its own CKErrorInvalidArguments");
}

int main(int argc, const char *argv[])
{
    if (argc < 2) {
        printf("REQUEST-BODIES checks=0 failures=1\n");
        return 1;
    }
    CKRecord *created = recordNamed(@"created", @"Notes");
    created[@"title"] = @"Milk";
    created[@"count"] = @3;
    created[@"when"] = [NSDate dateWithTimeIntervalSince1970:1000];
    created[@"place"] = [[CLLocation alloc] initWithLatitude:1 longitude:2];
    created[@"tags"] = @[@"a", @"b"];
    CKRecord *changed = recordNamed(@"changed", @"Notes");
    changed[@"title"] = @"Eggs";
    [changed setValue:@"t0" forKey:@"recordChangeTag"];
    CKRecordID *deleted = [[CKRecordID alloc] initWithRecordName:@"gone" zoneID:zoneNamed(@"Notes")];

    NSError *error = nil;
    NSDictionary *body = RevenantCKModifyRecordsDocument(@[created, changed], @[deleted],
                                                         CKRecordSaveIfServerRecordUnchanged, YES, &error);
    checkShape(body);

    NSDictionary *create = operationOf(body, 0);
    expect([create[@"operationType"] isEqualToString:@"create"], "a record without a change tag is created");
    expect([create[@"record"][@"recordType"] isEqualToString:@"Note"], "a create names the record type");
    expect([create[@"record"][@"recordName"] isEqualToString:@"created"], "a create names the record");
    expect([create[@"record"][@"fields"][@"title"][@"value"] isEqualToString:@"Milk"],
           "a field is sent as {value: ...}");
    expect([create[@"record"][@"fields"][@"count"][@"value"] isEqualToNumber:@3], "a number field keeps its value");
    expect([create[@"record"][@"fields"][@"when"][@"value"] doubleValue] == 1000000.0,
           "a date is sent as milliseconds since 1970, as Types documents");
    expect([create[@"record"][@"fields"][@"place"][@"value"][@"latitude"] doubleValue] == 1.0,
           "a location is sent as a Location dictionary");
    expect([create[@"record"][@"fields"][@"tags"][@"value"] count] == 2, "a list is sent as an array value");

    NSDictionary *update = operationOf(body, 1);
    expect([update[@"operationType"] isEqualToString:@"update"] || [update[@"operationType"] isEqualToString:@"forceUpdate"],
           "a record with a change tag is updated");

    NSDictionary *removal = operationOf(body, 2);
    expect([removal[@"operationType"] isEqualToString:@"forceDelete"], "a deletion is forceDelete");
    expect([removal[@"record"][@"recordName"] isEqualToString:@"gone"], "a deletion names its record in record");
    expect(removal[@"recordID"] == nil, "a deletion has no recordID key");

    NSDictionary *server = @{@"recordName": @"edited", @"recordType": @"Note",
                             @"zoneID": @{@"zoneName": @"Notes", @"ownerRecordName": CKOwnerDefaultName},
                             @"fields": @{@"title": @{@"value": @"Milk"}, @"count": @{@"value": @4}, @"note": @{@"value": @"old"}},
                             @"recordChangeTag": @"t1"};
    CKRecord *edited = RevenantCKRecordFromResult(server, nil);
    edited[@"title"] = @"Bread";
    edited[@"note"] = nil;
    NSDictionary *partial = operationOf(RevenantCKModifyRecordsDocument(@[edited], @[], CKRecordSaveIfServerRecordUnchanged, YES, NULL), 0);
    NSDictionary *sent = partial[@"record"][@"fields"];
    expect([partial[@"operationType"] isEqualToString:@"update"] && [partial[@"record"][@"recordChangeTag"] isEqualToString:@"t1"],
           "an unchanged-server save is an update with the change tag");
    expect([sent[@"title"][@"value"] isEqualToString:@"Bread"], "an update sends the changed field");
    expect(sent[@"count"] == nil, "an update does not send a field that was not changed");
    expect(sent[@"note"][@"value"] == [NSNull null], "a removed field is sent as null");
    NSDictionary *keys = operationOf(RevenantCKModifyRecordsDocument(@[edited], @[], CKRecordSaveChangedKeys, YES, NULL), 0);
    expect([keys[@"operationType"] isEqualToString:@"forceUpdate"] && [keys[@"record"][@"fields"] count] == 2,
           "a changed-keys save is forced and sends the changed fields");
    NSDictionary *every = operationOf(RevenantCKModifyRecordsDocument(@[edited], @[], CKRecordSaveAllKeys, YES, NULL), 0);
    expect([every[@"operationType"] isEqualToString:@"forceUpdate"] && [every[@"record"][@"fields"] count] == 3,
           "an all-keys save is forced and sends every field and the removal");
    NSDictionary *forced = operationOf(RevenantCKModifyRecordsDocument(@[created], @[], CKRecordSaveAllKeys, YES, NULL), 0);
    expect([forced[@"operationType"] isEqualToString:@"forceUpdate"], "an all-keys save of a new record overwrites the server's record");

    CKRecord *encrypted = recordNamed(@"secret", @"Notes");
    encrypted.encryptedValues[@"pin"] = @"1234";
    NSError *encryptedError = nil;
    NSDictionary *refused = RevenantCKModifyRecordsDocument(@[encrypted], @[], CKRecordSaveAllKeys, YES, &encryptedError);
    expect(refused == nil, "a record with encrypted values is not sent");
    expect(encryptedError.code == CKErrorPartialFailure, "the encrypted record fails as a partial failure");
    NSDictionary *items = encryptedError.userInfo[CKPartialErrorsByItemIDKey];
    NSError *itemError = items[encrypted.recordID];
    expect(itemError.code == CKErrorInvalidArguments, "the encrypted record's error is CKErrorInvalidArguments");
    expect([[itemError localizedDescription] rangeOfString:@"encrypted"].location != NSNotFound,
           "the encrypted record's error names encrypted values");

    CKRecord *parented = recordNamed(@"child", @"Notes");
    [parented setParentReferenceFromRecordID:[[CKRecordID alloc] initWithRecordName:@"root" zoneID:zoneNamed(@"Notes")]];
    NSError *parentError = nil;
    NSDictionary *parentRefused = RevenantCKModifyRecordsDocument(@[parented], @[], CKRecordSaveAllKeys, YES, &parentError);
    expect(parentRefused == nil, "a record with a parent is not sent without its parent");
    NSError *parentItemError = parentError.userInfo[CKPartialErrorsByItemIDKey][parented.recordID];
    expect(parentItemError.code == CKErrorInvalidArguments,
           "the record with a parent fails with CKErrorInvalidArguments");

    NSError *zoneError = nil;
    NSDictionary *mixed = RevenantCKModifyRecordsDocument(@[created, recordNamed(@"other", @"Elsewhere")], @[], CKRecordSaveAllKeys, YES, &zoneError);
    expect(mixed == nil && zoneError.code == CKErrorInvalidArguments, "records in several zones are refused in one request");

    NSDictionary *answer = @{@"recordName": @"fetched", @"recordType": @"Note",
                             @"zoneID": @{@"zoneName": @"Notes", @"ownerRecordName": CKOwnerDefaultName},
                             @"fields": @{@"title": @{@"value": @"Milk"}, @"count": @{@"value": @4}},
                             @"recordChangeTag": @"t1"};
    CKRecord *fetched = RevenantCKRecordFromResult(answer, nil);
    expect([fetched[@"title"] isEqualToString:@"Milk"], "a fetched field is read from its value");
    expect([fetched[@"count"] isEqualToNumber:@4], "a fetched number is read from its value");
    expect(fetched.changedKeys.count == 0, "a fetched record has no changed keys, as on macOS");
    expect([fetched.recordChangeTag isEqualToString:@"t1"], "a fetched change tag is kept");

    CKRecordZone *zone = [[CKRecordZone alloc] initWithZoneName:@"Notes"];
    [zone setValue:@3 forKey:@"capabilities"];
    CKRecordZone *zoneBack = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:zone]];
    expect(zoneBack.capabilities == 3, "a zone keeps its capabilities through an archive");

    checkZoneModify();
    checkSubscriptionModify();
    checkLookupAndChanges();
    checkQueryDocument();
    checkAnswers();
    checkAssetDocuments();
    checkAssetUpload(argv[1]);
    checkSeveralZones();

    printf("REQUEST-BODIES checks=%d failures=%d\n", checks, failures);
    return 0;
}
