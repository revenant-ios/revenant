#import "RevenantCloudKit.h"
#import "RevenantCKRecordPrivate.h"
#import <CloudKit/CloudKit.h>
#import <CoreLocation/CoreLocation.h>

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

int main(void)
{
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
                             @"zoneID": @{@"zoneName": @"Notes", @"ownerName": CKOwnerDefaultName},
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
                             @"zoneID": @{@"zoneName": @"Notes", @"ownerName": CKOwnerDefaultName},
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

    printf("REQUEST-BODIES checks=%d failures=%d\n", checks, failures);
    return 0;
}
