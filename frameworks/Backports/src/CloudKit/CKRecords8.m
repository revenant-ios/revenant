#import "RevenantCloudKit.h"
#import "RevenantCKConstants.h"
#import "RevenantCKRecordPrivate.h"

static NSString *const RevenantCKExceptionName = @"CKException";
static NSString *const RevenantCKInvalidArgumentName = @"NSInvalidArgumentException";

static void RevenantCKRefuse(NSString *name, NSString *reason)
{
    [[NSException exceptionWithName:name reason:reason userInfo:nil] raise];
}

static void RevenantCKFieldKeyIsValid(id key)
{
    if (!key) {
        RevenantCKRefuse(RevenantCKInvalidArgumentName, @"recordKey can not be nil");
    }
    if (![key isKindOfClass:[NSString class]]) {
        RevenantCKRefuse(RevenantCKInvalidArgumentName, [NSString stringWithFormat:@"recordKey (%@) contains invalid characters", key]);
    }
    NSString *name = key;
    if (name.length == 0) {
        RevenantCKRefuse(RevenantCKInvalidArgumentName, @"recordKey can not be empty");
    }
    static NSCharacterSet *first = nil;
    static NSCharacterSet *rest = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *letters = [NSMutableCharacterSet characterSetWithCharactersInString:
                                           @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_"];
        first = [letters copy];
        [letters addCharactersInString:@"0123456789$"];
        rest = [letters copy];
    });
    if (![first characterIsMember:[name characterAtIndex:0]]) {
        RevenantCKRefuse(RevenantCKInvalidArgumentName,
                       [NSString stringWithFormat:@"recordKey (%@) contains invalid characters", name]);
    }
    for (NSUInteger at = 1; at < name.length; at++) {
        if (![rest characterIsMember:[name characterAtIndex:at]]) {
            RevenantCKRefuse(RevenantCKInvalidArgumentName,
                           [NSString stringWithFormat:@"recordKey (%@) contains invalid characters", name]);
        }
    }
}

static BOOL RevenantCKConformsToRecordValue(id value)
{
    return [value conformsToProtocol:@protocol(CKRecordValue)];
}

static void RevenantCKCheckRecordValue(id value, NSString *store)
{
    if (!value) {
        return;
    }
    if (![value isKindOfClass:[NSArray class]]) {
        if (!RevenantCKConformsToRecordValue(value)) {
            RevenantCKRefuse(RevenantCKInvalidArgumentName,
                           [NSString stringWithFormat:@"Objects of class %@ cannot be set on %@", NSStringFromClass([value class]), store]);
        }
        return;
    }
    Class first = nil;
    for (id member in (NSArray *)value) {
        if (!first) {
            first = [member class];
        }
        if ([member class] != first) {
            RevenantCKRefuse(RevenantCKExceptionName,
                           [NSString stringWithFormat:@"Array members can't be mixed class: %@ (%@ != %@)", value,
                            NSStringFromClass([member class]), NSStringFromClass(first)]);
        }
        if ([member isKindOfClass:[NSArray class]]) {
            RevenantCKRefuse(RevenantCKExceptionName,
                           [NSString stringWithFormat:@"Nested arrays are not allowed as CKRecord value: %@", value]);
        }
        if (![member isKindOfClass:[NSNull class]] && !RevenantCKConformsToRecordValue(member)) {
            RevenantCKRefuse(RevenantCKExceptionName,
                           [NSString stringWithFormat:@"Array members must conform to CKRecordValue: %@ (%@)", value,
                            NSStringFromClass([member class])]);
        }
    }
}

#pragma mark - CKRecordZoneID

@implementation CKRecordZoneID {
    NSString *_zoneName;
    NSString *_ownerName;
}
@synthesize zoneName = _zoneName;
@synthesize ownerName = _ownerName;

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKInvalidArgumentName,
                   @"You must call -[CKRecordZoneID initWithZoneName:ownerName:]");
    return nil;
}

- (instancetype)initWithZoneName:(NSString *)zoneName ownerName:(NSString *)ownerName
{
    if (!zoneName) {
        RevenantCKRefuse(RevenantCKExceptionName, @"zoneName can not be nil");
    }
    if (!ownerName) {
        RevenantCKRefuse(RevenantCKExceptionName, @"ownerName can not be nil");
    }
    self = [super init];
    if (self) {
        _zoneName = [zoneName copy];
        _ownerName = [ownerName copy];
    }
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSString *zoneName = [coder decodeObjectOfClass:[NSString class] forKey:@"zoneName"];
    NSString *ownerName = [coder decodeObjectOfClass:[NSString class] forKey:@"ownerName"];
    return [self initWithZoneName:zoneName ownerName:ownerName];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_zoneName forKey:@"zoneName"];
    [coder encodeObject:_ownerName forKey:@"ownerName"];
}

