#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

@interface RevenantCKAssetEntry : NSObject
@property (nonatomic, strong) CKRecord *record;
@property (nonatomic, copy) NSString *fieldName;
@property (nonatomic, strong) CKRecordZoneID *zoneID;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSDictionary *singleFile;
@end

@implementation RevenantCKAssetEntry

@synthesize record = _record;
@synthesize fieldName = _fieldName;
@synthesize zoneID = _zoneID;
@synthesize url = _url;
@synthesize singleFile = _singleFile;

@end

@interface RevenantCKAssetUpload : NSObject
@property (nonatomic, strong) CKContainer *container;
@property (nonatomic, strong) CKDatabase *database;
@property (nonatomic, strong) CKOperation *operation;
@property (nonatomic, strong) NSArray<RevenantCKAssetEntry *> *entries;
@property (nonatomic, strong) NSArray<CKRecordZoneID *> *zones;
@property (nonatomic, strong) NSMutableDictionary *failures;
@property (nonatomic, copy) void (^completion)(NSDictionary *uploaded, NSDictionary *failures, NSError *cancelled);
- (void)start;
@end

@implementation RevenantCKAssetUpload

@synthesize container = _container;
@synthesize database = _database;
@synthesize operation = _operation;
@synthesize entries = _entries;
@synthesize zones = _zones;
@synthesize failures = _failures;
@synthesize completion = _completion;

- (void)start
{
    [self requestZone:0];
}

- (void)failEntry:(RevenantCKAssetEntry *)entry error:(NSError *)error
{
    if (!self.failures[entry.record.recordID]) {
        self.failures[entry.record.recordID] = error;
    }
    entry.url = nil;
    entry.singleFile = nil;
}

- (void)requestZone:(NSUInteger)index
{
    if (self.operation.isCancelled) {
        [self finishCancelled];
        return;
    }
    if (index == self.zones.count) {
        [self uploadEntry:0];
        return;
    }
    CKRecordZoneID *zone = self.zones[index];
    NSMutableArray<RevenantCKAssetEntry *> *group = [NSMutableArray array];
    NSMutableArray *tokens = [NSMutableArray array];
    for (RevenantCKAssetEntry *entry in self.entries) {
        if ([entry.zoneID isEqual:zone]) {
            [group addObject:entry];
            [tokens addObject:RevenantCKAssetToken(entry.record, entry.fieldName)];
        }
    }
    NSDictionary *body = @{@"zoneID": RevenantCKZoneIDDocument(zone), @"tokens": tokens};
    RevenantCKTransport *transport = [RevenantCKTransport shared];
    [transport performContainer:self.container database:self.database environment:[transport environmentForContainer:self.container]
                         method:@"POST" path:@"assets/upload" body:body
                     completion:^(id answer, NSError *error) {
        for (RevenantCKAssetEntry *entry in group) {
            if (error) {
                [self failEntry:entry error:error];
                continue;
            }
            NSString *url = RevenantCKAssetUploadURL(answer, entry.record.recordID.recordName, entry.fieldName);
            if (url) {
                entry.url = url;
            } else {
                [self failEntry:entry error:RevenantCKError(CKErrorInternalError, @"The upload answered no URL for an asset", nil)];
            }
        }
        [self requestZone:index + 1];
    }];
}

- (void)uploadEntry:(NSUInteger)index
{
    if (self.operation.isCancelled) {
        [self finishCancelled];
        return;
    }
    if (index == self.entries.count) {
        [self finish];
        return;
    }
    RevenantCKAssetEntry *entry = self.entries[index];
    if (!entry.url) {
        [self uploadEntry:index + 1];
        return;
    }
    CKAsset *asset = [entry.record objectForKey:entry.fieldName];
    if (!asset.fileURL || ![[NSFileManager defaultManager] fileExistsAtPath:asset.fileURL.path]) {
        [self failEntry:entry error:RevenantCKError(CKErrorAssetFileNotFound,
                                                    [NSString stringWithFormat:@"The asset %@ of %@ has no file to upload", entry.fieldName,
                                                     entry.record.recordID.recordName], nil)];
        [self uploadEntry:index + 1];
        return;
    }
    RevenantCKUploadAssetFile(asset.fileURL, [NSURL URLWithString:entry.url], ^(NSDictionary *singleFile, NSError *error) {
        if (error) {
            [self failEntry:entry error:error];
        } else {
            entry.singleFile = singleFile;
        }
        [self uploadEntry:index + 1];
    });
}

- (void)finish
{
    NSMutableDictionary *uploaded = [NSMutableDictionary dictionary];
    for (RevenantCKAssetEntry *entry in self.entries) {
        if (!entry.singleFile || self.failures[entry.record.recordID]) {
            continue;
        }
        NSMutableDictionary *byField = uploaded[entry.record.recordID] ?: [NSMutableDictionary dictionary];
        byField[entry.fieldName] = entry.singleFile;
        uploaded[entry.record.recordID] = byField;
    }
    void (^completion)(NSDictionary *, NSDictionary *, NSError *) = self.completion;
    self.completion = nil;
    completion(uploaded, self.failures, nil);
}

- (void)finishCancelled
{
    void (^completion)(NSDictionary *, NSDictionary *, NSError *) = self.completion;
    self.completion = nil;
    completion(nil, nil, RevenantCKError(CKErrorOperationCancelled, @"The operation was cancelled before its assets were uploaded", nil));
}

@end

BOOL RevenantCKRecordSendsAllKeys(CKRecord *record, CKRecordSavePolicy policy)
{
    return policy == CKRecordSaveAllKeys || !record.recordChangeTag;
}

