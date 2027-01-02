#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKSubscription.h"

#import <objc/runtime.h>

@interface CKOperation (RevenantCKShared)
- (void)revenant_finish;
@end

static NSError *RevenantCKEmptyRequestError(CKContainer *container)
{
    NSString *identifier = container.containerIdentifier;
    if (!identifier.length) {
        return RevenantCKBadContainer(nil);
    }
    return [[RevenantCKCredentials shared] apiTokenForContainer:identifier] ? nil : RevenantCKNotAuthenticated();
}

#pragma mark - CKOperation

@implementation CKOperation
{
    CKOperationID _operationID;
    BOOL _longLived;
    BOOL _allowsCellularAccess;
    NSTimeInterval _timeoutIntervalForRequest;
    NSTimeInterval _timeoutIntervalForResource;
    BOOL _revenantExecuting;
    BOOL _revenantFinished;
}

- (instancetype)init
{
    if (object_getClass(self) == [CKOperation class]) {
        [NSException raise:NSInternalInconsistencyException
                    format:@"You must use a concrete subclass of CKOperation", nil];
        return nil;
    }
    self = [super init];
    if (self) {
        [self revenant_setUp];
    }
    return self;
}

- (void)revenant_setUp
{
    _operationID = (CKOperationID)[[NSUUID UUID] UUIDString];
    _longLived = NO;
    _allowsCellularAccess = YES;
    _timeoutIntervalForRequest = 60.0;
    _timeoutIntervalForResource = 7.0 * 24.0 * 60.0 * 60.0;
}

- (BOOL)isConcurrent
{
    return YES;
}

- (BOOL)isAsynchronous
{
    return YES;
}

- (BOOL)isExecuting
{
    return _revenantExecuting;
}

- (BOOL)isFinished
{
    return _revenantFinished;
}

- (void)start
{
    [self willChangeValueForKey:@"isExecuting"];
    _revenantExecuting = YES;
    [self didChangeValueForKey:@"isExecuting"];
    [self main];
}

- (void)main
{
    [self revenant_finish];
}

- (void)revenant_finish
{
    [RevenantCKOPScheduler complete:self];
    if (_revenantFinished) {
        return;
    }
    [self willChangeValueForKey:@"isExecuting"];
    [self willChangeValueForKey:@"isFinished"];
    _revenantExecuting = NO;
    _revenantFinished = YES;
    [self didChangeValueForKey:@"isExecuting"];
    [self didChangeValueForKey:@"isFinished"];
}

- (CKDatabase *)revenant_requestDatabase
{
    return nil;
}

- (void)revenant_send:(NSString *)method path:(NSString *)path body:(NSDictionary *)body
           completion:(void (^)(id answer, NSError *error))completion
{
    if (self.isCancelled) {
        completion(nil, RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled", nil));
        return;
    }
    CKContainer *container = self.container;
    if (!container) {
        completion(nil, RevenantCKBadContainer(nil));
        return;
    }
    [[RevenantCKTransport shared] performContainer:container
                                          database:[self revenant_requestDatabase]
                                       environment:[[RevenantCKTransport shared] environmentForContainer:container]
                                            method:method
                                              path:path
                                              body:body
                                        completion:completion];
}

- (void)revenant_sendAll:(NSArray<NSDictionary *> *)requests
              completion:(void (^)(NSArray *answers, NSArray *errors))completion
{
    NSMutableArray *answers = [NSMutableArray arrayWithCapacity:requests.count];
    NSMutableArray *errors = [NSMutableArray arrayWithCapacity:requests.count];
    for (NSUInteger index = 0; index < requests.count; index++) {
        [answers addObject:NSNull.null];
        [errors addObject:NSNull.null];
    }
    dispatch_group_t group = dispatch_group_create();
    for (NSUInteger index = 0; index < requests.count; index++) {
        NSDictionary *request = requests[index];
        dispatch_group_enter(group);
        [self revenant_send:request[@"method"] path:request[@"path"] body:request[@"body"]
                 completion:^(id answer, NSError *error) {
            @synchronized (answers) {
                answers[index] = answer ?: NSNull.null;
                errors[index] = error ?: NSNull.null;
            }
            dispatch_group_leave(group);
        }];
    }
    dispatch_group_notify(group, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        completion(answers, errors);
    });
}

- (void)runMethod:(NSString *)method path:(NSString *)path body:(NSDictionary *)body
      completion:(void (^)(id body, NSError *error))completion
{
    CKOperation *retainedSelf = self;
    [self revenant_send:method path:path body:body completion:^(id answer, NSError *error) {
        CKOperation *strongSelf = retainedSelf;
        completion(error ? nil : answer, error);
        [strongSelf revenant_finish];
    }];
}

- (NSError *)partialFailureWithItems:(NSDictionary *)items
{
    if (!items.count) {
        return nil;
    }
    return RevenantCKError(CKErrorPartialFailure, @"Some items failed", @{CKPartialErrorsByItemIDKey: items});
}

