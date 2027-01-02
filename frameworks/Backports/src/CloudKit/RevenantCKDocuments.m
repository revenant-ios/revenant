#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKSubscription.h"
#import "RevenantCKRecordPrivate.h"

#import <objc/runtime.h>

static BOOL RevenantCKRefuseDocument(NSError **error, NSString *message)
{
    if (error) {
        *error = RevenantCKError(CKErrorInvalidArguments, message, nil);
    }
    return NO;
}

NSDictionary *RevenantCKSubscriptionDocument(CKSubscription *subscription, NSError **error)
{
    NSMutableDictionary *document = [NSMutableDictionary dictionary];
    document[@"subscriptionID"] = subscription.subscriptionID;
    if ([subscription isKindOfClass:[CKQuerySubscription class]]) {
        CKQuerySubscription *query = (CKQuerySubscription *)subscription;
        NSDictionary *full = RevenantCKQueryDocument([[CKQuery alloc] initWithRecordType:query.recordType
                                                                               predicate:query.predicate ?: [NSPredicate predicateWithValue:YES]],
                                                     nil, nil, 0, error);
        if (!full) {
            return nil;
        }
        document[@"subscriptionType"] = @"query";
        document[@"query"] = full[@"query"];
        document[@"zoneID"] = RevenantCKZoneIDDocument(query.zoneID);
        NSMutableArray *firesOn = [NSMutableArray array];
        if (query.querySubscriptionOptions & CKQuerySubscriptionOptionsFiresOnRecordCreation) {
            [firesOn addObject:@"create"];
        }
        if (query.querySubscriptionOptions & CKQuerySubscriptionOptionsFiresOnRecordUpdate) {
            [firesOn addObject:@"update"];
        }
        if (query.querySubscriptionOptions & CKQuerySubscriptionOptionsFiresOnRecordDeletion) {
            [firesOn addObject:@"delete"];
        }
        if (firesOn.count) {
            document[@"firesOn"] = firesOn;
        }
        if (query.querySubscriptionOptions & CKQuerySubscriptionOptionsFiresOnce) {
            document[@"firesOnce"] = @YES;
        }
    } else if ([subscription isKindOfClass:[CKRecordZoneSubscription class]]) {
        document[@"subscriptionType"] = @"zone";
    } else {
        RevenantCKRefuseDocument(error, @"A database subscription has no form in the CloudKit Web Services Reference, which lists zone and query subscriptions");
        return nil;
    }
    CKNotificationInfo *info = subscription.notificationInfo;
    if (info) {
        if (info.title.length || info.subtitle.length || info.category.length || info.desiredKeys.count || info.shouldSendMutableContent) {
            RevenantCKRefuseDocument(error, @"A notification title, subtitle, category, desired keys or mutable content has no form in the CloudKit Web Services Reference, so it is not sent");
            return nil;
        }
        NSMutableDictionary *notification = [NSMutableDictionary dictionary];
        if (info.shouldSendContentAvailable) {
            notification[@"shouldSendContentAvailable"] = @YES;
        }
        if (info.shouldBadge) {
            notification[@"shouldBadge"] = @YES;
        }
        if (info.soundName) {
            notification[@"soundName"] = info.soundName;
        }
        if (info.alertBody) {
            notification[@"alertBody"] = info.alertBody;
        }
        if (info.alertLocalizationKey) {
            notification[@"alertLocalizationKey"] = info.alertLocalizationKey;
        }
        if (info.alertLocalizationArgs) {
            notification[@"alertLocalizationArgs"] = info.alertLocalizationArgs;
        }
        if (info.alertActionLocalizationKey) {
            notification[@"alertActionLocalizationKey"] = info.alertActionLocalizationKey;
        }
        if (info.alertLaunchImage) {
            notification[@"alertLaunchImage"] = info.alertLaunchImage;
        }
        if (notification.count) {
            document[@"notificationInfo"] = notification;
        }
    }
    return document;
}

