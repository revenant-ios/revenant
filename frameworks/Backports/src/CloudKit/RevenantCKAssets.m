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

NSArray *RevenantCKAssetTokens(NSArray<CKRecord *> *records, NSError **error)
{
    NSMutableArray *tokens = [NSMutableArray array];
    for (CKRecord *record in records) {
        NSArray *keys = RevenantCKRecordAssetKeys(record, error);
        if (!keys) {
            return nil;
        }
        for (NSString *key in keys) {
            [tokens addObject:@{@"recordName": record.recordID.recordName,
                                @"recordType": record.recordType,
                                @"fieldName": key}];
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
    NSError *tokensError = nil;
    NSArray *tokens = RevenantCKAssetTokens(records, &tokensError);
    if (!tokens) {
        completion(nil, tokensError);
        return;
    }
    if (!tokens.count) {
        completion(@{}, nil);
        return;
    }
    if (!container || !database) {
        completion(nil, RevenantCKError(CKErrorInvalidArguments, @"The assets name no database", nil));
        return;
    }
    CKRecordZoneID *zone = records.firstObject.recordID.zoneID;
    NSDictionary *body = @{@"zoneID": RevenantCKZoneIDDocument(zone), @"tokens": tokens};
    RevenantCKTransport *transport = [RevenantCKTransport shared];
    [transport performContainer:container database:database environment:[transport environmentForContainer:container]
                         method:@"POST" path:@"assets/upload" body:body
                     completion:^(id answer, NSError *error) {
        if (error) {
            completion(nil, error);
            return;
        }
        NSMutableDictionary *uploaded = [NSMutableDictionary dictionary];
        __block void (^step)(NSUInteger index) = ^(NSUInteger index) {
            if (index == tokens.count) {
                step = nil;
                completion(uploaded, nil);
                return;
            }
            NSDictionary *token = tokens[index];
            NSString *url = RevenantCKAssetUploadURL(answer, token[@"recordName"], token[@"fieldName"]);
            if (!url) {
                completion(nil, RevenantCKError(CKErrorInternalError, @"The upload answered no URL for an asset", nil));
                return;
            }
            CKRecord *owner = nil;
            for (CKRecord *record in records) {
                if ([record.recordID.recordName isEqualToString:token[@"recordName"]]) {
                    owner = record;
                }
            }
            CKAsset *asset = [owner objectForKey:token[@"fieldName"]];
            RevenantCKUploadAssetFile(asset.fileURL, [NSURL URLWithString:url], ^(NSDictionary *singleFile, NSError *uploadError) {
                if (uploadError) {
                    completion(nil, uploadError);
                    return;
                }
                NSMutableDictionary *byField = uploaded[token[@"recordName"]] ?: [NSMutableDictionary dictionary];
                byField[token[@"fieldName"]] = singleFile;
                uploaded[token[@"recordName"]] = byField;
                step(index + 1);
            });
        };
        step(0);
    }];
}
