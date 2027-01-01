#import "../app/revenant_check.h"
#import <CloudKit/CloudKit.h>
#import <CoreLocation/CoreLocation.h>

static NSString *scrubbed(NSString *text)
{
    NSRegularExpression *address = [NSRegularExpression regularExpressionWithPattern:@"0x[0-9a-fA-F]+" options:0 error:NULL];
    NSString *once = [address stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"ADDR"];
    NSRegularExpression *uuid = [NSRegularExpression regularExpressionWithPattern:
                                 @"[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}" options:0 error:NULL];
    return [uuid stringByReplacingMatchesInString:once options:0 range:NSMakeRange(0, once.length) withTemplate:@"UUID"];
}

static NSString *raised(void (^block)(void))
{
    @try {
        block();
        return @"ok";
    } @catch (NSException *exception) {
        return [NSString stringWithFormat:@"%@|%@", exception.name, exception.reason];
    }
}

static id initialised(Class cls)
{
    return [[cls alloc] performSelector:NSSelectorFromString(@"init")];
}

static void expect_text(NSString *check, NSString *value, NSString *expected, int negative)
{
    BOOL same = value == expected || [value isEqualToString:expected];
    revenant_expect_true(check, same != (BOOL)negative, [NSString stringWithFormat:@"%@ is not %@", value, expected]);
}

static void expect_flag(NSString *check, BOOL value, BOOL expected, int negative)
{
    revenant_expect_true(check, (value == expected) != (BOOL)negative, [NSString stringWithFormat:@"%d is not %d", value, expected]);
}

static void expect_prefix(NSString *check, NSString *value, NSString *prefix, int negative)
{
    revenant_expect_true(check, [value hasPrefix:prefix] != (BOOL)negative, [NSString stringWithFormat:@"%@ does not begin %@", value, prefix]);
}

static void expect_suffix(NSString *check, NSString *value, NSString *suffix, int negative)
{
    revenant_expect_true(check, [value hasSuffix:suffix] != (BOOL)negative, [NSString stringWithFormat:@"%@ does not end %@", value, suffix]);
}

static NSString *reason(NSString *raisedText)
{
    NSRange bar = [raisedText rangeOfString:@"|"];
    return bar.location == NSNotFound ? raisedText : [raisedText substringFromIndex:bar.location + 1];
}

static NSString *nameOf(NSString *raisedText)
{
    NSRange bar = [raisedText rangeOfString:@"|"];
    return bar.location == NSNotFound ? raisedText : [raisedText substringToIndex:bar.location];
}