@end

#pragma mark - CKDatabaseOperation

@implementation CKDatabaseOperation

- (CKDatabase *)revenant_requestDatabase
{
    return self.database ?: [self.container privateCloudDatabase];
}

- (CKContainer *)container
{
    CKDatabase *database = self.database;
    return (database ? [database ck_container] : nil) ?: self.configuration.container ?: [CKContainer defaultContainer];
}

- (void)setContainer:(CKContainer *)container
{
    CKOperationConfiguration *configuration = self.configuration;
    if (configuration) {
        configuration.container = container;
    } else {
        CKOperationConfiguration *made = [[CKOperationConfiguration alloc] init];
        made.container = container;
        self.configuration = made;
    }
}

@end

static NSError *RevenantCKFailureOfEveryRequest(NSArray *errors)
{
    for (id error in errors) {
        if (![error isKindOfClass:[NSError class]]) {
            return nil;
        }
    }
    return errors.firstObject;
}

static void RevenantCKFailRecord(CKModifyRecordsOperation *operation, CKRecordID *recordID, CKRecord *record, NSError *error,
                                 BOOL isDeletion, NSMutableDictionary *failures)
{
    if (!recordID) {
        return;
    }
    failures[recordID] = error;
    if (isDeletion) {
        if (operation.perRecordDeleteBlock) {
            operation.perRecordDeleteBlock(recordID, error);
        }
        return;
    }
    if (operation.perRecordSaveBlock) {
        operation.perRecordSaveBlock(recordID, nil, error);
    }
    if (operation.perRecordCompletionBlock) {
        operation.perRecordCompletionBlock(record, error);
    }
}

#pragma mark - CKModifyRecordsOperation

@implementation CKModifyRecordsOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _atomic = YES;
        _savePolicy = CKRecordSaveChangedKeys;
    }
    return self;
}