- (id)copyWithZone:(NSZone *)zone { return self; }

- (BOOL)isEqual:(id)other
{
    if (self == other) { return YES; }
    if (![other isKindOfClass:[CKRecordZoneID class]]) { return NO; }
    CKRecordZoneID *that = other;
    return [_zoneName isEqualToString:that->_zoneName] && [_ownerName isEqualToString:that->_ownerName];
}

- (NSUInteger)hash { return _zoneName.hash ^ _ownerName.hash; }

- (NSString *)description
{
    return [NSString stringWithFormat:@"<CKRecordZoneID: %p; zoneName=%@, ownerName=%@>", self, _zoneName, _ownerName];
}


+ (instancetype)new
{
    [NSException raise:NSInvalidArgumentException
                format:@"You must call -[CKRecordZoneID initWithZoneName:ownerName:]", nil];
    return nil;
}

@end

#pragma mark - CKRecordID

@implementation CKRecordID {
    NSString *_recordName;
    CKRecordZoneID *_zoneID;
}
@synthesize recordName = _recordName;
@synthesize zoneID = _zoneID;

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKInvalidArgumentName,
                   @"You must call -[CKRecordID initWithRecordName:] or -[CKRecordID initWithRecordName:zoneID:]");
    return nil;
}

- (instancetype)initWithRecordName:(NSString *)recordName
{
    return [self initWithRecordName:recordName
                             zoneID:[[CKRecordZoneID alloc] initWithZoneName:CKRecordZoneDefaultName
                                                                  ownerName:CKOwnerDefaultName]];
}

- (instancetype)initWithRecordName:(NSString *)recordName zoneID:(CKRecordZoneID *)zoneID
{
    if (!recordName) {
        RevenantCKRefuse(RevenantCKExceptionName, @"recordName can not be nil");
    }
    if (recordName.length == 0) {
        RevenantCKRefuse(RevenantCKExceptionName, @"recordName can not be empty");
    }
    if (!zoneID) {
        RevenantCKRefuse(RevenantCKExceptionName, @"zoneID can not be nil");
    }
    self = [super init];
    if (self) {
        _recordName = [recordName copy];
        _zoneID = [zoneID copy];
    }
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"recordName"];
    CKRecordZoneID *zone = [coder decodeObjectOfClass:[CKRecordZoneID class] forKey:@"zoneID"];
    return [self initWithRecordName:name zoneID:zone];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_recordName forKey:@"recordName"];
    [coder encodeObject:_zoneID forKey:@"zoneID"];
}

- (id)copyWithZone:(NSZone *)zone { return self; }

- (BOOL)isEqual:(id)other
{
    if (self == other) { return YES; }
    if (![other isKindOfClass:[CKRecordID class]]) { return NO; }
    return [_recordName isEqualToString:((CKRecordID *)other)->_recordName]
        && [_zoneID isEqual:((CKRecordID *)other)->_zoneID];
}

- (NSUInteger)hash { return _recordName.hash ^ _zoneID.hash; }

- (NSString *)description
{
    return [NSString stringWithFormat:@"<CKRecordID: %p; recordName=%@, zoneID=%@:%@>", self, _recordName,
            _zoneID.zoneName, _zoneID.ownerName];
}


+ (instancetype)new
{
    [NSException raise:NSInvalidArgumentException
                format:@"You must call -[CKRecordID initWithRecordName:] or -[CKRecordID initWithRecordName:zoneID:]", nil];
    return nil;
}

@end

#pragma mark - CKServerChangeToken

@implementation CKServerChangeToken
{
    NSData *_token;
}

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKExceptionName, @"You can't call init on CKServerChangeToken");
    return nil;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSData *token = [coder decodeObjectOfClass:[NSData class] forKey:@"data"];
    self = [super init];
    if (self) {
        _token = [token copy];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_token forKey:@"data"];
}

- (id)copyWithZone:(NSZone *)zone { return self; }

- (NSString *)description { return @"<CKServerChangeToken>"; }


