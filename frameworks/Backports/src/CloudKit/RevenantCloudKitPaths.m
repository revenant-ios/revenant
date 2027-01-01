#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKSubscription.h"

#import <CommonCrypto/CommonDigest.h>

NSString *RevenantCKDatabaseRoot(CKDatabase *database)
{
    CKDatabaseScope scope = database.databaseScope;
    NSString *root = (scope == CKDatabaseScopePublic) ? @"public"
                     : (scope == CKDatabaseScopeShared) ? @"shared" : @"private";
    CKContainer *container = [[RevenantCKTransport shared].containerForDatabase
                             objectForKey:database];
    return [NSString stringWithFormat:@"database/1/%@/%@/%@", container.containerIdentifier,
            [[RevenantCKTransport shared].environmentForDatabase objectForKey:database]
                ?: RevenantCKDevelopmentEnvironment, root];
}

NSDictionary *RevenantCKRecordIDDocument(CKRecordID *recordID)
{
    NSMutableDictionary *document = [NSMutableDictionary dictionary];
    document[@"recordName"] = recordID.recordName;
    document[@"zoneID"] = RevenantCKZoneIDDocument(recordID.zoneID);
    return document;
}

NSDictionary *RevenantCKZoneIDDocument(CKRecordZoneID *zoneID)
{
    return @{@"zoneName": zoneID.zoneName, @"ownerRecordName": zoneID.ownerName};
}

CKRecordZoneID *RevenantCKZoneIDFromDocument(NSDictionary *json)
{
    if (![json isKindOfClass:[NSDictionary class]]
        || ![json[@"zoneName"] isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *owner = json[@"ownerRecordName"];
    return [[CKRecordZoneID alloc] initWithZoneName:json[@"zoneName"]
                                         ownerName:[owner isKindOfClass:[NSString class]] ? owner : CKOwnerDefaultName];
}

CKRecordID *RevenantCKRecordIDFromDocument(NSDictionary *json)
{
    if (![json isKindOfClass:[NSDictionary class]] || ![json[@"recordName"] isKindOfClass:[NSString class]]) {
        return nil;
    }
    CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(json[@"zoneID"]);
    if (!zoneID) {
        zoneID = [[CKRecordZoneID alloc] initWithZoneName:CKRecordZoneDefaultName ownerName:CKOwnerDefaultName];
    }
    return [[CKRecordID alloc] initWithRecordName:json[@"recordName"] zoneID:zoneID];
}

double RevenantCKMilliseconds(NSDate *date)
{
    return date ? date.timeIntervalSince1970 * 1000.0 : 0;
}

NSString *RevenantCKMD5Hex(NSData *data)
{
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int index = 0; index < CC_MD5_DIGEST_LENGTH; index++) {
        [hex appendFormat:@"%02x", digest[index]];
    }
    return hex;
}

NSDate *RevenantCKDateFromJSON(id json)
{
    if (![json isKindOfClass:[NSNumber class]]) {
        return nil;
    }
    return [NSDate dateWithTimeIntervalSince1970:[json doubleValue] / 1000.0];
}

@interface RevenantCKLocatedCoordinate : CLLocation
- (instancetype)initWithLatitude:(CLLocationDegrees)latitude longitude:(CLLocationDegrees)longitude altitude:(CLLocationDistance)altitude;
@end

@implementation RevenantCKLocatedCoordinate
{
    CLLocationDistance _altitude;
}

- (instancetype)initWithLatitude:(CLLocationDegrees)latitude longitude:(CLLocationDegrees)longitude altitude:(CLLocationDistance)altitude
{
    self = [super initWithLatitude:latitude longitude:longitude];
    if (self) {
        _altitude = altitude;
    }
    return self;
}

- (CLLocationDistance)altitude
{
    return _altitude;
}

@end

static CLLocation *RevenantCKLocationFromJSON(NSDictionary *json)
{
    if (![json isKindOfClass:[NSDictionary class]] || !json[@"latitude"] || !json[@"longitude"]) {
        return nil;
    }
    CLLocationCoordinate2D coordinate = {[(NSNumber *)json[@"latitude"] doubleValue],
                                         [(NSNumber *)json[@"longitude"] doubleValue]};
    CLLocationAccuracy altitude = [json[@"altitude"] isKindOfClass:[NSNumber class]]
        ? [json[@"altitude"] doubleValue] : 0;
    CLLocation *location = [[CLLocation alloc] initWithLatitude:coordinate.latitude longitude:coordinate.longitude];
    if (altitude == 0) {
        return location;
    }
    return [[RevenantCKLocatedCoordinate alloc] initWithLatitude:coordinate.latitude
                                                  longitude:coordinate.longitude
                                                     altitude:altitude];
}

id RevenantCKValueFromJSON(id json, Class *kind)
{
    if (!json || json == NSNull.null) {
        return nil;
    }
    if ([json isKindOfClass:[NSString class]] || [json isKindOfClass:[NSNumber class]]) {
        if (kind) {
            *kind = [json isKindOfClass:[NSString class]] ? [NSString class] : [NSNumber class];
        }
        return json;
    }
    if ([json isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[json count]];
        for (id item in (NSArray *)json) {
            [out addObject:RevenantCKValueFromJSON(item, NULL) ?: NSNull.null];
        }
        if (kind) {
            *kind = [NSArray class];
        }
        return out;
    }
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary *object = json;
    if (object[@"latitude"] && object[@"longitude"]) {
        if (kind) {
            *kind = [CLLocation class];
        }
        return RevenantCKLocationFromJSON(object);
    }
    if (object[@"recordName"]) {
        if (kind) {
            *kind = [CKReference class];
        }
        CKRecordID *recordID = RevenantCKRecordIDFromDocument(object);
        if (!recordID) {
            return nil;
        }
        NSString *action = object[@"action"];
        return [[CKReference alloc] initWithRecordID:recordID
                                                action:[action isEqualToString:@"DELETE_SELF"] ? CKReferenceActionDeleteSelf
                                                                                              : CKReferenceActionNone];
    }
    if (object[@"fileChecksum"] || object[@"size"]) {
        if (kind) {
            *kind = [CKAsset class];
        }
        return nil;
    }
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:object.count];
    for (id key in object) {
        id value = RevenantCKValueFromJSON(object[key], NULL);
        if (value) {
            out[key] = value;
        }
    }
    if (kind) {
        *kind = [NSDictionary class];
    }
    return out;
}