- (instancetype)initWithRecordsToSave:(NSArray<CKRecord *> *)recordsToSave
                       recordIDsToDelete:(NSArray<CKRecordID *> *)recordIDsToDelete
{
    self = [self init];
    if (self) {
        _recordsToSave = [recordsToSave copy];
        _recordIDsToDelete = [recordIDsToDelete copy];
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    NSArray<CKRecord *> *saves = self.recordsToSave ?: @[];
    NSArray<CKRecordID *> *deletes = self.recordIDsToDelete ?: @[];
    if (!saves.count && !deletes.count) {
        NSError *error = RevenantCKEmptyRequestError(self.container);
        if (self.modifyRecordsCompletionBlock) {
            self.modifyRecordsCompletionBlock(error ? nil : @[], error ? nil : @[], error);
        }
        [self revenant_finish];
        return;
    }
    if (self.isCancelled) {
        [self revenant_finishCancelled];
        return;
    }
    CKModifyRecordsOperation *operation = self;
    RevenantCKUploadAssets(self.container, [self revenant_requestDatabase], saves, self.savePolicy, self,
                           ^(NSDictionary *uploaded, NSDictionary *failures, NSError *cancelled) {
        if (cancelled) {
            if (operation.modifyRecordsCompletionBlock) {
                operation.modifyRecordsCompletionBlock(nil, nil, cancelled);
            }
            [operation revenant_finish];
            return;
        }
        [operation revenant_modifyRecords:saves deletes:deletes uploaded:uploaded assetFailures:failures];
    });
}

- (void)revenant_finishCancelled
{
    if (self.modifyRecordsCompletionBlock) {
        self.modifyRecordsCompletionBlock(nil, nil, RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled", nil));
    }
    [self revenant_finish];
}

- (void)revenant_modifyRecords:(NSArray<CKRecord *> *)saves deletes:(NSArray<CKRecordID *> *)deletes
                      uploaded:(NSDictionary *)uploaded assetFailures:(NSDictionary *)assetFailures
{
    NSMutableDictionary *savesByID = [NSMutableDictionary dictionary];
    for (CKRecord *record in saves) {
        savesByID[record.recordID] = record;
    }
    NSMutableDictionary *failures = [NSMutableDictionary dictionary];
    NSMutableArray<CKRecord *> *candidates = [NSMutableArray array];
    for (CKRecord *record in saves) {
        NSError *assetError = assetFailures[record.recordID];
        if (assetError) {
            RevenantCKFailRecord(self, record.recordID, record, assetError, NO, failures);
        } else {
            [candidates addObject:record];
        }
    }
    NSDictionary *refused = nil;
    NSArray *plans = RevenantCKModifyRecordsPlans(candidates, deletes, self.savePolicy, self.atomic, uploaded, &refused);
    for (CKRecordID *recordID in refused) {
        RevenantCKFailRecord(self, recordID, savesByID[recordID], refused[recordID], NO, failures);
    }
    if (self.atomic && failures.count) {
        NSMutableSet *failedZones = [NSMutableSet set];
        for (CKRecordID *recordID in failures) {
            [failedZones addObject:recordID.zoneID];
        }
        NSMutableArray<CKRecord *> *rest = [NSMutableArray array];
        for (CKRecord *record in candidates) {
            if (failures[record.recordID]) {
                continue;
            }
            if ([failedZones containsObject:record.recordID.zoneID]) {
                RevenantCKFailRecord(self, record.recordID, record, RevenantCKError(CKErrorBatchRequestFailed,
                                     @"Another record of the zone cannot be saved, so the batch is not saved", nil), NO, failures);
            } else {
                [rest addObject:record];
            }
        }
        NSMutableArray<CKRecordID *> *restDeletes = [NSMutableArray array];
        for (CKRecordID *recordID in deletes) {
            if ([failedZones containsObject:recordID.zoneID]) {
                RevenantCKFailRecord(self, recordID, nil, RevenantCKError(CKErrorBatchRequestFailed,
                                     @"Another record of the zone cannot be saved, so the batch is not saved", nil), YES, failures);
            } else {
                [restDeletes addObject:recordID];
            }
        }
        candidates = rest;
        deletes = restDeletes;
        plans = RevenantCKModifyRecordsPlans(candidates, deletes, self.savePolicy, self.atomic, uploaded, NULL);
    }
    if (self.isCancelled) {
        [self revenant_finishCancelled];
        return;
    }
    NSMutableArray *requests = [NSMutableArray array];
    for (NSDictionary *plan in plans) {
        [requests addObject:@{@"method": @"POST", @"path": @"records/modify", @"body": plan[@"body"]}];
    }
    CKModifyRecordsOperation *operation = self;
    NSSet *deleteIDs = [NSSet setWithArray:deletes];
    BOOL failedBeforeRequests = failures.count > 0;
    [self revenant_sendAll:requests completion:^(NSArray *answers, NSArray *errors) {
        NSMutableArray *saved = [NSMutableArray array];
        NSMutableArray *deleted = [NSMutableArray array];
        for (NSUInteger index = 0; index < plans.count; index++) {
            NSDictionary *plan = plans[index];
            CKRecordZoneID *zone = plan[@"zoneID"];
            NSError *requestError = [errors[index] isKindOfClass:[NSError class]] ? errors[index] : nil;
            if (requestError) {
                for (CKRecord *record in plan[@"saves"]) {
                    if (!failures[record.recordID]) {
                        RevenantCKFailRecord(operation, record.recordID, record, requestError, NO, failures);
                    }
                }
                for (CKRecordID *recordID in plan[@"deletes"]) {
                    RevenantCKFailRecord(operation, recordID, nil, requestError, YES, failures);
                }
                continue;
            }
            NSDictionary *answer = [answers[index] isKindOfClass:[NSDictionary class]] ? answers[index] : nil;
            for (NSDictionary *document in [answer[@"records"] isKindOfClass:[NSArray class]] ? answer[@"records"] : @[]) {
                NSDictionary *placed = RevenantCKAnswerInZone(document, zone);
                CKRecordID *recordID = RevenantCKRecordIDFromDocument(placed);
                NSError *itemError = RevenantCKItemError(document);
                if (itemError) {
                    RevenantCKFailRecord(operation, recordID, savesByID[recordID], itemError, [deleteIDs containsObject:recordID], failures);
                    continue;
                }
                if ([document[@"deleted"] boolValue]) {
                    if (recordID) {
                        [deleted addObject:recordID];
                        if (operation.perRecordDeleteBlock) {
                            operation.perRecordDeleteBlock(recordID, nil);
                        }
                    }
                    continue;
                }
                CKRecord *record = RevenantCKRecordFromResult(placed, nil);
                if (!record) {
                    continue;
                }
                [saved addObject:record];
                if (operation.perRecordSaveBlock) {
                    operation.perRecordSaveBlock(record.recordID, record, nil);
                }
                if (operation.perRecordCompletionBlock) {
                    operation.perRecordCompletionBlock(record, nil);
                }
                if (operation.perRecordProgressBlock) {
                    operation.perRecordProgressBlock(record, 1.0);
                }
            }
        }
        NSError *overall = (failedBeforeRequests ? nil : RevenantCKFailureOfEveryRequest(errors))
            ?: [operation partialFailureWithItems:failures];
        if (operation.modifyRecordsCompletionBlock) {
            operation.modifyRecordsCompletionBlock(saved, deleted, overall);
        }
        [operation revenant_finish];
    }];
}

@end

#pragma mark - CKModifyRecordZonesOperation

@implementation CKModifyRecordZonesOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _recordZonesToSave = @[];
        _recordZoneIDsToDelete = @[];
    }
    return self;
}