+ (instancetype)new
{
    [NSException raise:@"CKException" format:@"You can't call init on CKServerChangeToken", nil];
    return nil;
}
+ (instancetype)tokenWithData:(NSData *)data
{
    CKServerChangeToken *token = [[self alloc] initWithData:data];
    return token;
}
- (instancetype)initWithData:(NSData *)data
{
    self = [super init];
    if (self) {
        _token = [data copy];
    }
    return self;
}
- (NSData *)data
{
    return _token;
}
- (BOOL)isEqual:(id)other
{
    if (other == self) {
        return YES;
    }
    if (![other isKindOfClass:[CKServerChangeToken class]]) {
        return NO;
    }
    return [_token isEqualToData:((CKServerChangeToken *)other)->_token];
}
- (NSUInteger)hash
{
    return _token.hash;
}

@end

#pragma mark - CKReference

@implementation CKReference {
    CKRecordID *_recordID;
    CKReferenceAction _referenceAction;
}
@synthesize recordID = _recordID;
@synthesize referenceAction = _referenceAction;

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKInvalidArgumentName,
                   @"You must call -[CKReference initWithRecordID:] or -[CKReference initWithRecord:] or -[CKReference initWithAsset:]");
    return nil;
}

- (instancetype)initWithRecordID:(CKRecordID *)recordID action:(CKReferenceAction)action
{
    if (!recordID) {
        RevenantCKRefuse(RevenantCKExceptionName, @"recordID can not be nil");
    }
    self = [super init];
    if (self) {
        _recordID = [recordID copy];
        _referenceAction = action;
    }
    return self;
}

- (instancetype)initWithRecord:(CKRecord *)record action:(CKReferenceAction)action
{
    if (!record) {
        RevenantCKRefuse(RevenantCKExceptionName, @"record can not be nil");
    }
    return [self initWithRecordID:record.recordID action:action];
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    CKRecordID *recordID = [coder decodeObjectOfClass:[CKRecordID class] forKey:@"recordID"];
    NSNumber *action = [coder decodeObjectOfClass:[NSNumber class] forKey:@"referenceAction"];
    return [self initWithRecordID:recordID action:(CKReferenceAction)action.unsignedIntegerValue];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_recordID forKey:@"recordID"];
    [coder encodeObject:@(_referenceAction) forKey:@"referenceAction"];
}

- (id)copyWithZone:(NSZone *)zone { return self; }

- (BOOL)isEqual:(id)other
{
    if (self == other) { return YES; }
    if (![other isKindOfClass:[CKReference class]]) { return NO; }
    CKReference *that = other;
    return [_recordID isEqual:that->_recordID] && _referenceAction == that->_referenceAction;
}

- (NSUInteger)hash { return _recordID.hash ^ (NSUInteger)_referenceAction; }

- (NSString *)description
{
    return [NSString stringWithFormat:@"<CKReference: %p; recordID=%@>", self, _recordID];
}


+ (instancetype)new
{
    [NSException raise:NSInvalidArgumentException
                format:@"You must call -[CKReference initWithRecordID:] or -[CKReference initWithRecord:] or -[CKReference initWithAsset:]", nil];
    return nil;
}

@end

#pragma mark - CKAsset

@interface CKAsset () <NSSecureCoding>
@end

@implementation CKAsset {
    NSURL *_fileURL;
    NSString *_uuid;
    NSDictionary *_serverDocument;
}
@synthesize fileURL = _fileURL;

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKInvalidArgumentName,
                   @"You must call -[CKAsset initWithFileURL:] or -[CKAsset initWithData:]");
    return nil;
}

- (instancetype)initWithFileURL:(NSURL *)fileURL
{
    if (!fileURL) {
        RevenantCKRefuse(RevenantCKInvalidArgumentName, @"Null fileURL");
    }
    self = [super init];
    if (self) {
        _fileURL = [fileURL copy];
        _uuid = [[NSUUID UUID] UUIDString];
    }
    return self;
}

- (instancetype)initRevenantWithServerDocument:(NSDictionary *)document
{
    self = [super init];
    if (self) {
        _serverDocument = [document copy];
        _uuid = [[NSUUID UUID] UUIDString];
    }
    return self;
}

NSDictionary *RevenantCKAssetServerDocument(id value)
{
    return [value isKindOfClass:[CKAsset class]] ? ((CKAsset *)value)->_serverDocument : nil;
}

