#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKRecordPrivate.h"

static CKRecordID *RevenantCKUserRecordIDFromName(id name)
{
    if (![name isKindOfClass:[NSString class]]) {
        return nil;
    }
    CKRecordZoneID *zoneID = [[CKRecordZoneID alloc] initWithZoneName:CKRecordZoneDefaultName ownerName:CKOwnerDefaultName];
    return [[CKRecordID alloc] initWithRecordName:name zoneID:zoneID];
}

CKRecord *RevenantCKRecordFromResult(NSDictionary *result, NSSet *desiredKeys)
{
    if (![result isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *recordType = [result[@"recordType"] isKindOfClass:[NSString class]] ? result[@"recordType"] : nil;
    CKRecordID *recordID = RevenantCKRecordIDFromDocument(result);
    if (!recordType && !recordID) {
        return nil;
    }
    CKRecord *record = [[CKRecord alloc] initWithRecordType:recordType ?: @"" recordID:recordID
        ?: [[CKRecordID alloc] initWithRecordName:[[NSUUID UUID] UUIDString]]];

    NSDictionary *fields = RevenantCKFieldsFromJSON(result[@"fields"]);
    for (NSString *key in fields) {
        if (desiredKeys && ![desiredKeys containsObject:key]) {
            continue;
        }
        RevenantCKRecordSetServerValue(record, fields[key], key);
    }

    if ([record respondsToSelector:@selector(setRecordChangeTag:)]) {
        record.recordChangeTag = [result[@"recordChangeTag"] isKindOfClass:[NSString class]] ? result[@"recordChangeTag"] : nil;
        NSDictionary *created = [result[@"created"] isKindOfClass:[NSDictionary class]] ? result[@"created"] : nil;
        NSDictionary *modified = [result[@"modified"] isKindOfClass:[NSDictionary class]] ? result[@"modified"] : nil;
        record.creationDate = RevenantCKDateFromJSON(created[@"timestamp"]);
        record.creatorUserRecordID = RevenantCKUserRecordIDFromName(created[@"userRecordName"]);
        record.modificationDate = RevenantCKDateFromJSON(modified[@"timestamp"]);
        record.lastModifiedUserRecordID = RevenantCKUserRecordIDFromName(modified[@"userRecordName"]);
    }
    return record;
}

NSArray<CKRecord *> *RevenantCKRecordsFromResults(NSArray *results, NSSet *desiredKeys)
{
    if (![results isKindOfClass:[NSArray class]]) {
        return @[];
    }
    NSMutableArray *records = [NSMutableArray arrayWithCapacity:results.count];
    for (id result in results) {
        CKRecord *record = RevenantCKRecordFromResult(result, desiredKeys);
        if (record) {
            [records addObject:record];
        }
    }
    return records;
}