NSArray<NSString *> *RevenantCKRecordAssetKeys(CKRecord *record, NSError **error)
{
    NSMutableArray *keys = [NSMutableArray array];
    NSDictionary *snapshot = RevenantCKFieldsSnapshot(record);
    for (NSString *key in snapshot) {
        id value = snapshot[key];
        if ([value isKindOfClass:[CKAsset class]]) {
            [keys addObject:key];
            continue;
        }
        if ([value isKindOfClass:[NSArray class]]) {
            for (id item in value) {
                if ([item isKindOfClass:[CKAsset class]]) {
                    if (error) {
                        *error = RevenantCKError(CKErrorInvalidArguments,
                                                 [NSString stringWithFormat:@"%@ has a list of assets, which the upload steps of the CloudKit Web Services Reference do not describe, so it is not sent",
                                                  record.recordID.recordName], nil);
                    }
                    return nil;
                }
            }
        }
    }
    return keys;
}

NSArray<NSString *> *RevenantCKRecordAssetUploadKeys(CKRecord *record, CKRecordSavePolicy policy)
{
    NSMutableArray *keys = [NSMutableArray array];
    BOOL sendsAll = RevenantCKRecordSendsAllKeys(record, policy);
    for (NSString *key in RevenantCKRecordAssetKeys(record, NULL) ?: @[]) {
        BOOL sent = sendsAll || [record.changedKeys containsObject:key];
        BOOL changed = [record.changedKeys containsObject:key];
        if (sent && (changed || !RevenantCKAssetServerDocument([record objectForKey:key]))) {
            [keys addObject:key];
        }
    }
    return keys;
}

NSDictionary *RevenantCKAssetToken(CKRecord *record, NSString *fieldName)
{
    return @{@"recordName": record.recordID.recordName, @"recordType": record.recordType, @"fieldName": fieldName};
}

NSArray *RevenantCKAssetTokens(NSArray<CKRecord *> *records, CKRecordSavePolicy policy, NSError **error)
{
    NSMutableArray *tokens = [NSMutableArray array];
    for (CKRecord *record in records) {
        if (!RevenantCKRecordAssetKeys(record, error)) {
            return nil;
        }
        for (NSString *key in RevenantCKRecordAssetUploadKeys(record, policy)) {
            [tokens addObject:RevenantCKAssetToken(record, key)];
        }
    }
    return tokens;
}

NSString *RevenantCKAssetUploadURL(NSDictionary *answer, NSString *recordName, NSString *fieldName)
{
    for (NSDictionary *token in [answer[@"tokens"] isKindOfClass:[NSArray class]] ? answer[@"tokens"] : @[]) {
        if ([token[@"recordName"] isEqualToString:recordName] && [token[@"fieldName"] isEqualToString:fieldName]
            && [token[@"url"] isKindOfClass:[NSString class]]) {
            return token[@"url"];
        }
    }
    return nil;
}

void RevenantCKUploadAssetFile(NSURL *file, NSURL *destination, void (^completion)(NSDictionary *singleFile, NSError *error))
{
    NSError *attributesError = nil;
    NSDictionary *attributes = file.path ? [[NSFileManager defaultManager] attributesOfItemAtPath:file.path error:&attributesError] : nil;
    if (!attributes) {
        completion(nil, attributesError ?: RevenantCKError(CKErrorAssetFileNotFound, @"The asset names no file", nil));
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:destination];
    request.HTTPMethod = @"POST";
    request.HTTPBodyStream = [NSInputStream inputStreamWithURL:file];
    [request setValue:[NSString stringWithFormat:@"%llu", [attributes fileSize]] forHTTPHeaderField:@"Content-Length"];
    [request setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    [[RevenantCKTransport shared] send:request completion:^(id body, NSError *error) {
        if (error) {
            completion(nil, error);
            return;
        }
        NSDictionary *singleFile = [body[@"singleFile"] isKindOfClass:[NSDictionary class]] ? body[@"singleFile"] : nil;
        if (!singleFile) {
            completion(nil, RevenantCKError(CKErrorInternalError, @"The upload answered no singleFile", nil));
            return;
        }
        completion(singleFile, nil);
    }];
}

void RevenantCKUploadAssets(CKContainer *container, CKDatabase *database, NSArray<CKRecord *> *records, CKRecordSavePolicy policy,
                            CKOperation *operation,
                            void (^completion)(NSDictionary *uploaded, NSDictionary *failures, NSError *cancelled))
{
    NSMutableArray<RevenantCKAssetEntry *> *entries = [NSMutableArray array];
    NSMutableArray<CKRecordZoneID *> *zones = [NSMutableArray array];
    NSMutableDictionary *failures = [NSMutableDictionary dictionary];
    for (CKRecord *record in records) {
        for (NSString *key in RevenantCKRecordAssetUploadKeys(record, policy)) {
            RevenantCKAssetEntry *entry = [[RevenantCKAssetEntry alloc] init];
            entry.record = record;
            entry.fieldName = key;
            entry.zoneID = record.recordID.zoneID;
            [entries addObject:entry];
            if (![zones containsObject:entry.zoneID]) {
                [zones addObject:entry.zoneID];
            }
        }
    }
    if (!entries.count) {
        completion(@{}, @{}, nil);
        return;
    }
    if (!container || !database) {
        for (RevenantCKAssetEntry *entry in entries) {
            failures[entry.record.recordID] = RevenantCKError(CKErrorInvalidArguments, @"The assets name no database", nil);
        }
        completion(@{}, failures, nil);
        return;
    }
    RevenantCKAssetUpload *upload = [[RevenantCKAssetUpload alloc] init];
    upload.container = container;
    upload.database = database;
    upload.operation = operation;
    upload.entries = entries;
    upload.zones = zones;
    upload.failures = failures;
    upload.completion = completion;
    [upload start];
}