void RevenantCKAssetSetFileURL(CKAsset *asset, NSURL *fileURL)
{
    asset->_fileURL = [fileURL copy];
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    NSURL *url = [coder decodeObjectOfClass:[NSURL class] forKey:@"fileURL"];
    self = [self initWithFileURL:url];
    if (self) {
        NSString *uuid = [coder decodeObjectOfClass:[NSString class] forKey:@"uuid"];
        if (uuid) {
            _uuid = [uuid copy];
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_fileURL forKey:@"fileURL"];
    [coder encodeObject:_uuid forKey:@"uuid"];
}

- (NSString *)description { return [NSString stringWithFormat:@"<CKAsset: %p; path=%@, UUID=%@>", self, _fileURL.path, _uuid]; }


+ (instancetype)new
{
    [NSException raise:NSInvalidArgumentException
                format:@"You must call -[CKAsset initWithFileURL:] or -[CKAsset initWithData:]", nil];
    return nil;
}

@end

#pragma mark - CKRecordZone

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 260000
typedef NS_ENUM(NSInteger, CKRecordZoneEncryptionScope) {
    CKRecordZoneEncryptionScopePerRecord = 0,
    CKRecordZoneEncryptionScopePerZone = 1,
};
#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 260000
@interface CKRecordZone ()
@property (nonatomic, readonly, assign) CKRecordZoneEncryptionScope encryptionScope;
@end
#endif

@implementation CKRecordZone {
    CKRecordZoneID *_zoneID;
    CKRecordZoneCapabilities _capabilities;
    CKRecordZoneEncryptionScope _encryptionScope;
    id _share;
}
@synthesize zoneID = _zoneID;
@synthesize capabilities = _capabilities;
@synthesize encryptionScope = _encryptionScope;
@synthesize share = _share;
+ (CKRecordZone *)defaultRecordZone
{
    static CKRecordZone *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[CKRecordZone alloc] initWithZoneID:[[CKRecordZoneID alloc] initWithZoneName:CKRecordZoneDefaultName
                                                                                        ownerName:CKOwnerDefaultName]];
    });
    return shared;
}

- (instancetype)init
{
    return [super init];
}

- (instancetype)initWithZoneName:(NSString *)zoneName
{
    return [self initWithZoneID:[[CKRecordZoneID alloc] initWithZoneName:zoneName
                                                                  ownerName:CKOwnerDefaultName]];
}

- (instancetype)initWithZoneID:(CKRecordZoneID *)zoneID
{
    if (!zoneID) {
        RevenantCKRefuse(RevenantCKExceptionName, @"zoneID can not be nil");
    }
    self = [super init];
    if (self) {
        _zoneID = [zoneID copy];
    }
    return self;
}

+ (BOOL)supportsSecureCoding { return YES; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    CKRecordZoneID *zone = [coder decodeObjectOfClass:[CKRecordZoneID class] forKey:@"zoneID"];
    self = [self initWithZoneID:zone];
    if (self) {
        _capabilities = [[coder decodeObjectOfClass:[NSNumber class] forKey:@"capabilities"] unsignedIntegerValue];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_zoneID forKey:@"zoneID"];
    [coder encodeObject:@(_capabilities) forKey:@"capabilities"];
}

static NSString *RevenantCapabilitiesText(NSUInteger capabilities)
{
    if (capabilities == 0) {
        return @"(none)";
    }
    NSMutableArray *names = [NSMutableArray array];
    if (capabilities & CKRecordZoneCapabilityFetchChanges)   { [names addObject:@"fetchChanges"]; }
    if (capabilities & CKRecordZoneCapabilityAtomic)         { [names addObject:@"atomic"]; }
    if (capabilities & CKRecordZoneCapabilitySharing)        { [names addObject:@"sharing"]; }
    if (capabilities & CKRecordZoneCapabilityZoneWideSharing) { [names addObject:@"zoneWideSharing"]; }
    return [NSString stringWithFormat:@"(%@)", [names componentsJoinedByString:@", "]];
}

static NSString *RevenantZoneText(CKRecordZoneID *zone)
{
    return zone ? [NSString stringWithFormat:@"%@:%@", zone.zoneName, zone.ownerName] : @"<null>";
}

- (id)copyWithZone:(NSZone *)zone
{
    CKRecordZone *copy = [[[self class] allocWithZone:zone] init];
    copy->_zoneID = [_zoneID copy];
    copy->_capabilities = _capabilities;
    return copy;
}