- (instancetype)initWithRecordZonesToSave:(NSArray<CKRecordZone *> *)recordZonesToSave
                        recordZoneIDsToDelete:(NSArray<CKRecordZoneID *> *)recordZoneIDsToDelete
{
    self = [self init];
    if (self) {
        _recordZonesToSave = [recordZonesToSave copy];
        _recordZoneIDsToDelete = [recordZoneIDsToDelete copy];
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    NSArray *saves = self.recordZonesToSave ?: @[];
    NSArray *deletes = self.recordZoneIDsToDelete ?: @[];
    if (!saves.count && !deletes.count) {
        NSError *error = RevenantCKEmptyRequestError(self.container);
        if (self.modifyRecordZonesCompletionBlock) {
            self.modifyRecordZonesCompletionBlock(error ? nil : @[], error ? nil : @[], error);
        }
        [self revenant_finish];
        return;
    }
    NSError *requestError = nil;
    NSDictionary *body = RevenantCKModifyZonesDocument(saves, deletes, &requestError);
    if (!body) {
        if (self.modifyRecordZonesCompletionBlock) {
            self.modifyRecordZonesCompletionBlock(nil, nil, requestError);
        }
        [self revenant_finish];
        return;
    }
    NSSet *deleting = [NSSet setWithArray:deletes];
    CKModifyRecordZonesOperation *retainedSelf = self;
    [self runMethod:@"POST" path:@"zones/modify" body:body completion:^(id answer, NSError *error) {
        CKModifyRecordZonesOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.modifyRecordZonesCompletionBlock) {
                strongSelf.modifyRecordZonesCompletionBlock(nil, nil, error);
            }
            return;
        }
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        NSMutableArray *saved = [NSMutableArray array];
        NSMutableArray *deleted = [NSMutableArray array];
        for (NSDictionary *document in answer[@"zones"]) {
            CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
            NSError *itemError = RevenantCKItemError(document);
            if (itemError) {
                if (zoneID) {
                    failures[zoneID] = itemError;
                }
                continue;
            }
            if (zoneID && [deleting containsObject:zoneID]) {
                [deleted addObject:zoneID];
                if (strongSelf.perRecordZoneDeleteBlock) {
                    strongSelf.perRecordZoneDeleteBlock(zoneID, nil);
                }
                continue;
            }
            CKRecordZone *zone = RevenantCKZoneWithDocument(document);
            if (zone) {
                [saved addObject:zone];
                if (strongSelf.perRecordZoneSaveBlock) {
                    strongSelf.perRecordZoneSaveBlock(zone.zoneID, zone, nil);
                }
            }
        }
        if (strongSelf.modifyRecordZonesCompletionBlock) {
            strongSelf.modifyRecordZonesCompletionBlock(saved, deleted, [strongSelf partialFailureWithItems:failures]);
        }
    }];
}

@end

#pragma mark - CKModifySubscriptionsOperation

@implementation CKModifySubscriptionsOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _subscriptionsToSave = @[];
        _subscriptionIDsToDelete = @[];
    }
    return self;
}

- (instancetype)initWithSubscriptionsToSave:(NSArray<CKSubscription *> *)subscriptionsToSave
                      subscriptionIDsToDelete:(NSArray<CKSubscriptionID> *)subscriptionIDsToDelete
{
    self = [self init];
    if (self) {
        _subscriptionsToSave = [subscriptionsToSave copy];
        _subscriptionIDsToDelete = [subscriptionIDsToDelete copy];
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    NSError *requestError = nil;
    NSDictionary *body = RevenantCKModifySubscriptionsDocument(self.subscriptionsToSave ?: @[], self.subscriptionIDsToDelete ?: @[], &requestError);
    if (!body) {
        if (self.subscriptionsToSave.count == 0 && self.subscriptionIDsToDelete.count == 0) {
            NSError *error = RevenantCKEmptyRequestError(self.container);
            if (self.modifySubscriptionsCompletionBlock) {
                self.modifySubscriptionsCompletionBlock(error ? nil : @[], error ? nil : @[], error);
            }
        } else if (self.modifySubscriptionsCompletionBlock) {
            self.modifySubscriptionsCompletionBlock(nil, nil, requestError);
        }
        [self revenant_finish];
        return;
    }
    NSSet *deleting = [NSSet setWithArray:self.subscriptionIDsToDelete ?: @[]];
    CKModifySubscriptionsOperation *retainedSelf = self;
    [self runMethod:@"POST" path:@"subscriptions/modify" body:body completion:^(id answer, NSError *error) {
        CKModifySubscriptionsOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.modifySubscriptionsCompletionBlock) {
                strongSelf.modifySubscriptionsCompletionBlock(nil, nil, error);
            }
            return;
        }
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        NSMutableArray *saved = [NSMutableArray array];
        for (NSDictionary *document in answer[@"subscriptions"]) {
            NSString *identifier = [document[@"subscriptionID"] isKindOfClass:[NSString class]] ? document[@"subscriptionID"] : nil;
            NSError *itemError = RevenantCKItemError(document);
            if (itemError) {
                if (identifier) {
                    failures[identifier] = itemError;
                }
                continue;
            }
            if (identifier && [deleting containsObject:identifier]) {
                continue;
            }
            CKSubscription *subscription = RevenantCKSubscriptionWithDocument(document);
            if (subscription) {
                [saved addObject:subscription];
                if (strongSelf.perSubscriptionSaveBlock) {
                    strongSelf.perSubscriptionSaveBlock(subscription.subscriptionID, subscription, nil);
                }
            }
        }
        NSMutableArray *deleted = [NSMutableArray array];
        for (CKSubscriptionID identifier in strongSelf.subscriptionIDsToDelete) {
            NSError *itemError = failures[identifier];
            if (!itemError) {
                [deleted addObject:identifier];
            }
            if (strongSelf.perSubscriptionDeleteBlock) {
                strongSelf.perSubscriptionDeleteBlock(identifier, itemError);
            }
        }
        if (strongSelf.modifySubscriptionsCompletionBlock) {
            strongSelf.modifySubscriptionsCompletionBlock(saved, deleted, [strongSelf partialFailureWithItems:failures]);
        }
    }];
}

