#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"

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

NSDictionary *RevenantCKAssetToken(CKRecord *record, NSString *fieldName)
{
    return @{@"recordName": record.recordID.recordName, @"recordType": record.recordType, @"fieldName": fieldName};
}

NSArray *RevenantCKAssetTokens(NSArray<CKRecord *> *records, NSError **error)
{
    NSMutableArray *tokens = [NSMutableArray array];
    for (CKRecord *record in records) {
        NSArray *keys = RevenantCKRecordAssetKeys(record, error);
        if (!keys) {
            return nil;
        }
        for (NSString *key in keys) {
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
        completion(nil, attributesError ?: RevenantCKError(CKErrorInvalidArguments, @"The asset names no file", nil));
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

void RevenantCKUploadAssets(CKContainer *container, CKDatabase *database, NSArray<CKRecord *> *records,
                            void (^completion)(NSDictionary *uploaded, NSError *error))
{
    NSMutableArray *pending = [NSMutableArray array];
    NSMutableArray<CKRecordZoneID *> *zones = [NSMutableArray array];
    for (CKRecord *record in records) {
        NSError *keysError = nil;
        NSArray *keys = RevenantCKRecordAssetKeys(record, &keysError);
        if (!keys) {
            completion(nil, keysError);
            return;
        }
        CKRecordZoneID *zone = record.recordID.zoneID;
        for (NSString *key in keys) {
            if (![zones containsObject:zone]) {
                [zones addObject:zone];
            }
            [pending addObject:[NSMutableDictionary dictionaryWithObjectsAndKeys:record, @"record", key, @"fieldName", zone, @"zoneID", nil]];
        }
    }
    if (!pending.count) {
        completion(@{}, nil);
        return;
    }
    if (!container || !database) {
        completion(nil, RevenantCKError(CKErrorInvalidArguments, @"The assets name no database", nil));
        return;
    }
    RevenantCKTransport *transport = [RevenantCKTransport shared];
    NSString *environment = [transport environmentForContainer:container];
    __block void (^requestZone)(NSUInteger);
    __block void (^uploadItem)(NSUInteger);
    requestZone = ^(NSUInteger zoneIndex) {
        if (zoneIndex == zones.count) {
            uploadItem(0);
            return;
        }
        CKRecordZoneID *zone = zones[zoneIndex];
        NSMutableArray *tokens = [NSMutableArray array];
        NSMutableArray *entries = [NSMutableArray array];
        for (NSMutableDictionary *entry in pending) {
            if ([entry[@"zoneID"] isEqual:zone]) {
                [entries addObject:entry];
                [tokens addObject:RevenantCKAssetToken(entry[@"record"], entry[@"fieldName"])];
            }
        }
        NSDictionary *body = @{@"zoneID": RevenantCKZoneIDDocument(zone), @"tokens": tokens};
        [transport performContainer:container database:database environment:environment method:@"POST" path:@"assets/upload" body:body
                         completion:^(id answer, NSError *error) {
            if (error) {
                completion(nil, error);
                return;
            }
            for (NSMutableDictionary *entry in entries) {
                NSString *url = RevenantCKAssetUploadURL(answer, [entry[@"record"] recordID].recordName, entry[@"fieldName"]);
                if (!url) {
                    completion(nil, RevenantCKError(CKErrorInternalError, @"The upload answered no URL for an asset", nil));
                    return;
                }
                entry[@"url"] = url;
            }
            requestZone(zoneIndex + 1);
        }];
    };
    uploadItem = ^(NSUInteger index) {
        if (index == pending.count) {
            requestZone = nil;
            uploadItem = nil;
            NSMutableDictionary *uploaded = [NSMutableDictionary dictionary];
            for (NSDictionary *entry in pending) {
                CKRecordID *recordID = [entry[@"record"] recordID];
                NSMutableDictionary *byField = uploaded[recordID] ?: [NSMutableDictionary dictionary];
                byField[entry[@"fieldName"]] = entry[@"singleFile"];
                uploaded[recordID] = byField;
            }
            completion(uploaded, nil);
            return;
        }
        NSMutableDictionary *entry = pending[index];
        CKAsset *asset = [entry[@"record"] objectForKey:entry[@"fieldName"]];
        RevenantCKUploadAssetFile(asset.fileURL, [NSURL URLWithString:entry[@"url"]], ^(NSDictionary *singleFile, NSError *uploadError) {
            if (uploadError) {
                completion(nil, uploadError);
                return;
            }
            entry[@"singleFile"] = singleFile;
            uploadItem(index + 1);
        });
    };
    requestZone(0);
}