- (NSString *)description
{
    NSString *scopeText = _encryptionScope == CKRecordZoneEncryptionScopePerZone ? @"per-zone"
                                                                              : @"per-record";
    return [NSString stringWithFormat:@"<CKRecordZone: %p; zoneID=%@, capabilities=%@,"
                                      " encryptionScope=%@, share=%@>",
                                      self, RevenantZoneText(_zoneID), RevenantCapabilitiesText(_capabilities),
                                      scopeText, _share ? [_share description] : @"<null>"];
}

+ (instancetype)new
{
    return [[self alloc] init];
}

- (BOOL)isEqual:(id)other
{
    return self == other;
}

- (NSUInteger)hash
{
    return (NSUInteger)(__bridge void *)self;
}
@end

#pragma mark - CKRecord

@interface CKRecord (RevenantValueStore)
- (id)revenant_valueForKey:(NSString *)key encrypted:(BOOL)encrypted;
- (void)revenant_setValue:(id)object forKey:(NSString *)key encrypted:(BOOL)encrypted;
- (NSArray *)revenant_encryptedKeys;
- (NSArray *)revenant_changedEncryptedKeys;
- (void)revenant_setServerValue:(id)value forKey:(NSString *)key;
@end

@interface RevenantCKEncryptedValueStore : NSObject <CKRecordKeyValueSetting>
@property (nonatomic, weak) CKRecord *record;
@end

@implementation RevenantCKEncryptedValueStore

@synthesize record = _record;

- (id)objectForKey:(NSString *)key
{
    return [_record revenant_valueForKey:key encrypted:YES];
}

- (void)setObject:(id)object forKey:(NSString *)key
{
    [_record revenant_setValue:object forKey:key encrypted:YES];
}

- (id)objectForKeyedSubscript:(NSString *)key
{
    return [self objectForKey:key];
}

- (void)setObject:(id)object forKeyedSubscript:(NSString *)key
{
    [self setObject:object forKey:key];
}

- (NSArray *)allKeys
{
    return [_record revenant_encryptedKeys];
}

- (NSArray *)changedKeys
{
    return [_record revenant_changedEncryptedKeys];
}

@end

@interface CKRecord () <CKRecordKeyValueSetting>
@end

@implementation CKRecord
- (NSString *)recordType { return _recordType; }
- (void)setRecordType:(NSString *)recordType { _recordType = [recordType copy]; }
- (CKRecordID *)recordID { return _recordID; }
- (void)setRecordID:(CKRecordID *)recordID { _recordID = [recordID copy]; }
- (NSString *)recordChangeTag { return _recordChangeTag; }
- (void)setRecordChangeTag:(NSString *)tag { _recordChangeTag = [tag copy]; }
- (CKRecordID *)creatorUserRecordID { return _creatorUserRecordID; }
- (void)setCreatorUserRecordID:(CKRecordID *)id { _creatorUserRecordID = [id copy]; }
- (NSDate *)creationDate { return _creationDate; }
- (void)setCreationDate:(NSDate *)date { _creationDate = [date copy]; }
- (CKRecordID *)lastModifiedUserRecordID { return _lastModifiedUserRecordID; }
- (void)setLastModifiedUserRecordID:(CKRecordID *)id { _lastModifiedUserRecordID = [id copy]; }
- (NSDate *)modificationDate { return _modificationDate; }
- (void)setModificationDate:(NSDate *)date { _modificationDate = [date copy]; }

- (instancetype)init
{
    RevenantCKRefuse(RevenantCKInvalidArgumentName, @"You must call -[CKRecord initWithRecordType:]");
    return nil;
}

- (instancetype)initWithRecordType:(NSString *)recordType
{
    return [self initWithRecordType:recordType
                            recordID:[[CKRecordID alloc] initWithRecordName:[[NSUUID UUID] UUIDString]]];
}

- (instancetype)initWithRecordType:(NSString *)recordType recordID:(CKRecordID *)recordID
{
    if (!recordType) {
        RevenantCKRefuse(RevenantCKExceptionName, @"recordType can not be nil");
    }
    if (!recordID) {
        RevenantCKRefuse(RevenantCKExceptionName, @"recordID.recordName can not be nil");
    }
    self = [super init];
    if (self) {
        _recordType = [recordType copy];
        _recordID = [recordID copy];
        _fields = [NSMutableDictionary dictionary];
        _encryptedFields = [NSMutableDictionary dictionary];
        _changedKeys = [NSMutableArray array];
        _changedEncryptedKeys = [NSMutableArray array];
    }
    return self;
}