@end

#pragma mark - CKFetchRecordsOperation

@implementation CKFetchRecordsOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _recordIDs = @[];
        _desiredKeys = nil;
    }
    return self;
}

- (instancetype)initWithRecordIDs:(NSArray<CKRecordID *> *)recordIDs
{
    self = [self init];
    if (self) {
        _recordIDs = [recordIDs copy];
    }
    return self;
}

+ (CKFetchRecordsOperation *)fetchCurrentUserRecordOperation
{
    return [[self alloc] initWithRecordIDs:@[]];
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    NSArray<CKRecordID *> *ids = self.recordIDs;
    if (!ids.count) {
        CKContainer *container = self.container;
        CKRecordID *current = [container currentUserRecordID];
        if (!current) {
            if (self.fetchRecordsCompletionBlock) {
                self.fetchRecordsCompletionBlock(nil, RevenantCKNotAuthenticated());
            }
            [self revenant_finish];
            return;
        }
        ids = @[current];
    }
    NSMutableArray<CKRecordZoneID *> *zones = [NSMutableArray array];
    NSMutableDictionary *groups = [NSMutableDictionary dictionary];
    for (CKRecordID *recordID in ids) {
        NSMutableArray *group = groups[recordID.zoneID];
        if (!group) {
            group = [NSMutableArray array];
            groups[recordID.zoneID] = group;
            [zones addObject:recordID.zoneID];
        }
        [group addObject:recordID];
    }
    NSMutableArray *requests = [NSMutableArray array];
    for (CKRecordZoneID *zoneID in zones) {
        NSError *requestError = nil;
        NSDictionary *body = RevenantCKLookupRecordsDocument(groups[zoneID], self.desiredKeys, &requestError);
        [requests addObject:@{@"method": @"POST", @"path": @"records/lookup", @"body": body ?: @{}}];
    }
    NSSet *desired = self.desiredKeys ? [NSSet setWithArray:self.desiredKeys] : nil;
    CKFetchRecordsOperation *retainedSelf = self;
    [self revenant_sendAll:requests completion:^(NSArray *answers, NSArray *errors) {
        CKFetchRecordsOperation *strongSelf = retainedSelf;
        NSMutableDictionary *found = [NSMutableDictionary dictionary];
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        NSMutableArray<CKRecord *> *ordered = [NSMutableArray array];
        NSMutableDictionary *delivered = [NSMutableDictionary dictionary];
        for (NSUInteger index = 0; index < zones.count; index++) {
            CKRecordZoneID *zoneID = zones[index];
            NSError *groupError = [errors[index] isKindOfClass:[NSError class]] ? errors[index] : nil;
            NSMutableDictionary *itemErrors = [NSMutableDictionary dictionary];
            if (!groupError) {
                for (NSDictionary *document in [answers[index] isKindOfClass:[NSDictionary class]] ? answers[index][@"records"] : nil) {
                    NSDictionary *placed = RevenantCKAnswerInZone(document, zoneID);
                    CKRecordID *recordID = RevenantCKRecordIDFromDocument(placed);
                    NSError *itemError = RevenantCKItemError(document);
                    if (itemError) {
                        if (recordID) {
                            itemErrors[recordID] = itemError;
                        }
                        continue;
                    }
                    CKRecord *record = RevenantCKRecordFromResult(placed, desired);
                    if (record) {
                        found[record.recordID] = record;
                    }
                }
            }
            for (CKRecordID *recordID in groups[zoneID]) {
                CKRecord *record = found[recordID];
                if (record) {
                    [ordered addObject:record];
                    continue;
                }
                NSError *missing = groupError ?: itemErrors[recordID]
                    ?: RevenantCKError(CKErrorUnknownItem, @"The record does not exist", nil);
                failures[recordID] = missing;
                if (strongSelf.perRecordCompletionBlock) {
                    strongSelf.perRecordCompletionBlock(nil, recordID, missing);
                }
            }
        }
        RevenantCKPrepareRecords(ordered, strongSelf,
            ^(CKRecord *record, double fraction) {
                if (strongSelf.perRecordProgressBlock) {
                    strongSelf.perRecordProgressBlock(record.recordID, fraction);
                }
            },
            ^(CKRecord *record, NSError *error) {
                if (error) {
                    failures[record.recordID] = error;
                    if (strongSelf.perRecordCompletionBlock) {
                        strongSelf.perRecordCompletionBlock(nil, record.recordID, error);
                    }
                    return;
                }
                delivered[record.recordID] = record;
                if (strongSelf.perRecordCompletionBlock) {
                    strongSelf.perRecordCompletionBlock(record, record.recordID, nil);
                }
            },
            ^{
                NSError *operationError = RevenantCKFailureOfEveryRequest(errors);
                if (!operationError) {
                    for (NSError *itemError in failures.allValues) {
                        if ([itemError.domain isEqualToString:CKErrorDomain] && itemError.code == CKErrorOperationCancelled) {
                            operationError = RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled", nil);
                            break;
                        }
                    }
                }
                if (strongSelf.fetchRecordsCompletionBlock) {
                    strongSelf.fetchRecordsCompletionBlock(delivered, operationError ?: [strongSelf partialFailureWithItems:failures]);
                }
                [strongSelf revenant_finish];
            });
    }];
}