id RevenantCKValueToJSON(id value)
{
    if (!value || value == NSNull.null) {
        return NSNull.null;
    }
    if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]) {
        return value;
    }
    if ([value isKindOfClass:[NSDate class]]) {
        return @(RevenantCKMilliseconds(value));
    }
    if ([value isKindOfClass:[NSData class]]) {
        return [value base64EncodedStringWithOptions:0];
    }
    if ([value isKindOfClass:[CLLocation class]]) {
        return @{@"latitude": @([value coordinate].latitude),
                 @"longitude": @([value coordinate].longitude),
                 @"altitude": @([value altitude])};
    }
    if ([value isKindOfClass:[CKReference class]]) {
        CKReference *reference = value;
        NSMutableDictionary *document = [RevenantCKRecordIDDocument(reference.recordID) mutableCopy];
        document[@"action"] = reference.referenceAction == CKReferenceActionDeleteSelf ? @"DELETE_SELF" : @"NONE";
        return document;
    }
    if ([value isKindOfClass:[CKAsset class]]) {
        NSURL *file = [value fileURL];
        NSDictionary *attributes = file ? [[NSFileManager defaultManager] attributesOfItemAtPath:file.path error:NULL] : nil;
        if (!file || !attributes) {
            return @{@"fileChecksum": @"", @"size": @0, @"wrappingKey": @""};
        }
        return @{@"fileChecksum": RevenantCKMD5Hex([NSData dataWithContentsOfFile:file.path]),
                 @"size": @([attributes fileSize]),
                 @"wrappingKey": @""};
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id item in (NSArray *)value) {
            [out addObject:RevenantCKValueToJSON(item)];
        }
        return out;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dictionary = value;
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (id key in dictionary) {
            out[[key description]] = RevenantCKValueToJSON(dictionary[key]);
        }
        return out;
    }
    return NSNull.null;
}

NSDictionary *RevenantCKFieldsToJSON(NSDictionary *fields)
{
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:fields.count];
    for (id key in fields) {
        out[key] = @{@"value": RevenantCKValueToJSON(fields[key])};
    }
    return out;
}

NSDictionary *RevenantCKFieldsFromJSON(NSDictionary *json)
{
    if (![json isKindOfClass:[NSDictionary class]]) {
        return @{};
    }
    NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:json.count];
    for (id key in json) {
        id field = json[key];
        if ([field isKindOfClass:[NSDictionary class]] && ((NSDictionary *)field)[@"value"]) {
            field = ((NSDictionary *)field)[@"value"];
        }
        id value = RevenantCKValueFromJSON(field, NULL);
        if (value) {
            out[key] = value;
        }
    }
    return out;
}