static NSString *RevenantCKComparatorOperator(NSString *comparator, NSPredicateOperatorType *operatorType)
{
    static NSDictionary *operators;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        operators = @{@"EQUALS": @(NSEqualToPredicateOperatorType),
                      @"NOT_EQUALS": @(NSNotEqualToPredicateOperatorType),
                      @"LESS_THAN": @(NSLessThanPredicateOperatorType),
                      @"LESS_THAN_OR_EQUALS": @(NSLessThanOrEqualToPredicateOperatorType),
                      @"GREATER_THAN": @(NSGreaterThanPredicateOperatorType),
                      @"GREATER_THAN_OR_EQUALS": @(NSGreaterThanOrEqualToPredicateOperatorType),
                      @"BEGINS_WITH": @(NSBeginsWithPredicateOperatorType),
                      @"IN": @(NSInPredicateOperatorType)};
    });
    NSNumber *number = operators[comparator];
    if (!number) {
        return nil;
    }
    *operatorType = (NSPredicateOperatorType)number.unsignedIntegerValue;
    return comparator;
}

static NSPredicate *RevenantCKPredicateFromFilters(NSArray *filters)
{
    NSMutableArray *subpredicates = [NSMutableArray array];
    for (NSDictionary *filter in filters) {
        NSPredicateOperatorType operatorType;
        if (![filter isKindOfClass:[NSDictionary class]] || ![filter[@"fieldName"] isKindOfClass:[NSString class]]
            || !RevenantCKComparatorOperator(filter[@"comparator"], &operatorType)) {
            continue;
        }
        id value = RevenantCKValueFromJSON(filter[@"fieldValue"][@"value"], NULL);
        if (!value) {
            continue;
        }
        [subpredicates addObject:[NSComparisonPredicate predicateWithLeftExpression:[NSExpression expressionForKeyPath:filter[@"fieldName"]]
                                                                    rightExpression:[NSExpression expressionForConstantValue:value]
                                                                           modifier:NSDirectPredicateModifier
                                                                               type:operatorType
                                                                            options:0]];
    }
    if (subpredicates.count == 1) {
        return subpredicates[0];
    }
    return subpredicates.count ? [NSCompoundPredicate andPredicateWithSubpredicates:subpredicates] : [NSPredicate predicateWithValue:YES];
}