@end

#pragma mark - CKFetchRecordZonesOperation

@implementation CKFetchRecordZonesOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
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

+ (CKFetchRecordZonesOperation *)fetchAllRecordZonesOperation
{
    return [[self alloc] initWithRecordZoneIDs:@[]];
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    BOOL all = self.recordZoneIDs.count == 0;
    NSDictionary *body = nil;
    if (!all) {
        NSMutableArray *documents = [NSMutableArray array];
        for (CKRecordZoneID *zoneID in self.recordZoneIDs) {
            [documents addObject:RevenantCKZoneIDDocument(zoneID)];
        }
        body = @{@"zoneIDs": documents};
    }
    CKFetchRecordZonesOperation *retainedSelf = self;
    [self runMethod:all ? @"GET" : @"POST" path:all ? @"zones/list" : @"zones/lookup" body:body
        completion:^(id answer, NSError *error) {
        CKFetchRecordZonesOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.fetchRecordZonesCompletionBlock) {
                strongSelf.fetchRecordZonesCompletionBlock(nil, error);
            }
            return;
        }
        NSMutableDictionary *zones = [NSMutableDictionary dictionary];
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        for (NSDictionary *document in answer[@"zones"]) {
            NSError *itemError = RevenantCKItemError(document);
            if (itemError) {
                CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
                if (zoneID) {
                    failures[zoneID] = itemError;
                }
                continue;
            }
            CKRecordZone *zone = RevenantCKZoneWithDocument(document);
            if (zone) {
                zones[zone.zoneID] = zone;
                if (strongSelf.perRecordZoneCompletionBlock) {
                    strongSelf.perRecordZoneCompletionBlock(zone.zoneID, zone, nil);
                }
            }
        }
        if (strongSelf.fetchRecordZonesCompletionBlock) {
            strongSelf.fetchRecordZonesCompletionBlock(zones, [strongSelf partialFailureWithItems:failures]);
        }
    }];
}

@end

#pragma mark - CKFetchSubscriptionsOperation

@implementation CKFetchSubscriptionsOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _subscriptionIDs = @[];
    }
    return self;
}

- (instancetype)initWithSubscriptionIDs:(NSArray<CKSubscriptionID> *)subscriptionIDs
{
    self = [self init];
    if (self) {
        _subscriptionIDs = [subscriptionIDs copy];
    }
    return self;
}