CKRecordZone *RevenantCKZoneWithDocument(NSDictionary *document)
{
    CKRecordZoneID *zoneID = RevenantCKZoneIDFromDocument(document[@"zoneID"]);
    if (!zoneID) {
        return nil;
    }
    CKRecordZone *zone = [[CKRecordZone alloc] initWithZoneID:zoneID];
    [zone setValue:@([document[@"atomic"] boolValue] ? CKRecordZoneCapabilityAtomic : 0) forKey:@"capabilities"];
    return zone;
}

static NSDictionary *RevenantCKSystemFieldSelector(NSString *key)
{
    static NSDictionary *systemNames;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        systemNames = @{@"recordID": @"recordName",
                        @"creationDate": @"createdTimestamp",
                        @"modificationDate": @"modifiedTimestamp",
                        @"creatorUserRecordID": @"createdUserRecordName",
                        @"lastModifiedUserRecordID": @"modifiedUserRecordName",
                        @"parent": @"parent",
                        @"share": @"share"};
    });
    NSString *name = systemNames[key];
    return name ? @{@"systemFieldName": name} : @{@"fieldName": key};
}

static NSDictionary *RevenantCKFieldValueDocument(id value, NSString *systemName)
{
    if ([value isKindOfClass:[CKRecordID class]] && [systemName isEqualToString:@"recordName"]) {
        return @{@"value": [(CKRecordID *)value recordName]};
    }
    if ([value isKindOfClass:[CKRecordID class]]) {
        value = [[CKReference alloc] initWithRecordID:value action:CKReferenceActionNone];
    }
    if ([value isKindOfClass:[CKReference class]]) {
        return @{@"value": RevenantCKValueToJSON(value), @"type": @"REFERENCE"};
    }
    BOOL plain = [value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]]
        || [value isKindOfClass:[NSDate class]] || [value isKindOfClass:[CLLocation class]]
        || [value isKindOfClass:[NSData class]] || [value isKindOfClass:[NSArray class]];
    return plain ? @{@"value": RevenantCKValueToJSON(value)} : nil;
}

static NSString *RevenantCKComparatorFor(NSPredicateOperatorType operatorType)
{
    switch (operatorType) {
        case NSEqualToPredicateOperatorType: return @"EQUALS";
        case NSNotEqualToPredicateOperatorType: return @"NOT_EQUALS";
        case NSLessThanPredicateOperatorType: return @"LESS_THAN";
        case NSLessThanOrEqualToPredicateOperatorType: return @"LESS_THAN_OR_EQUALS";
        case NSGreaterThanPredicateOperatorType: return @"GREATER_THAN";
        case NSGreaterThanOrEqualToPredicateOperatorType: return @"GREATER_THAN_OR_EQUALS";
        case NSBeginsWithPredicateOperatorType: return @"BEGINS_WITH";
        case NSInPredicateOperatorType: return @"IN";
        default: return nil;
    }
}

static BOOL RevenantCKRefuseQuery(NSError **error, NSString *message)
{
    if (error) {
        *error = RevenantCKError(CKErrorInvalidArguments, message, nil);
    }
    return NO;
}