- (instancetype)initWithRecordType:(NSString *)recordType zoneID:(CKRecordZoneID *)zoneID
{
    if (!zoneID) {
        RevenantCKRefuse(RevenantCKExceptionName, @"zoneID can not be nil");
    }
    return [self initWithRecordType:recordType
                            recordID:[[CKRecordID alloc] initWithRecordName:[[NSUUID UUID] UUIDString]
                                                                    zoneID:zoneID]];
}

#pragma mark The fields

- (id)objectForKey:(NSString *)key
{
    return [self revenant_valueForKey:key encrypted:NO];
}

- (void)setObject:(id)object forKey:(NSString *)key
{
    [self revenant_setValue:object forKey:key encrypted:NO];
}

- (id)revenant_valueForKey:(NSString *)key encrypted:(BOOL)encrypted
{
    if (![key isKindOfClass:[NSString class]]) {
        return nil;
    }
    return encrypted ? _encryptedFields[key] : _fields[key];
}

- (void)revenant_setValue:(id)object forKey:(NSString *)key encrypted:(BOOL)encrypted
{
    RevenantCKFieldKeyIsValid(key);
    RevenantCKCheckRecordValue(object, encrypted ? @"CKEncryptedRecordValueStore" : @"CKRecordValueStore");
    if (![_changedKeys containsObject:key]) {
        [_changedKeys addObject:key];
    }
    NSMutableDictionary *fields = encrypted ? _encryptedFields : _fields;
    if (encrypted && ![_changedEncryptedKeys containsObject:key]) {
        [_changedEncryptedKeys addObject:key];
    }
    if (object) {
        fields[key] = object;
    } else {
        [fields removeObjectForKey:key];
    }
}

- (NSArray *)revenant_encryptedKeys
{
    return _encryptedFields.allKeys;
}

- (NSArray *)revenant_changedEncryptedKeys
{
    return [_changedEncryptedKeys copy];
}

- (void)revenant_setServerValue:(id)value forKey:(NSString *)key
{
    if (value) {
        _fields[key] = value;
    } else {
        [_fields removeObjectForKey:key];
    }
}

- (id)objectForKeyedSubscript:(NSString *)key { return [self objectForKey:key]; }
- (void)setObject:(id)object forKeyedSubscript:(NSString *)key { [self setObject:object forKey:key]; }

- (NSArray *)allKeys
{
    NSMutableSet *keys = [NSMutableSet setWithArray:_fields.allKeys];
    [keys addObjectsFromArray:_encryptedFields.allKeys];
    return keys.allObjects;
}

- (NSArray *)changedKeys { return [_changedKeys copy]; }

- (NSArray *)allTokens { return nil; }

#pragma mark The copy and the archive

- (id)copyWithZone:(NSZone *)zone
{
    CKRecord *copy = [[[self class] allocWithZone:zone] initWithRecordType:_recordType recordID:_recordID];
    [copy->_fields addEntriesFromDictionary:_fields];
    [copy->_encryptedFields addEntriesFromDictionary:_encryptedFields];
    [copy->_changedKeys addObjectsFromArray:_changedKeys];
    [copy->_changedEncryptedKeys addObjectsFromArray:_changedEncryptedKeys];
    copy->_recordChangeTag = [_recordChangeTag copy];
    copy->_creatorUserRecordID = [_creatorUserRecordID copy];
    copy->_creationDate = [_creationDate copy];
    copy->_lastModifiedUserRecordID = [_lastModifiedUserRecordID copy];
    copy->_modificationDate = [_modificationDate copy];
    RevenantCKRecordSetParent(copy, self.parent);
    RevenantCKRecordSetShare(copy, self.share);
    return copy;
}

+ (BOOL)supportsSecureCoding { return YES; }