+ (CKFetchSubscriptionsOperation *)fetchAllSubscriptionsOperation
{
    return [[self alloc] initWithSubscriptionIDs:@[]];
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    BOOL all = self.subscriptionIDs.count == 0;
    NSDictionary *body = nil;
    if (!all) {
        NSMutableArray *documents = [NSMutableArray array];
        for (CKSubscriptionID identifier in self.subscriptionIDs) {
            [documents addObject:@{@"subscriptionID": identifier}];
        }
        body = @{@"subscriptions": documents};
    }
    CKFetchSubscriptionsOperation *retainedSelf = self;
    [self runMethod:all ? @"GET" : @"POST" path:all ? @"subscriptions/list" : @"subscriptions/lookup" body:body
        completion:^(id answer, NSError *error) {
        CKFetchSubscriptionsOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.fetchSubscriptionCompletionBlock) {
                strongSelf.fetchSubscriptionCompletionBlock(nil, error);
            }
            return;
        }
        NSMutableDictionary *subscriptions = [NSMutableDictionary dictionary];
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        for (NSDictionary *document in answer[@"subscriptions"]) {
            NSError *itemError = RevenantCKItemError(document);
            if (itemError) {
                NSString *identifier = [document[@"subscriptionID"] isKindOfClass:[NSString class]] ? document[@"subscriptionID"] : nil;
                if (identifier) {
                    failures[identifier] = itemError;
                }
                continue;
            }
            CKSubscription *subscription = RevenantCKSubscriptionWithDocument(document);
            if (subscription) {
                subscriptions[subscription.subscriptionID] = subscription;
                if (strongSelf.perSubscriptionCompletionBlock) {
                    strongSelf.perSubscriptionCompletionBlock(subscription.subscriptionID, subscription, nil);
                }
            }
        }
        if (strongSelf.fetchSubscriptionCompletionBlock) {
            strongSelf.fetchSubscriptionCompletionBlock(subscriptions, [strongSelf partialFailureWithItems:failures]);
        }
    }];
}

@end

#pragma mark - CKQueryOperation

@implementation CKQueryOperation

- (instancetype)init
{
    self = [super init];
    if (self) {
        _resultsLimit = CKQueryOperationMaximumResults;
    }
    return self;
}

- (instancetype)initWithQuery:(CKQuery *)query
{
    self = [self init];
    if (self) {
        _query = [query copy];
    }
    return self;
}

- (instancetype)initWithCursor:(CKQueryCursor *)cursor
{
    self = [self init];
    if (self) {
        _cursor = cursor;
    }
    return self;
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (void)main
{
    CKQuery *query = self.query;
    CKQueryCursor *cursor = self.cursor;
    if (!query && !cursor) {
        if (self.queryCompletionBlock) {
            self.queryCompletionBlock(nil, RevenantCKError(CKErrorInvalidArguments, @"No query and no cursor", nil));
        }
        [self revenant_finish];
        return;
    }
    NSDictionary *body = nil;
    NSString *continuationMarker = nil;
    if (query) {
        NSError *refused = nil;
        body = RevenantCKQueryDocument(query, self.zoneID.zoneName, self.desiredKeys, self.resultsLimit, &refused);
        if (!body) {
            if (self.queryCompletionBlock) {
                self.queryCompletionBlock(nil, refused);
            }
            [self revenant_finish];
            return;
        }
    } else {
        body = RevenantCKQueryCursorBody(cursor, &continuationMarker);
        if (!body) {
            if (self.queryCompletionBlock) {
                self.queryCompletionBlock(nil, RevenantCKError(CKErrorInvalidArguments, @"The cursor is not one this backport made", nil));
            }
            [self revenant_finish];
            return;
        }
    }
    NSMutableDictionary *request = [body mutableCopy];
    if (continuationMarker.length) {
        request[@"continuationMarker"] = continuationMarker;
    }
    CKRecordZoneID *zone = RevenantCKZoneIDFromDocument(body[@"zoneID"]);
    NSSet *desired = self.desiredKeys ? [NSSet setWithArray:self.desiredKeys] : nil;
    CKQueryOperation *retainedSelf = self;
    [self revenant_send:@"POST" path:@"records/query" body:request completion:^(id answer, NSError *error) {
        CKQueryOperation *strongSelf = retainedSelf;
        if (error) {
            if (strongSelf.queryCompletionBlock) {
                strongSelf.queryCompletionBlock(nil, error);
            }
            [strongSelf revenant_finish];
            return;
        }
        NSMutableDictionary *failures = [NSMutableDictionary dictionary];
        NSMutableArray<CKRecord *> *ordered = [NSMutableArray array];
        for (NSDictionary *document in answer[@"records"]) {
            NSDictionary *placed = RevenantCKAnswerInZone(document, zone);
            CKRecordID *recordID = RevenantCKRecordIDFromDocument(placed);
            NSError *itemError = RevenantCKItemError(document);
            if (itemError) {
                if (recordID) {
                    failures[recordID] = itemError;
                    if (strongSelf.recordMatchedBlock) {
                        strongSelf.recordMatchedBlock(recordID, nil, itemError);
                    }
                }
                continue;
            }
            CKRecord *record = RevenantCKRecordFromResult(placed, desired);
            if (record) {
                [ordered addObject:record];
            }
        }
        RevenantCKPrepareRecords(ordered, strongSelf, nil,
            ^(CKRecord *record, NSError *itemError) {
                if (itemError) {
                    failures[record.recordID] = itemError;
                    if (strongSelf.recordMatchedBlock) {
                        strongSelf.recordMatchedBlock(record.recordID, nil, itemError);
                    }
                    return;
                }
                if (strongSelf.recordMatchedBlock) {
                    strongSelf.recordMatchedBlock(record.recordID, record, nil);
                }
                if (strongSelf.recordFetchedBlock) {
                    strongSelf.recordFetchedBlock(record);
                }
            },
            ^{
                NSString *next = [answer[@"continuationMarker"] isKindOfClass:[NSString class]] ? answer[@"continuationMarker"] : nil;
                CKQueryCursor *nextCursor = next.length ? [[CKQueryCursor alloc] initWithToken:RevenantCKQueryCursorToken(body, next)] : nil;
                if (strongSelf.queryCompletionBlock) {
                    strongSelf.queryCompletionBlock(nextCursor, [strongSelf partialFailureWithItems:failures]);
                }
                [strongSelf revenant_finish];
            });
    }];
}

@end

#pragma mark - CKFetchRecordChangesOperation

@implementation CKFetchRecordChangesOperation
{
    BOOL _moreComing;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _resultsLimit = CKQueryOperationMaximumResults;
    }
    return self;
}