CKSubscription *RevenantCKSubscriptionWithDocument(NSDictionary *document)
{
    if (![document isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *identifier = document[@"subscriptionID"];
    if (![identifier isKindOfClass:[NSString class]] || !identifier.length) {
        return nil;
    }
    NSString *type = document[@"subscriptionType"];
    CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
    CKSubscription *subscription = nil;
    if ([type isEqualToString:@"query"]) {
        NSDictionary *query = [document[@"query"] isKindOfClass:[NSDictionary class]] ? document[@"query"] : nil;
        if (![query[@"recordType"] isKindOfClass:[NSString class]]) {
            return nil;
        }
        CKQuerySubscriptionOptions options = 0;
        for (NSString *event in document[@"firesOn"]) {
            if ([event isEqualToString:@"create"]) {
                options |= CKQuerySubscriptionOptionsFiresOnRecordCreation;
            } else if ([event isEqualToString:@"update"]) {
                options |= CKQuerySubscriptionOptionsFiresOnRecordUpdate;
            } else if ([event isEqualToString:@"delete"]) {
                options |= CKQuerySubscriptionOptionsFiresOnRecordDeletion;
            }
        }
        if ([document[@"firesOnce"] boolValue]) {
            options |= CKQuerySubscriptionOptionsFiresOnce;
        }
        CKQuerySubscription *created = [[CKQuerySubscription alloc] initWithRecordType:query[@"recordType"]
                                                                             predicate:RevenantCKPredicateFromFilters(query[@"filterBy"])
                                                                        subscriptionID:identifier
                                                                               options:options];
        subscription = created;
    } else if ([type isEqualToString:@"zone"]) {
        subscription = [[CKRecordZoneSubscription alloc] initWithZoneID:zoneID ?: [[CKRecordZoneID alloc] initWithZoneName:CKRecordZoneDefaultName
                                                                                                                 ownerName:CKOwnerDefaultName]
                                                          subscriptionID:identifier];
    } else {
        return nil;
    }
    NSDictionary *info = [document[@"notificationInfo"] isKindOfClass:[NSDictionary class]] ? document[@"notificationInfo"] : nil;
    if (info) {
        CKNotificationInfo *notification = [[CKNotificationInfo alloc] init];
        notification.shouldSendContentAvailable = [info[@"shouldSendContentAvailable"] boolValue];
        notification.shouldBadge = [info[@"shouldBadge"] boolValue];
        notification.soundName = info[@"soundName"];
        notification.alertBody = info[@"alertBody"];
        notification.alertLocalizationKey = info[@"alertLocalizationKey"];
        notification.alertLocalizationArgs = info[@"alertLocalizationArgs"];
        notification.alertActionLocalizationKey = info[@"alertActionLocalizationKey"];
        notification.alertLaunchImage = info[@"alertLaunchImage"];
        subscription.notificationInfo = notification;
    }
    return subscription;
}

NSDictionary *RevenantCKFieldsSnapshot(CKRecord *record)
{
    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    for (NSString *key in record.allKeys) {
        if ([key hasPrefix:@"___"]) {
            continue;
        }
        id value = [record objectForKey:key];
        if (value) {
            fields[key] = value;
        }
    }
    return fields;
}

NSDictionary *RevenantCKSystemFieldsSnapshot(CKRecord *record)
{
    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    if (record.recordChangeTag) {
        fields[CKRecordRecordIDKey] = record.recordID;
        fields[@"recordChangeTag"] = record.recordChangeTag;
    }
    if (record.creationDate) {
        fields[CKRecordCreationDateKey] = record.creationDate;
    }
    if (record.modificationDate) {
        fields[CKRecordModificationDateKey] = record.modificationDate;
    }
    if (record.creatorUserRecordID) {
        fields[CKRecordCreatorUserRecordIDKey] = record.creatorUserRecordID;
    }
    if (record.lastModifiedUserRecordID) {
        fields[CKRecordLastModifiedUserRecordIDKey] = record.lastModifiedUserRecordID;
    }
    return fields;
}

NSData *RevenantCKSystemFieldsSnapshotToken(CKServerChangeToken *token)
{
    return token.data;
}

CKServerChangeToken *RevenantCKServerTokenFromData(NSData *data)
{
    return data.length ? [CKServerChangeToken tokenWithData:data] : nil;
}

@interface RevenantCKOPSchedulerEntry : NSObject
@property (nonatomic, strong) NSOperation *operation;
@end

@implementation RevenantCKOPSchedulerEntry

@synthesize operation = _operation;

@end

@implementation RevenantCKOPScheduler

static NSOperationQueue *RevenantCKQueue(void)
{
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [[NSOperationQueue alloc] init];
        queue.maxConcurrentOperationCount = 4;
        [queue setSuspended:NO];
    });
    return queue;
}

+ (void)add:(NSOperation *)operation
{
    if (!operation) {
        return;
    }
    [RevenantCKQueue() addOperation:operation];
}