REVENANT_CASE(cloudkit_record)
{
    CKRecordZoneID *zoneID = [[CKRecordZoneID alloc] initWithZoneName:@"Z" ownerName:@"O"];
    CKRecordID *plainID = [[CKRecordID alloc] initWithRecordName:@"R"];
    CKRecordID *zonedID = [[CKRecordID alloc] initWithRecordName:@"n2" zoneID:zoneID];

    expect_text(@"zone id description", scrubbed([zoneID description]),
                @"<CKRecordZoneID: ADDR; zoneName=Z, ownerName=O>", negative);
    expect_text(@"zone id nil owner", nameOf(raised(^{ [[CKRecordZoneID alloc] initWithZoneName:@"Z" ownerName:nil]; })), @"CKException", negative);
    expect_text(@"zone id nil owner reason", reason(raised(^{ [[CKRecordZoneID alloc] initWithZoneName:@"Z" ownerName:nil]; })),
                @"ownerName can not be nil", negative);
    expect_text(@"zone id nil zone reason", reason(raised(^{ [[CKRecordZoneID alloc] initWithZoneName:nil ownerName:@"O"]; })),
                @"zoneName can not be nil", negative);
    expect_text(@"zone id init", raised(^{ initialised([CKRecordZoneID class]); }),
                @"NSInvalidArgumentException|You must call -[CKRecordZoneID initWithZoneName:ownerName:]", negative);
    expect_flag(@"zone id equal by value", [zoneID isEqual:[[CKRecordZoneID alloc] initWithZoneName:@"Z" ownerName:@"O"]], YES, negative);
    expect_flag(@"zone id other owner", [zoneID isEqual:[[CKRecordZoneID alloc] initWithZoneName:@"Z" ownerName:@"P"]], NO, negative);
    expect_flag(@"zone id copy is the same object", [zoneID copy] == zoneID, YES, negative);

    expect_text(@"record id description", scrubbed([plainID description]),
                @"<CKRecordID: ADDR; recordName=R, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_text(@"record id empty name", raised(^{ [[CKRecordID alloc] initWithRecordName:@""]; }),
                @"CKException|recordName can not be empty", negative);
    expect_text(@"record id nil name", raised(^{ [[CKRecordID alloc] initWithRecordName:nil]; }),
                @"CKException|recordName can not be nil", negative);
    expect_text(@"record id nil zone", raised(^{ [[CKRecordID alloc] initWithRecordName:@"R" zoneID:nil]; }),
                @"CKException|zoneID can not be nil", negative);
    expect_text(@"record id init", raised(^{ initialised([CKRecordID class]); }),
                @"NSInvalidArgumentException|You must call -[CKRecordID initWithRecordName:] or -[CKRecordID initWithRecordName:zoneID:]", negative);
    expect_flag(@"record id equal by value", [plainID isEqual:[[CKRecordID alloc] initWithRecordName:@"R"]], YES, negative);
    expect_flag(@"record id other zone", [plainID isEqual:zonedID], NO, negative);
    expect_flag(@"record id copy is the same object", [plainID copy] == plainID, YES, negative);

    CKRecordZone *zone = [[CKRecordZone alloc] initWithZoneName:@"Z"];
    expect_text(@"zone description", scrubbed([zone description]),
                @"<CKRecordZone: ADDR; zoneID=Z:__defaultOwner__, capabilities=(none), encryptionScope=per-record, share=<null>>", negative);
    revenant_expect_integer(@"zone capabilities", zone.capabilities, 0);
    expect_flag(@"zone share is nil", zone.share == nil, YES, negative);
    expect_flag(@"zone equal is identity", [zone isEqual:[[CKRecordZone alloc] initWithZoneName:@"Z"]], NO, negative);
    expect_flag(@"zone copy is a new object", [zone copy] == zone, NO, negative);
    expect_flag(@"default zone is shared", [CKRecordZone defaultRecordZone] == [CKRecordZone defaultRecordZone], YES, negative);
    expect_text(@"default zone id", scrubbed([[CKRecordZone defaultRecordZone].zoneID description]),
                @"<CKRecordZoneID: ADDR; zoneName=_defaultZone, ownerName=__defaultOwner__>", negative);
    expect_text(@"zone nil zone id", raised(^{ [[CKRecordZone alloc] initWithZoneID:nil]; }),
                @"CKException|zoneID can not be nil", negative);
    expect_flag(@"zone init succeeds", initialised([CKRecordZone class]) != nil, YES, negative);
    zone.encryptionScope = CKRecordZoneEncryptionScopePerZone;
    revenant_expect_integer(@"zone encryption scope is settable", zone.encryptionScope, CKRecordZoneEncryptionScopePerZone);

    CKReference *reference = [[CKReference alloc] initWithRecordID:plainID action:CKReferenceActionDeleteSelf];
    CKReference *none = [[CKReference alloc] initWithRecordID:plainID action:CKReferenceActionNone];
    expect_text(@"reference description", scrubbed([reference description]),
                @"<CKReference: ADDR; recordID=<CKRecordID: ADDR; recordName=R, zoneID=_defaultZone:__defaultOwner__>>", negative);
    revenant_expect_integer(@"reference action", reference.referenceAction, CKReferenceActionDeleteSelf);
    expect_flag(@"reference equal by action", [reference isEqual:none], NO, negative);
    expect_flag(@"reference equal by value", [reference isEqual:[[CKReference alloc] initWithRecordID:plainID action:CKReferenceActionDeleteSelf]], YES, negative);
    expect_text(@"reference nil record id", raised(^{ [[CKReference alloc] initWithRecordID:nil action:CKReferenceActionNone]; }),
                @"CKException|recordID can not be nil", negative);
    expect_text(@"reference init", raised(^{ initialised([CKReference class]); }),
                @"NSInvalidArgumentException|You must call -[CKReference initWithRecordID:] or -[CKReference initWithRecord:] or -[CKReference initWithAsset:]", negative);
    expect_text(@"reference nil record", raised(^{ [[CKReference alloc] initWithRecord:nil action:CKReferenceActionNone]; }),
                @"CKException|record can not be nil", negative);
    expect_flag(@"reference copy is the same object", [reference copy] == reference, YES, negative);
    CKReference *restoredReference = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:reference]];
    expect_flag(@"reference archive equal", [restoredReference isEqual:reference], YES, negative);

    CKAsset *asset = [[CKAsset alloc] initWithFileURL:[NSURL fileURLWithPath:@"/etc/hosts"]];
    expect_text(@"asset description", scrubbed([asset description]), @"<CKAsset: ADDR; path=/etc/hosts, UUID=UUID>", negative);
    expect_text(@"asset file path", asset.fileURL.path, @"/etc/hosts", negative);
    expect_flag(@"asset equal is identity", [asset isEqual:[[CKAsset alloc] initWithFileURL:asset.fileURL]], NO, negative);
    expect_flag(@"asset has no copyWithZone", [asset respondsToSelector:@selector(copyWithZone:)], NO, negative);
    expect_prefix(@"asset copy is unrecognized", reason(raised(^{ [asset copy]; })),
                  @"-[CKAsset copyWithZone:]: unrecognized selector", negative);
    expect_text(@"asset nil url", raised(^{ [[CKAsset alloc] initWithFileURL:nil]; }),
                @"NSInvalidArgumentException|Null fileURL", negative);
    expect_text(@"asset init", raised(^{ initialised([CKAsset class]); }),
                @"NSInvalidArgumentException|You must call -[CKAsset initWithFileURL:] or -[CKAsset initWithData:]", negative);
    CKAsset *assetBack = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:asset]];
    expect_text(@"asset archive path", assetBack.fileURL.path, @"/etc/hosts", negative);

    CKRecord *record = [[CKRecord alloc] initWithRecordType:@"Note" recordID:plainID];
    expect_text(@"record type", record.recordType, @"Note", negative);
    expect_text(@"record description", scrubbed([record description]),
                @"<CKRecord: ADDR; recordType=Note, recordID=R:(_defaultZone:__defaultOwner__)>", negative);
    expect_text(@"record init", raised(^{ initialised([CKRecord class]); }),
                @"NSInvalidArgumentException|You must call -[CKRecord initWithRecordType:]", negative);
    expect_text(@"record nil type", raised(^{ [[CKRecord alloc] initWithRecordType:nil recordID:plainID]; }),
                @"CKException|recordType can not be nil", negative);
    expect_text(@"record nil id", raised(^{ [[CKRecord alloc] initWithRecordType:@"Note" recordID:nil]; }),
                @"CKException|recordID.recordName can not be nil", negative);
    expect_text(@"record nil zone", raised(^{ [[CKRecord alloc] initWithRecordType:@"Note" zoneID:nil]; }),
                @"CKException|zoneID can not be nil", negative);
    expect_flag(@"record has no change tag", record.recordChangeTag == nil, YES, negative);
    expect_flag(@"record has no creation date", record.creationDate == nil, YES, negative);
    expect_flag(@"record has no parent", record.parent == nil, YES, negative);
    expect_flag(@"record has no share", record.share == nil, YES, negative);
    expect_flag(@"record has no all tokens", record.allTokens == nil, YES, negative);
    expect_flag(@"record has no keys", record.allKeys.count == 0, YES, negative);
    expect_flag(@"record has no changed keys", record.changedKeys.count == 0, YES, negative);
    expect_flag(@"encrypted values is a separate object", (id)record.encryptedValues == (id)record, NO, negative);
    expect_flag(@"encrypted values is one object", record.encryptedValues == record.encryptedValues, YES, negative);
    expect_flag(@"record is equal to itself", [record isEqual:record], YES, negative);
    expect_flag(@"record is not equal to a record with the same id", [record isEqual:[[CKRecord alloc] initWithRecordType:@"Note" recordID:plainID]], NO, negative);
    expect_flag(@"record copy is a new object", [record copy] == record, NO, negative);

    record[@"title"] = @"Milk";
    record[@"count"] = @3;
    record[@"arr"] = @[@1, @2];
    expect_text(@"record title", record[@"title"], @"Milk", negative);
    expect_flag(@"record missing key is nil", record[@"missing"] == nil, YES, negative);
    expect_flag(@"record non-string key is nil", [record objectForKey:(NSString *)@1] == nil, YES, negative);
    expect_flag(@"record changed keys after set", [[NSSet setWithArray:record.changedKeys] isEqualToSet:[NSSet setWithObjects:@"title", @"count", @"arr", nil]], YES, negative);
    record[@"count"] = nil;
    expect_flag(@"record removes a nil key from all keys", [record.allKeys containsObject:@"count"], NO, negative);
    expect_flag(@"record keeps a nil key in changed keys", [record.changedKeys containsObject:@"count"], YES, negative);
    record[@"never"] = nil;
    expect_flag(@"record marks a nil key that was never set", [record.changedKeys containsObject:@"never"], YES, negative);

    expect_text(@"key empty", raised(^{ record[@""] = @1; }), @"NSInvalidArgumentException|recordKey can not be empty", negative);
    expect_text(@"key nil", raised(^{ [record setObject:@1 forKey:nil]; }), @"NSInvalidArgumentException|recordKey can not be nil", negative);
    expect_text(@"key digit first", raised(^{ record[@"1a"] = @1; }), @"NSInvalidArgumentException|recordKey (1a) contains invalid characters", negative);
    expect_text(@"key space", raised(^{ record[@"a b"] = @1; }), @"NSInvalidArgumentException|recordKey (a b) contains invalid characters", negative);
    expect_text(@"key dot", raised(^{ record[@"a.b"] = @1; }), @"NSInvalidArgumentException|recordKey (a.b) contains invalid characters", negative);
    expect_text(@"key non-ascii", raised(^{ record[@"caf\u00e9"] = @1; }), @"NSInvalidArgumentException|recordKey (caf\u00e9) contains invalid characters", negative);
    expect_text(@"key with dollar", raised(^{ record[@"a$1"] = @1; }), @"ok", negative);
    expect_text(@"key with underscore", raised(^{ record[@"_a"] = @1; }), @"ok", negative);

    expect_suffix(@"dictionary value refused", reason(raised(^{ record[@"d"] = @{@"a": @1}; })), @"cannot be set on CKRecordValueStore", negative);
    expect_text(@"dictionary value refused by name", nameOf(raised(^{ record[@"d"] = @{@"a": @1}; })), @"NSInvalidArgumentException", negative);
    expect_text(@"null value refused", raised(^{ record[@"n"] = [NSNull null]; }),
                @"NSInvalidArgumentException|Objects of class NSNull cannot be set on CKRecordValueStore", negative);
    expect_text(@"url value refused by name", nameOf(raised(^{ record[@"u"] = [NSURL URLWithString:@"http://x"]; })), @"NSInvalidArgumentException", negative);
    expect_text(@"uuid value refused by name", nameOf(raised(^{ record[@"i"] = [NSUUID UUID]; })), @"NSInvalidArgumentException", negative);
    expect_text(@"set value refused by name", nameOf(raised(^{ record[@"s"] = [NSSet setWithObject:@1]; })), @"NSInvalidArgumentException", negative);
    expect_flag(@"refused value does not mark its key", [record.changedKeys containsObject:@"d"], NO, negative);
    expect_flag(@"refused key does not mark its key", [record.changedKeys containsObject:@"1a"], NO, negative);

    expect_text(@"array mixing null and number", nameOf(raised(^{ record[@"mix"] = @[[NSNull null], @1]; })), @"CKException", negative);
    expect_prefix(@"array mixing null and number reason", reason(raised(^{ record[@"mix"] = @[[NSNull null], @1]; })),
                  @"Array members can't be mixed class: ", negative);
    expect_prefix(@"array of arrays reason", reason(raised(^{ record[@"aa"] = @[@[@"x"], @[@"y"]]; })),
                  @"Nested arrays are not allowed as CKRecord value: ", negative);
    expect_prefix(@"array of dictionaries reason", reason(raised(^{ record[@"ad"] = @[@{@"a": @1}]; })),
                  @"Array members must conform to CKRecordValue: ", negative);
    expect_text(@"array of nulls is accepted", raised(^{ record[@"nulls"] = @[[NSNull null], [NSNull null]]; }), @"ok", negative);
    expect_text(@"empty array is accepted", raised(^{ record[@"empty"] = @[]; }), @"ok", negative);
    expect_text(@"date is accepted", raised(^{ record[@"date"] = [NSDate dateWithTimeIntervalSince1970:100]; }), @"ok", negative);
    expect_text(@"data is accepted", raised(^{ record[@"data"] = [NSData dataWithBytes:"ab" length:2]; }), @"ok", negative);
    expect_text(@"location is accepted", raised(^{ record[@"loc"] = [[CLLocation alloc] initWithLatitude:1 longitude:2]; }), @"ok", negative);
    expect_text(@"asset is accepted", raised(^{ record[@"asset"] = asset; }), @"ok", negative);
    expect_text(@"reference is accepted", raised(^{ record[@"ref"] = reference; }), @"ok", negative);
    expect_text(@"mutable array is accepted", raised(^{ record[@"ma"] = [NSMutableArray arrayWithObject:@"x"]; }), @"ok", negative);

    record.encryptedValues[@"secret"] = @"s";
    expect_text(@"encrypted value reads back", record.encryptedValues[@"secret"], @"s", negative);
    expect_flag(@"encrypted value is not a plain field", record[@"secret"] == nil, YES, negative);
    expect_flag(@"encrypted key is in all keys", [record.allKeys containsObject:@"secret"], YES, negative);
    expect_flag(@"encrypted key is in changed keys", [record.changedKeys containsObject:@"secret"], YES, negative);
    expect_text(@"encrypted store keys", [record.encryptedValues.allKeys componentsJoinedByString:@","], @"secret", negative);
    expect_text(@"encrypted store changed keys", [record.encryptedValues.changedKeys componentsJoinedByString:@","], @"secret", negative);
    expect_suffix(@"encrypted dictionary refused", reason(raised(^{ record.encryptedValues[@"dict"] = @{@"a": @1}; })),
                  @"cannot be set on CKEncryptedRecordValueStore", negative);
    expect_text(@"encrypted key refused", raised(^{ record.encryptedValues[@"1bad"] = @1; }),
                @"NSInvalidArgumentException|recordKey (1bad) contains invalid characters", negative);
    record.encryptedValues[@"secret"] = nil;
    expect_flag(@"encrypted nil key leaves all keys", [record.allKeys containsObject:@"secret"], NO, negative);
    expect_flag(@"encrypted nil key stays changed", [record.encryptedValues.changedKeys containsObject:@"secret"], YES, negative);
    record.encryptedValues[@"secret"] = @"s";

    CKRecord *parent = [[CKRecord alloc] initWithRecordType:@"Folder" recordID:zonedID];
    expect_text(@"parent in another zone refused", raised(^{ [record setParentReferenceFromRecord:parent]; }),
                @"NSInternalInconsistencyException|Parent record must be in the same zone as the current record", negative);
    CKRecordID *sameZone = [[CKRecordID alloc] initWithRecordName:@"p" zoneID:record.recordID.zoneID];
    expect_text(@"parent set from record id", raised(^{ [record setParentReferenceFromRecordID:sameZone]; }), @"ok", negative);
    expect_text(@"parent record id", scrubbed([record.parent.recordID description]),
                @"<CKRecordID: ADDR; recordName=p, zoneID=_defaultZone:__defaultOwner__>", negative);
    revenant_expect_integer(@"parent action is none", record.parent.referenceAction, CKReferenceActionNone);
    expect_flag(@"parent is not a field", [record.allKeys containsObject:@"parent"], NO, negative);
    expect_flag(@"parent is not a changed key", [record.changedKeys containsObject:@"parent"], NO, negative);
    expect_text(@"parent cleared", raised(^{ [record setParentReferenceFromRecord:nil]; }), @"ok", negative);
    expect_flag(@"parent is nil after clearing", record.parent == nil, YES, negative);
    [record setParentReferenceFromRecordID:sameZone];

    CKRecord *copied = [record copy];
    expect_flag(@"copy is a new object", copied == record, NO, negative);
    expect_flag(@"copy keeps the keys", [[NSSet setWithArray:copied.allKeys] isEqualToSet:[NSSet setWithArray:record.allKeys]], YES, negative);
    expect_flag(@"copy keeps the changed keys", [[NSSet setWithArray:copied.changedKeys] isEqualToSet:[NSSet setWithArray:record.changedKeys]], YES, negative);
    expect_text(@"copy keeps the encrypted value", copied.encryptedValues[@"secret"], @"s", negative);
    expect_text(@"copy keeps the parent", scrubbed([copied.parent.recordID description]),
                @"<CKRecordID: ADDR; recordName=p, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_flag(@"copy is not equal to the original", [copied isEqual:record], NO, negative);

    CKRecord *restored = [NSKeyedUnarchiver unarchiveObjectWithData:[NSKeyedArchiver archivedDataWithRootObject:record]];
    expect_text(@"archive class", NSStringFromClass([restored class]), @"CKRecord", negative);
    expect_text(@"archive record type", restored.recordType, @"Note", negative);
    expect_text(@"archive record id", scrubbed([restored.recordID description]),
                @"<CKRecordID: ADDR; recordName=R, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_text(@"archive title", restored[@"title"], @"Milk", negative);
    expect_text(@"archive array", [((NSArray *)restored[@"arr"]) componentsJoinedByString:@","], @"1,2", negative);
    expect_text(@"archive encrypted value", restored.encryptedValues[@"secret"], @"s", negative);
    expect_flag(@"archive keeps the encrypted key as a key", [restored.allKeys containsObject:@"secret"], YES, negative);
    expect_flag(@"archive keeps changed keys", [restored.changedKeys containsObject:@"title"], YES, negative);
    expect_text(@"archive parent", scrubbed([restored.parent.recordID description]),
                @"<CKRecordID: ADDR; recordName=p, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_flag(@"archive is not equal to the original", [restored isEqual:record], NO, negative);

    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initRequiringSecureCoding:NO];
    [archiver encodeObject:@"prefix" forKey:@"outer"];
    [record encodeSystemFieldsWithCoder:archiver];
    [archiver finishEncoding];
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:archiver.encodedData error:NULL];
    unarchiver.requiresSecureCoding = NO;
    expect_text(@"system fields outer key", [unarchiver decodeObjectOfClass:[NSString class] forKey:@"outer"], @"prefix", negative);
    CKRecord *system = [[CKRecord alloc] initWithCoder:unarchiver];
    expect_text(@"system fields type", system.recordType, @"Note", negative);
    expect_text(@"system fields record id", scrubbed([system.recordID description]),
                @"<CKRecordID: ADDR; recordName=R, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_text(@"system fields parent", scrubbed([system.parent.recordID description]),
                @"<CKRecordID: ADDR; recordName=p, zoneID=_defaultZone:__defaultOwner__>", negative);
    expect_flag(@"system fields carry no values", system.allKeys.count == 0, YES, negative);
    expect_flag(@"system fields carry no changed keys", system.changedKeys.count == 0, YES, negative);
    expect_flag(@"record supports secure coding", [CKRecord supportsSecureCoding], YES, negative);

    CKQuery *query = [[CKQuery alloc] initWithRecordType:@"Note" predicate:[NSPredicate predicateWithValue:YES]];
    expect_text(@"query type", query.recordType, @"Note", negative);
    expect_text(@"query predicate", query.predicate.description, @"TRUEPREDICATE", negative);
    expect_flag(@"query sort descriptors are nil", query.sortDescriptors == nil, YES, negative);
    expect_text(@"query nil predicate", raised(^{ [[CKQuery alloc] initWithRecordType:@"Note" predicate:nil]; }),
                @"CKException|predicate can not be nil. Use [NSPredicate predicateWithFormat:@\"TRUEPREDICATE\"] to query for all records of a given type", negative);
    expect_text(@"query nil type", raised(^{ [[CKQuery alloc] initWithRecordType:nil predicate:[NSPredicate predicateWithValue:YES]]; }),
                @"CKException|recordType can not be nil", negative);
    expect_text(@"query init", raised(^{ initialised([CKQuery class]); }),
                @"NSInvalidArgumentException|You must call -[CKQuery initWithRecordType:predicate:sortDescriptors:]", negative);
    expect_text(@"server change token init", raised(^{ initialised([CKServerChangeToken class]); }),
                @"CKException|You can't call init on CKServerChangeToken", negative);
}