- (BOOL)moreComing
{
    return _moreComing;
}

- (void)takeMoreComing:(BOOL)moreComing
{
    _moreComing = moreComing;
}

- (instancetype)initWithRecordZoneID:(CKRecordZoneID *)recordZoneID
              previousServerChangeToken:(CKServerChangeToken *)previousServerChangeToken
{
    self = [self init];
    if (self) {
        _recordZoneID = [recordZoneID copy];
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
    if (!self.recordZoneID) {
        if (self.fetchRecordChangesCompletionBlock) {
            self.fetchRecordChangesCompletionBlock(nil, nil, RevenantCKError(CKErrorInvalidArguments, @"No zone", nil));
        }
        [self revenant_finish];
        return;
    }
    NSString *syncToken = nil;
    if (self.previousServerChangeToken.data.length) {
        syncToken = [[NSString alloc] initWithData:self.previousServerChangeToken.data encoding:NSUTF8StringEncoding];
    }
    NSDictionary *body = RevenantCKFetchChangesDocument(self.recordZoneID, syncToken, self.resultsLimit, self.desiredKeys);
    NSSet *desired = self.desiredKeys ? [NSSet setWithArray:self.desiredKeys] : nil;
    CKFetchRecordChangesOperation *retainedSelf = self;
    CKServerChangeToken *previous = self.previousServerChangeToken;
    [self revenant_send:@"POST" path:@"changes/zone" body:body completion:^(id answer, NSError *error) {
        CKFetchRecordChangesOperation *strongSelf = retainedSelf;
        NSDictionary *zone = [answer[@"zones"] isKindOfClass:[NSArray class]] ? [answer[@"zones"] firstObject] : nil;
        NSError *zoneError = error ?: RevenantCKItemError(zone) ?: (zone ? nil : RevenantCKError(CKErrorInternalError, @"The changes answered no zone", nil));
        if (zoneError) {
            if (strongSelf.fetchRecordChangesCompletionBlock) {
                strongSelf.fetchRecordChangesCompletionBlock(nil, nil, zoneError);
            }
            [strongSelf revenant_finish];
            return;
        }
        NSMutableArray<CKRecord *> *changed = [NSMutableArray array];
        for (NSDictionary *document in zone[@"records"]) {
            NSDictionary *placed = RevenantCKAnswerInZone(document, strongSelf.recordZoneID);
            CKRecordID *recordID = RevenantCKRecordIDFromDocument(placed);
            if ([document[@"deleted"] boolValue]) {
                if (recordID && strongSelf.recordWithIDWasDeletedBlock) {
                    strongSelf.recordWithIDWasDeletedBlock(recordID);
                }
                continue;
            }
            CKRecord *record = RevenantCKRecordFromResult(placed, desired);
            if (record) {
                [changed addObject:record];
            }
        }
        NSString *next = [zone[@"syncToken"] isKindOfClass:[NSString class]] ? zone[@"syncToken"] : nil;
        CKServerChangeToken *token = next.length ? RevenantCKServerTokenFromData([next dataUsingEncoding:NSUTF8StringEncoding]) : nil;
        BOOL moreComing = [zone[@"moreComing"] boolValue];
        __block NSError *downloadError = nil;
        RevenantCKPrepareRecords(changed, strongSelf, nil,
            ^(CKRecord *record, NSError *itemError) {
                if (itemError) {
                    if (!downloadError) {
                        downloadError = itemError;
                    }
                    return;
                }
                if (strongSelf.recordChangedBlock) {
                    strongSelf.recordChangedBlock(record);
                }
            },
            ^{
                [strongSelf takeMoreComing:downloadError ? NO : moreComing];
                if (strongSelf.fetchRecordChangesCompletionBlock) {
                    strongSelf.fetchRecordChangesCompletionBlock(downloadError ? previous : token, nil, downloadError);
                }
                [strongSelf revenant_finish];
            });
    }];
}

@end