static NSSet *RevenantCKArchivedValueClasses(void)
{
    return [NSSet setWithObjects:[NSDictionary class], [NSArray class], [NSString class], [NSNumber class], [NSNull class],
            [NSDate class], [NSData class], [CKReference class], [CKAsset class], [CLLocation class], nil];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        _recordType = [coder decodeObjectOfClass:[NSString class] forKey:@"recordType"];
        _recordID = [coder decodeObjectOfClass:[CKRecordID class] forKey:@"recordID"];
        _recordChangeTag = [coder decodeObjectOfClass:[NSString class] forKey:@"recordChangeTag"];
        _creatorUserRecordID = [coder decodeObjectOfClass:[CKRecordID class] forKey:@"creatorUserRecordID"];
        _creationDate = [coder decodeObjectOfClass:[NSDate class] forKey:@"creationDate"];
        _lastModifiedUserRecordID = [coder decodeObjectOfClass:[CKRecordID class] forKey:@"lastModifiedUserRecordID"];
        _modificationDate = [coder decodeObjectOfClass:[NSDate class] forKey:@"modificationDate"];
        RevenantCKRecordSetParent(self, [coder decodeObjectOfClass:[CKReference class] forKey:@"parent"]);
        RevenantCKRecordSetShare(self, [coder decodeObjectOfClass:[CKReference class] forKey:@"share"]);
        NSDictionary *fields = [coder decodeObjectOfClasses:RevenantCKArchivedValueClasses() forKey:@"fields"];
        _fields = fields ? [fields mutableCopy] : [NSMutableDictionary dictionary];
        NSDictionary *encrypted = [coder decodeObjectOfClasses:RevenantCKArchivedValueClasses() forKey:@"encryptedFields"];
        _encryptedFields = encrypted ? [encrypted mutableCopy] : [NSMutableDictionary dictionary];
        NSArray *changed = [coder decodeObjectOfClasses:
                            [NSSet setWithObjects:[NSArray class], [NSString class], nil] forKey:@"changedKeys"];
        _changedKeys = changed ? [changed mutableCopy] : [NSMutableArray array];
        NSArray *changedEncrypted = [coder decodeObjectOfClasses:
                                     [NSSet setWithObjects:[NSArray class], [NSString class], nil] forKey:@"changedEncryptedKeys"];
        _changedEncryptedKeys = changedEncrypted ? [changedEncrypted mutableCopy] : [NSMutableArray array];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [self encodeSystemFieldsWithCoder:coder];
    [coder encodeObject:[_fields copy] forKey:@"fields"];
    [coder encodeObject:[_encryptedFields copy] forKey:@"encryptedFields"];
    [coder encodeObject:[_changedKeys copy] forKey:@"changedKeys"];
    [coder encodeObject:[_changedEncryptedKeys copy] forKey:@"changedEncryptedKeys"];
}

- (void)encodeSystemFieldsWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_recordType forKey:@"recordType"];
    [coder encodeObject:_recordID forKey:@"recordID"];
    [coder encodeObject:_recordChangeTag forKey:@"recordChangeTag"];
    [coder encodeObject:_creatorUserRecordID forKey:@"creatorUserRecordID"];
    [coder encodeObject:_creationDate forKey:@"creationDate"];
    [coder encodeObject:_lastModifiedUserRecordID forKey:@"lastModifiedUserRecordID"];
    [coder encodeObject:_modificationDate forKey:@"modificationDate"];
    [coder encodeObject:self.parent forKey:@"parent"];
    [coder encodeObject:self.share forKey:@"share"];
}

- (NSString *)description
{
    return [NSString stringWithFormat:@"<CKRecord: %p; recordType=%@, recordID=%@:(%@:%@)>", self, _recordType,
            _recordID.recordName, _recordID.zoneID.zoneName, _recordID.zoneID.ownerName];
}

@dynamic parent, share;

- (void)setParentReferenceFromRecordID:(CKRecordID *)parentRecordID
{
    RevenantCKRecordSetParentReferenceFromRecordID(self, parentRecordID);
}

- (void)setParentReferenceFromRecord:(CKRecord *)parentRecord
{
    RevenantCKRecordSetParentReferenceFromRecord(self, parentRecord);
}
- (id<CKRecordKeyValueSetting>)encryptedValues
{
    if (!_encryptedValues) {
        RevenantCKEncryptedValueStore *store = [[RevenantCKEncryptedValueStore alloc] init];
        store.record = self;
        _encryptedValues = store;
    }
    return _encryptedValues;
}
+ (instancetype)new
{
    [NSException raise:NSInvalidArgumentException format:@"You must call -[CKRecord initWithRecordType:]", nil];
    return nil;
}

@end

NSArray *RevenantCKRecordEncryptedKeys(CKRecord *record)
{
    return [record revenant_encryptedKeys];
}

void RevenantCKRecordSetServerValue(CKRecord *record, id value, NSString *key)
{
    [record revenant_setServerValue:value forKey:key];
}