+ (void)complete:(NSOperation *)operation
{
    objc_setAssociatedObject(operation, "RevenantCKFinished", @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)cancelAll
{
    [RevenantCKQueue() cancelAllOperations];
}

@end

CKUserIdentity *RevenantCKUserIdentityWithDocument(NSDictionary *document)
{
    if (![document isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    CKUserIdentity *identity = [[CKUserIdentity alloc] revenant_identity];
    CKRecordID *recordID = RevenantCKRecordIDFromDocument(document[@"userRecordID"]);
    if (recordID) {
        identity.userRecordID = recordID;
    }
    identity.hasiCloudAccount = [document[@"hasiCloudAccount"] boolValue];
    if ([document[@"lookupInfo"] isKindOfClass:[NSDictionary class]]) {
        identity.lookupInfo = RevenantCKLookupInfoWithDocument(document[@"lookupInfo"]);
    }
    if ([document[@"contactIdentifiers"] isKindOfClass:[NSArray class]]) {
        identity.contactIdentifiers = document[@"contactIdentifiers"];
    }
    return identity;
}

CKUserIdentityLookupInfo *RevenantCKLookupInfoWithDocument(NSDictionary *document)
{
    if (![document isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    if ([document[@"email"] isKindOfClass:[NSString class]]) {
        return [[CKUserIdentityLookupInfo alloc] initWithEmailAddress:document[@"email"]];
    }
    if ([document[@"phoneNumber"] isKindOfClass:[NSString class]]) {
        return [[CKUserIdentityLookupInfo alloc] initWithPhoneNumber:document[@"phoneNumber"]];
    }
    CKRecordID *recordID = RevenantCKRecordIDFromDocument(document[@"userRecordID"]);
    return recordID ? [[CKUserIdentityLookupInfo alloc] initWithUserRecordID:recordID] : nil;
}

CKShareParticipant *RevenantCKShareParticipantWithDocument(NSDictionary *document)
{
    if (![document isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    CKShareParticipant *participant = [[CKShareParticipant alloc] initWithType:CKShareParticipantTypeOwner];
    participant.userIdentity = RevenantCKUserIdentityWithDocument(document[@"userIdentity"]);
    if ([document[@"participantID"] isKindOfClass:[NSString class]]) {
        participant.participantID = document[@"participantID"];
    }
    return participant;
}

CKShareMetadata *RevenantCKShareMetadataWithDocument(NSDictionary *document, CKContainer *container)
{
    if (![document isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *url = [document[@"shareURL"] isKindOfClass:[NSString class]] ? document[@"shareURL"] : nil;
    CKRecordID *root = RevenantCKRecordIDFromDocument(document[@"rootRecordID"]);
    if (!url || !root) {
        return nil;
    }
    CKShareMetadata *metadata = [[CKShareMetadata alloc] initWithRootRecordID:root
                                                         containerIdentifier:container.containerIdentifier
                                                                    shareURL:[NSURL URLWithString:url]
                                                             participantType:CKShareParticipantTypeOwner
                                                                  permission:CKShareParticipantPermissionReadWrite];
    metadata.ownerIdentity = RevenantCKUserIdentityWithDocument(document[@"ownerIdentity"]);
    if ([document[@"hierarchicalRootRecordID"] isKindOfClass:[NSDictionary class]]) {
        metadata.hierarchicalRootRecordID = RevenantCKRecordIDFromDocument(document[@"hierarchicalRootRecordID"]);
    }
    return metadata;
}

static NSDictionary *RevenantCKRecordFieldsDocument(CKRecord *record, CKRecordSavePolicy policy, NSDictionary *uploaded, NSError **error)
{
    NSArray *assetKeys = RevenantCKRecordAssetKeys(record, error);
    if (!assetKeys) {
        return nil;
    }
    NSDictionary *snapshot = RevenantCKFieldsSnapshot(record);
    NSMutableDictionary *plain = [NSMutableDictionary dictionary];
    for (NSString *key in snapshot) {
        if (![assetKeys containsObject:key]) {
            plain[key] = snapshot[key];
        }
    }
    NSMutableDictionary *all = [RevenantCKFieldsToJSON(plain) mutableCopy];
    BOOL sendsAll = RevenantCKRecordSendsAllKeys(record, policy);
    for (NSString *key in assetKeys) {
        BOOL changed = [record.changedKeys containsObject:key];
        if (!sendsAll && !changed) {
            continue;
        }
        NSDictionary *singleFile = uploaded[record.recordID][key];
        NSDictionary *serverDocument = RevenantCKAssetServerDocument(snapshot[key]);
        if (singleFile) {
            all[key] = @{@"value": singleFile};
        } else if (!changed && serverDocument) {
            continue;
        } else {
            if (error) {
                *error = RevenantCKError(CKErrorInvalidArguments,
                                         [NSString stringWithFormat:@"The asset %@ of %@ is not uploaded", key, record.recordID.recordName], nil);
            }
            return nil;
        }
    }
    return all;
}

static NSDictionary *RevenantCKSentFields(CKRecord *record, CKRecordSavePolicy policy, NSDictionary *uploaded, NSError **error)
{
    NSDictionary *all = RevenantCKRecordFieldsDocument(record, policy, uploaded, error);
    if (!all) {
        return nil;
    }
    NSMutableDictionary *sent = RevenantCKRecordSendsAllKeys(record, policy) ? [all mutableCopy] : [NSMutableDictionary dictionary];
    for (NSString *key in record.changedKeys) {
        sent[key] = all[key] ?: @{@"value": [NSNull null]};
    }
    return sent;
}

static NSDictionary *RevenantCKRecordOperationDocument(CKRecord *record, CKRecordSavePolicy policy, NSDictionary *uploaded, NSError **error)
{
    NSString *name = record.recordID.recordName;
    if (RevenantCKRecordEncryptedKeys(record).count) {
        *error = RevenantCKError(CKErrorInvalidArguments,
                                 [NSString stringWithFormat:@"%@ has encrypted values, which the Web Services of CloudKit do not document, so they are not sent", name],
                                 nil);
        return nil;
    }
    if (record.parent || record.share) {
        *error = RevenantCKError(CKErrorInvalidArguments,
                                 [NSString stringWithFormat:@"%@ has a parent or share reference, which the Web Services of CloudKit do not document, so it is not sent", name],
                                 nil);
        return nil;
    }
    NSDictionary *fields = RevenantCKSentFields(record, policy, uploaded, error);
    if (!fields) {
        return nil;
    }
    NSMutableDictionary *document = [NSMutableDictionary dictionary];
    document[@"recordName"] = name;
    document[@"fields"] = fields;
    NSString *operationType;
    if (policy != CKRecordSaveIfServerRecordUnchanged) {
        operationType = @"forceUpdate";
        document[@"recordType"] = record.recordType;
    } else if (!record.recordChangeTag) {
        operationType = @"create";
        document[@"recordType"] = record.recordType;
    } else {
        operationType = @"update";
        document[@"recordChangeTag"] = record.recordChangeTag;
    }
    return @{@"operationType": operationType, @"record": document};
}

NSDictionary *RevenantCKModifyRecordsDocument(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                              CKRecordSavePolicy policy, BOOL atomic, NSError **error)
{
    NSDictionary *refused = nil;
    NSDictionary *body = RevenantCKModifyRecordsDocumentWithAssets(saves, deletes, policy, atomic, @{}, &refused, error);
    if (body && refused.count) {
        if (error) {
            *error = RevenantCKError(CKErrorPartialFailure, @"Some records cannot be sent", @{CKPartialErrorsByItemIDKey: refused});
        }
        return nil;
    }
    return body;
}

NSDictionary *RevenantCKModifyRecordsDocumentWithAssets(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                                        CKRecordSavePolicy policy, BOOL atomic, NSDictionary *uploaded,
                                                        NSDictionary **refused, NSError **error)
{
    __autoreleasing NSError *unused = nil;
    if (!error) {
        error = &unused;
    }
    CKRecordZoneID *zone = nil;
    NSMutableArray *operations = [NSMutableArray array];
    NSMutableDictionary *refusedItems = [NSMutableDictionary dictionary];
    for (CKRecord *record in saves) {
        if (!zone) {
            zone = record.recordID.zoneID;
        } else if (![zone isEqual:record.recordID.zoneID]) {
            *error = RevenantCKError(CKErrorInvalidArguments, @"The records are in several zones, and one request takes one zone", nil);
            return nil;
        }
        NSError *itemError = nil;
        NSDictionary *operation = RevenantCKRecordOperationDocument(record, policy, uploaded, &itemError);
        if (operation) {
            [operations addObject:operation];
        } else {
            refusedItems[record.recordID] = itemError;
        }
    }
    for (CKRecordID *recordID in deletes) {
        if (!zone) {
            zone = recordID.zoneID;
        } else if (![zone isEqual:recordID.zoneID]) {
            *error = RevenantCKError(CKErrorInvalidArguments, @"The records are in several zones, and one request takes one zone", nil);
            return nil;
        }
        [operations addObject:@{@"operationType": @"forceDelete", @"record": @{@"recordName": recordID.recordName}}];
    }
    if (refused) {
        *refused = refusedItems;
    }
    if (!operations.count) {
        if (refusedItems.count) {
            *error = RevenantCKError(CKErrorPartialFailure, @"Some records cannot be sent", @{CKPartialErrorsByItemIDKey: refusedItems});
        } else {
            *error = RevenantCKError(CKErrorInvalidArguments, @"The request has no records", nil);
        }
        return nil;
    }
    return @{@"operations": operations, @"zoneID": RevenantCKZoneIDDocument(zone), @"atomic": @(atomic)};
}

NSError *RevenantCKItemError(NSDictionary *document)
{
    if (![document isKindOfClass:[NSDictionary class]] || !document[@"serverErrorCode"]) {
        return nil;
    }
    return RevenantCKErrorFromPayload(document, nil);
}

NSDictionary *RevenantCKModifyZonesDocument(NSArray<CKRecordZone *> *saves, NSArray<CKRecordZoneID *> *deletes, NSError **error)
{
    NSMutableArray *operations = [NSMutableArray array];
    NSMutableSet *zones = [NSMutableSet set];
    for (CKRecordZone *zone in saves) {
        if ([zones containsObject:zone.zoneID]) {
            RevenantCKRefuseDocument(error, @"One request takes one operation per zone");
            return nil;
        }
        [zones addObject:zone.zoneID];
        [operations addObject:@{@"operationType": @"create", @"zone": @{@"zoneID": RevenantCKZoneIDDocument(zone.zoneID)}}];
    }
    for (CKRecordZoneID *zoneID in deletes) {
        if ([zones containsObject:zoneID]) {
            RevenantCKRefuseDocument(error, @"One request takes one operation per zone");
            return nil;
        }
        [zones addObject:zoneID];
        [operations addObject:@{@"operationType": @"delete", @"zone": @{@"zoneID": RevenantCKZoneIDDocument(zoneID)}}];
    }
    if (!operations.count) {
        RevenantCKRefuseDocument(error, @"The request has no zones");
        return nil;
    }
    return @{@"operations": operations};
}

NSDictionary *RevenantCKModifySubscriptionsDocument(NSArray<CKSubscription *> *saves, NSArray<CKSubscriptionID> *deletes, NSError **error)
{
    NSMutableArray *operations = [NSMutableArray array];
    for (CKSubscription *subscription in saves) {
        NSDictionary *document = RevenantCKSubscriptionDocument(subscription, error);
        if (!document) {
            return nil;
        }
        [operations addObject:@{@"operationType": @"create", @"subscription": document}];
    }
    for (CKSubscriptionID identifier in deletes) {
        [operations addObject:@{@"operationType": @"delete", @"subscription": @{@"subscriptionID": identifier}}];
    }
    if (!operations.count) {
        RevenantCKRefuseDocument(error, @"The request has no subscriptions");
        return nil;
    }
    return @{@"operations": operations};
}

NSDictionary *RevenantCKLookupRecordsDocument(NSArray<CKRecordID *> *recordIDs, NSArray *desiredKeys, NSError **error)
{
    CKRecordZoneID *zone = recordIDs.firstObject.zoneID;
    if (!zone) {
        RevenantCKRefuseDocument(error, @"The lookup has no records");
        return nil;
    }
    NSMutableArray *records = [NSMutableArray array];
    for (CKRecordID *recordID in recordIDs) {
        if (![recordID.zoneID isEqual:zone]) {
            RevenantCKRefuseDocument(error, @"The records are in several zones, and one lookup takes one zone");
            return nil;
        }
        [records addObject:@{@"recordName": recordID.recordName}];
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObjectsAndKeys:records, @"records",
                                 RevenantCKZoneIDDocument(zone), @"zoneID", nil];
    if (desiredKeys.count) {
        body[@"desiredKeys"] = desiredKeys;
    }
    return body;
}

NSDictionary *RevenantCKFetchChangesDocument(CKRecordZoneID *zoneID, NSString *syncToken, NSUInteger resultsLimit, NSArray *desiredKeys)
{
    NSMutableDictionary *zone = [NSMutableDictionary dictionaryWithObject:RevenantCKZoneIDDocument(zoneID) forKey:@"zoneID"];
    if (syncToken.length) {
        zone[@"syncToken"] = syncToken;
    }
    if (resultsLimit) {
        zone[@"resultsLimit"] = @(resultsLimit);
    }
    if (desiredKeys.count) {
        zone[@"desiredKeys"] = desiredKeys;
    }
    return @{@"zones": @[zone]};
}

NSArray<NSDictionary *> *RevenantCKModifyRecordsPlans(NSArray<CKRecord *> *saves, NSArray<CKRecordID *> *deletes,
                                                      CKRecordSavePolicy policy, BOOL atomic, NSDictionary *uploaded,
                                                      NSDictionary **refused)
{
    NSMutableArray<CKRecordZoneID *> *zones = [NSMutableArray array];
    NSMutableDictionary *zoneSaves = [NSMutableDictionary dictionary];
    NSMutableDictionary *zoneDeletes = [NSMutableDictionary dictionary];
    for (CKRecord *record in saves) {
        CKRecordZoneID *zone = record.recordID.zoneID;
        if (![zones containsObject:zone]) {
            [zones addObject:zone];
        }
        NSMutableArray *list = zoneSaves[zone] ?: [NSMutableArray array];
        [list addObject:record];
        zoneSaves[zone] = list;
    }
    for (CKRecordID *recordID in deletes) {
        CKRecordZoneID *zone = recordID.zoneID;
        if (![zones containsObject:zone]) {
            [zones addObject:zone];
        }
        NSMutableArray *list = zoneDeletes[zone] ?: [NSMutableArray array];
        [list addObject:recordID];
        zoneDeletes[zone] = list;
    }
    NSMutableArray *plans = [NSMutableArray array];
    NSMutableDictionary *refusedItems = [NSMutableDictionary dictionary];
    for (CKRecordZoneID *zone in zones) {
        NSArray *recordsInZone = zoneSaves[zone] ?: @[];
        NSArray *deletesInZone = zoneDeletes[zone] ?: @[];
        NSDictionary *zoneRefused = nil;
        NSDictionary *body = RevenantCKModifyRecordsDocumentWithAssets(recordsInZone, deletesInZone, policy, atomic, uploaded,
                                                                       &zoneRefused, NULL);
        [refusedItems addEntriesFromDictionary:zoneRefused ?: @{}];
        if (body) {
            [plans addObject:@{@"zoneID": zone, @"saves": recordsInZone, @"deletes": deletesInZone, @"body": body}];
        }
    }
    if (refused) {
        *refused = refusedItems;
    }
    return plans;
}

NSDictionary *RevenantCKAnswerInZone(NSDictionary *document, CKRecordZoneID *zoneID)
{
    if (!zoneID || ![document isKindOfClass:[NSDictionary class]] || document[@"zoneID"]) {
        return document;
    }
    NSMutableDictionary *placed = [document mutableCopy];
    placed[@"zoneID"] = RevenantCKZoneIDDocument(zoneID);
    return placed;
}
