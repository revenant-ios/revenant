#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKSubscription.h"


#pragma mark - CKFetchDatabaseChangesOperation

@implementation CKFetchDatabaseChangesOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        [self revenant_setUp];
        _resultsLimit = CKQueryOperationMaximumResults;
    }
    return self;
}

- (instancetype)initWithPreviousServerChangeToken:(CKServerChangeToken *)previousServerChangeToken
{
    self = [self init];
    if (self) {
        _previousServerChangeToken = previousServerChangeToken;
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    NSData *previous = RevenantCKSystemFieldsSnapshotToken(self.previousServerChangeToken);
    if (previous.length) {
        body[@"syncToken"] = [[NSString alloc] initWithData:previous encoding:NSUTF8StringEncoding];
    }
    if (self.resultsLimit) {
        body[@"resultsLimit"] = @(self.resultsLimit);
    }
    CKFetchDatabaseChangesOperation *retainedSelf = self;
    [self runMethod:@"POST" path:@"changes/database" body:body completion:^(id answer, NSError *error) {
        CKFetchDatabaseChangesOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.fetchDatabaseChangesCompletionBlock) {
                strongSelf.fetchDatabaseChangesCompletionBlock(nil, NO, error);
            }
            return;
        }
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        for (NSDictionary *document in answer[@"zones"]) {
            CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
            NSError *zoneError = RevenantCKItemError(document);
            if (zoneError) {
                if (zoneID) {
                    failures[zoneID] = zoneError;
                }
                continue;
            }
            if (zoneID && strongSelf.recordZoneWithIDChangedBlock) {
                strongSelf.recordZoneWithIDChangedBlock(zoneID);
            }
        }
        NSString *next = [answer[@"syncToken"] isKindOfClass:[NSString class]] ? answer[@"syncToken"] : nil;
        CKServerChangeToken *token = next.length ? RevenantCKServerTokenFromData([next dataUsingEncoding:NSUTF8StringEncoding]) : nil;
        BOOL more = [answer[@"moreComing"] boolValue];
        if (strongSelf.fetchDatabaseChangesCompletionBlock) {
            strongSelf.fetchDatabaseChangesCompletionBlock(token, more, [strongSelf partialFailureWithItems:failures]);
        }
    }];
}

@end

@implementation CKFetchRecordZoneChangesOptions

+ (instancetype)options
{
    return [[self alloc] init];
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _resultsLimit = CKQueryOperationMaximumResults;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone
{
    CKFetchRecordZoneChangesOptions *copy = [[[self class] allocWithZone:zone] init];
    copy.previousServerChangeToken = _previousServerChangeToken;
    copy.resultsLimit = _resultsLimit;
    copy.desiredKeys = _desiredKeys;
    return copy;
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<%@: %p; previousServerChangeToken=%@, resultsLimit=%lu, desiredKeys=%@>",
            NSStringFromClass([self class]), self, _previousServerChangeToken,
            (unsigned long)_resultsLimit, _desiredKeys];
}

@end

#pragma mark - The per-zone fetch document

static void RevenantCKTakeZoneChanging(id entry, NSString **token, NSUInteger *limit, NSArray **keys)
{
    if ([entry isKindOfClass:[CKFetchRecordZoneChangesConfiguration class]]) {
        CKFetchRecordZoneChangesConfiguration *configuration = (CKFetchRecordZoneChangesConfiguration *)entry;
        *token = [configuration.previousServerChangeToken.data base64EncodedStringWithOptions:0];
        *limit = configuration.resultsLimit;
        *keys = configuration.desiredKeys;
        return;
    }
    if ([entry isKindOfClass:[CKFetchRecordZoneChangesOptions class]]) {
        CKFetchRecordZoneChangesOptions *options = (CKFetchRecordZoneChangesOptions *)entry;
        *token = [options.previousServerChangeToken.data base64EncodedStringWithOptions:0];
        *limit = options.resultsLimit;
        *keys = options.desiredKeys;
    }
}

#pragma mark - CKFetchRecordZoneChangesOperation

@implementation CKFetchRecordZoneChangesOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        [self revenant_setUp];
        _recordZoneIDs = @[];
    }
    return self;
}

- (instancetype)initWithRecordZoneIDs:(NSArray<CKRecordZoneID *> *)recordZoneIDs
{
    self = [self init];
    if (self) {
        _recordZoneIDs = [recordZoneIDs copy];
    }
    return self;
}

- (instancetype)initWithRecordZoneIDs:(NSArray<CKRecordZoneID *> *)recordZoneIDs
    configurationsByRecordZoneID:(NSDictionary<CKRecordZoneID *, CKFetchRecordZoneChangesConfiguration *> *)configurationsByRecordZoneID
{
    self = [self initWithRecordZoneIDs:recordZoneIDs];
    if (self) {
        _configurationsByRecordZoneID = [configurationsByRecordZoneID copy];
    }
    return self;
}