static BOOL RevenantCKAppendFilters(NSPredicate *predicate, NSMutableArray *filters, NSError **error)
{
    if ([predicate isKindOfClass:[NSCompoundPredicate class]]) {
        NSCompoundPredicate *compound = (NSCompoundPredicate *)predicate;
        if (compound.compoundPredicateType != NSAndPredicateType) {
            return RevenantCKRefuseQuery(error, @"Only AND has a form in a CloudKit query, as the reference's filterBy array");
        }
        for (NSPredicate *sub in compound.subpredicates) {
            if (!RevenantCKAppendFilters(sub, filters, error)) {
                return NO;
            }
        }
        return YES;
    }
    if ([predicate.predicateFormat isEqualToString:@"TRUEPREDICATE"]) {
        return YES;
    }
    if (![predicate isKindOfClass:[NSComparisonPredicate class]]) {
        return RevenantCKRefuseQuery(error, [NSString stringWithFormat:@"A predicate of the kind %@ has no form in a CloudKit query",
                                             NSStringFromClass([predicate class])]);
    }
    NSComparisonPredicate *comparison = (NSComparisonPredicate *)predicate;
    NSString *format = comparison.predicateFormat;
    if (comparison.options != 0 || [format hasPrefix:@"ANY "] || [format hasPrefix:@"ALL "] || [format hasPrefix:@"SOME "]) {
        return RevenantCKRefuseQuery(error, @"A modified or case-insensitive comparison has no form in a CloudKit query");
    }
    if (comparison.leftExpression.expressionType != NSKeyPathExpressionType
        || comparison.rightExpression.expressionType != NSConstantValueExpressionType) {
        return RevenantCKRefuseQuery(error, @"A CloudKit query compares a field with a constant value");
    }
    NSString *comparator = RevenantCKComparatorFor(comparison.predicateOperatorType);
    if (!comparator) {
        return RevenantCKRefuseQuery(error, @"This comparison has no form in the reference's comparator values");
    }
    NSDictionary *selector = RevenantCKSystemFieldSelector(comparison.leftExpression.keyPath);
    NSDictionary *fieldValue = RevenantCKFieldValueDocument(comparison.rightExpression.constantValue, selector[@"systemFieldName"]);
    if (!fieldValue) {
        return RevenantCKRefuseQuery(error, @"A CloudKit query compares against a value of a type the reference does not document");
    }
    NSMutableDictionary *filter = [selector mutableCopy];
    filter[@"comparator"] = comparator;
    filter[@"fieldValue"] = fieldValue;
    [filters addObject:filter];
    return YES;
}

static NSDictionary *RevenantCKSortDocument(NSSortDescriptor *descriptor)
{
    NSMutableDictionary *sort = [RevenantCKSystemFieldSelector(descriptor.key) mutableCopy];
    sort[@"ascending"] = @(descriptor.ascending);
    if ([descriptor isKindOfClass:[CKLocationSortDescriptor class]]) {
        CLLocation *location = ((CKLocationSortDescriptor *)descriptor).relativeLocation;
        sort[@"relativeLocation"] = @{@"value": RevenantCKValueToJSON(location)};
    }
    return sort;
}

NSDictionary *RevenantCKQueryDocument(CKQuery *query, NSString *zoneID, NSArray *desiredKeys,
                                    NSUInteger resultsLimit, NSError **error)
{
    if (!query) {
        RevenantCKRefuseQuery(error, @"No query");
        return nil;
    }
    NSMutableArray *filters = [NSMutableArray array];
    if (!RevenantCKAppendFilters(query.predicate, filters, error)) {
        return nil;
    }
    NSMutableDictionary *inner = [NSMutableDictionary dictionaryWithObject:query.recordType forKey:@"recordType"];
    if (filters.count) {
        inner[@"filterBy"] = filters;
    }
    if (query.sortDescriptors.count) {
        NSMutableArray *sorts = [NSMutableArray array];
        for (NSSortDescriptor *descriptor in query.sortDescriptors) {
            [sorts addObject:RevenantCKSortDocument(descriptor)];
        }
        inner[@"sortBy"] = sorts;
    }
    NSMutableDictionary *document = [NSMutableDictionary dictionaryWithObject:inner forKey:@"query"];
    if (zoneID) {
        document[@"zoneID"] = @{@"zoneName": zoneID, @"ownerRecordName": CKOwnerDefaultName};
    }
    if (desiredKeys.count) {
        document[@"desiredKeys"] = desiredKeys;
    }
    if (resultsLimit) {
        document[@"resultsLimit"] = @(resultsLimit);
    }
    return document;
}

NSData *RevenantCKQueryCursorToken(NSDictionary *body, NSString *continuationMarker)
{
    NSMutableDictionary *token = [NSMutableDictionary dictionaryWithObject:body forKey:@"body"];
    if (continuationMarker.length) {
        token[@"continuationMarker"] = continuationMarker;
    }
    return [NSJSONSerialization dataWithJSONObject:token options:0 error:NULL];
}

NSDictionary *RevenantCKQueryCursorBody(CKQueryCursor *cursor, NSString **continuationMarker)
{
    id token = cursor.serverChangeToken.length ? [NSJSONSerialization JSONObjectWithData:cursor.serverChangeToken options:0 error:NULL] : nil;
    if (![token isKindOfClass:[NSDictionary class]] || ![token[@"body"] isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    if (continuationMarker) {
        *continuationMarker = [token[@"continuationMarker"] isKindOfClass:[NSString class]] ? token[@"continuationMarker"] : nil;
    }
    return token[@"body"];
}