- (instancetype)initWithRecordZoneIDs:(NSArray<CKRecordZoneID *> *)recordZoneIDs
              optionsByRecordZoneID:(NSDictionary *)optionsByRecordZoneID
{
    self = [self initWithRecordZoneIDs:recordZoneIDs];
    if (self) {
        [self setOptionsByRecordZoneID:optionsByRecordZoneID];
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    if (!self.recordZoneIDs.count) {
        if (self.fetchRecordZoneChangesCompletionBlock) {
            self.fetchRecordZoneChangesCompletionBlock(RevenantCKError(CKErrorInvalidArguments, @"No zone", nil));
        }
        [self revenant_finish];
        return;
    }
    if (self.fetchAllChanges) {
        if (self.fetchRecordZoneChangesCompletionBlock) {
            self.fetchRecordZoneChangesCompletionBlock(RevenantCKError(CKErrorInvalidArguments,
                @"fetchAllChanges has no form in the CloudKit Web Services Reference", nil));
        }
        [self revenant_finish];
        return;
    }
    NSMutableArray *zones = [NSMutableArray array];
    NSMutableDictionary *previousByZone = [NSMutableDictionary dictionary];
    for (CKRecordZoneID *zoneID in self.recordZoneIDs) {
        NSString *token = nil;
        NSUInteger limit = 0;
        NSArray *keys = nil;
        RevenantCKTakeZoneChanging(self.configurationsByRecordZoneID[zoneID]
                                     ?: self.optionsByRecordZoneID[zoneID], &token, &limit, &keys);
        previousByZone[zoneID] = token.length ? RevenantCKServerTokenFromData([token dataUsingEncoding:NSUTF8StringEncoding]) : nil;
        NSMutableDictionary *half = [NSMutableDictionary dictionaryWithObject:RevenantCKZoneIDDocument(zoneID) forKey:@"zoneID"];
        if (token.length) {
            half[@"syncToken"] = token;
        }
        if (limit) {
            half[@"resultsLimit"] = @(limit);
        }
        if (keys.count) {
            half[@"desiredKeys"] = keys;
        }
        [zones addObject:half];
    }
    CKFetchRecordZoneChangesOperation *retainedSelf = self;
    [self revenant_send:@"POST" path:@"changes/zone" body:@{@"zones": zones} completion:^(id answer, NSError *error) {
        CKFetchRecordZoneChangesOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.fetchRecordZoneChangesCompletionBlock) {
                strongSelf.fetchRecordZoneChangesCompletionBlock(error);
            }
            [strongSelf revenant_finish];
            return;
        }
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        dispatch_group_t group = dispatch_group_create();
        for (NSDictionary *document in answer[@"zones"]) {
            CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
            NSError *zoneError = RevenantCKItemError(document);
            if (zoneError && zoneID) {
                @synchronized (failures) {
                    failures[zoneID] = zoneError;
                }
                continue;
            }
            if (!zoneID) {
                continue;
            }
            NSMutableArray<CKRecord *> *changed = [NSMutableArray array];
            for (NSDictionary *record in document[@"records"]) {
                NSDictionary *placed = RevenantCKAnswerInZone(record, zoneID);
                CKRecordID *recordID = RevenantCKRecordIDFromDocument(placed);
                if ([record[@"deleted"] boolValue]) {
                    NSString *type = [record[@"recordType"] isKindOfClass:[NSString class]] ? record[@"recordType"] : @"";
                    if (recordID && strongSelf.recordWithIDWasDeletedBlock) {
                        strongSelf.recordWithIDWasDeletedBlock(recordID, type);
                    }
                    continue;
                }
                CKRecord *changedRecord = RevenantCKRecordFromResult(placed, nil);
                if (changedRecord) {
                    [changed addObject:changedRecord];
                }
            }
            NSString *next = [document[@"syncToken"] isKindOfClass:[NSString class]] ? document[@"syncToken"] : nil;
            CKServerChangeToken *token = next.length ? RevenantCKServerTokenFromData([next dataUsingEncoding:NSUTF8StringEncoding]) : nil;
            CKServerChangeToken *previous = previousByZone[zoneID];
            BOOL moreComing = [document[@"moreComing"] boolValue];
            __block NSError *downloadError = nil;
            dispatch_group_enter(group);
            RevenantCKPrepareRecords(changed, strongSelf, nil,
                ^(CKRecord *changedRecord, NSError *itemError) {
                    if (itemError) {
                        if (!downloadError) {
                            downloadError = itemError;
                        }
                        if (strongSelf.recordWasChangedBlock) {
                            strongSelf.recordWasChangedBlock(changedRecord.recordID, nil, itemError);
                        }
                        return;
                    }
                    if (strongSelf.recordChangedBlock) {
                        strongSelf.recordChangedBlock(changedRecord);
                    }
                    if (strongSelf.recordWasChangedBlock) {
                        strongSelf.recordWasChangedBlock(changedRecord.recordID, changedRecord, nil);
                    }
                },
                ^{
                    CKServerChangeToken *handedOut = downloadError ? previous : token;
                    if (downloadError) {
                        @synchronized (failures) {
                            if (!failures[zoneID]) {
                                failures[zoneID] = downloadError;
                            }
                        }
                    } else if (strongSelf.recordZoneChangeTokensUpdatedBlock) {
                        strongSelf.recordZoneChangeTokensUpdatedBlock(zoneID, handedOut, nil);
                    }
                    if (strongSelf.recordZoneFetchCompletionBlock) {
                        strongSelf.recordZoneFetchCompletionBlock(zoneID, handedOut, nil, downloadError ? NO : moreComing, downloadError);
                    }
                    dispatch_group_leave(group);
                });
        }
        dispatch_group_notify(group, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSError *overall = nil;
            @synchronized (failures) {
                overall = [strongSelf partialFailureWithItems:failures];
            }
            if (strongSelf.fetchRecordZoneChangesCompletionBlock) {
                strongSelf.fetchRecordZoneChangesCompletionBlock(overall);
            }
            [strongSelf revenant_finish];
        });
    }];
}

@end
