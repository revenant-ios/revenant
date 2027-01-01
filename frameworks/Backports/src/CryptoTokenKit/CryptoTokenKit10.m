#if defined(REVENANT_HOST_BUILD)
#define TKTLVRecord RevenantTKTLVRecord
#define TKBERTLVRecord RevenantTKBERTLVRecord
#define TKSimpleTLVRecord RevenantTKSimpleTLVRecord
#define TKCompactTLVRecord RevenantTKCompactTLVRecord
#define TKSmartCardATR RevenantTKSmartCardATR
#define TKSmartCardATRInterfaceGroup RevenantTKSmartCardATRInterfaceGroup
#endif

#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <CryptoTokenKit/CryptoTokenKit.h>

@interface TKTLVRecord ()
@property (nonatomic, readwrite) TKTLVTag tag;
@property (nonatomic, readwrite, copy) NSData *value;
@property (nonatomic, readwrite, copy) NSData *data;
- (instancetype)initRevenant;
@end

@implementation TKTLVRecord

@synthesize tag = _tag;
@synthesize value = _value;
@synthesize data = _data;

- (instancetype)initRevenant
{
    return [super init];
}

+ (instancetype)revenantAlloc
{
    return [self alloc];
}

+ (nullable instancetype)recordFromData:(NSData *)data
{
    [NSException raise:NSInternalInconsistencyException format:@"+[TKTLVRecord parseFromDataSource:] must not be called"];
    return nil;
}

+ (nullable NSArray<TKTLVRecord *> *)sequenceOfRecordsFromData:(NSData *)data
{
    [NSException raise:NSInternalInconsistencyException format:@"+[TKTLVRecord parseFromDataSource:nestingLevel:] must not be called"];
    return nil;
}

@end

static BOOL RevenantReadBERTag(const uint8_t *bytes, NSUInteger count, NSUInteger *position, TKTLVTag *tag)
{
    if (*position >= count)
        return NO;
    uint8_t first = bytes[(*position)++];
    TKTLVTag value = first;
    if ((first & 0x1F) == 0x1F) {
        for (;;) {
            if (*position >= count)
                return NO;
            uint8_t next = bytes[(*position)++];
            value = (value << 8) | next;
            if (!(next & 0x80))
                break;
        }
    }
    *tag = value;
    return YES;
}

static BOOL RevenantReadBERLength(const uint8_t *bytes, NSUInteger count, NSUInteger *position, NSUInteger *length)
{
    if (*position >= count)
        return NO;
    uint8_t first = bytes[(*position)++];
    if (first < 0x80) {
        *length = first;
        return YES;
    }
    NSUInteger octets = first & 0x7F;
    if (first == 0x80 || octets > 2 || *position + octets > count)
        return NO;
    NSUInteger value = 0;
    for (NSUInteger index = 0; index < octets; index++)
        value = (value << 8) | bytes[(*position)++];
    if (octets == 2 && value < 0x100)
        return NO;
    *length = value;
    return YES;
}

static NSData *RevenantEncodeBERLength(NSUInteger length)
{
    NSMutableData *data = [NSMutableData data];
    if (length < 0x80) {
        uint8_t byte = (uint8_t)length;
        [data appendBytes:&byte length:1];
        return data;
    }
    uint8_t octets[sizeof(NSUInteger)];
    NSUInteger count = 0;
    for (NSUInteger rest = length; rest; rest >>= 8)
        octets[count++] = (uint8_t)(rest & 0xFF);
    uint8_t header = (uint8_t)(0x80 | count);
    [data appendBytes:&header length:1];
    for (NSUInteger index = count; index > 0; index--)
        [data appendBytes:&octets[index - 1] length:1];
    return data;
}

static NSData *RevenantEncodeBERTag(TKTLVTag tag)
{
    uint8_t octets[sizeof(TKTLVTag)];
    NSUInteger count = 0;
    TKTLVTag rest = tag;
    do {
        octets[count++] = (uint8_t)(rest & 0xFF);
        rest >>= 8;
    } while (rest);
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger index = count; index > 0; index--)
        [data appendBytes:&octets[index - 1] length:1];
    return data;
}

@interface TKBERTLVRecord ()
- (instancetype)initRevenantWithTag:(TKTLVTag)tag value:(NSData *)value data:(NSData *)data;
@end

@implementation TKBERTLVRecord

- (instancetype)initRevenantWithTag:(TKTLVTag)tag value:(NSData *)value data:(NSData *)data
{
    if ((self = [self initRevenant])) {
        self.tag = tag;
        self.value = value;
        self.data = data;
    }
    return self;
}

+ (NSData *)dataForTag:(TKTLVTag)tag
{
    return RevenantEncodeBERTag(tag);
}

- (instancetype)initWithTag:(TKTLVTag)tag value:(NSData *)value
{
    NSMutableData *data = [NSMutableData dataWithData:RevenantEncodeBERTag(tag)];
    [data appendData:RevenantEncodeBERLength(value.length)];
    [data appendData:value];
    return [self initRevenantWithTag:tag value:[value copy] data:data];
}

- (instancetype)initWithTag:(TKTLVTag)tag records:(NSArray<TKTLVRecord *> *)records
{
    NSMutableData *value = [NSMutableData data];
    for (TKTLVRecord *record in records)
        [value appendData:record.data];
    return [self initWithTag:tag value:value];
}

+ (nullable instancetype)recordFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    NSUInteger position = 0;
    TKTLVTag tag = 0;
    NSUInteger length = 0;
    if (!RevenantReadBERTag(bytes, count, &position, &tag) || !RevenantReadBERLength(bytes, count, &position, &length))
        return nil;
    if (position + length > count)
        return nil;
    NSUInteger end = position + length;
    for (NSUInteger index = end; index < count; index++) {
        if (bytes[index] != 0)
            return nil;
    }
    TKBERTLVRecord *record = [[self revenantAlloc] initRevenantWithTag:tag value:[NSData dataWithBytes:bytes + position length:length]
                                                                  data:[NSData dataWithBytes:bytes length:end]];
    return record;
}

+ (nullable NSArray<TKTLVRecord *> *)sequenceOfRecordsFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    NSUInteger position = 0;
    NSMutableArray *records = [NSMutableArray array];
    while (position < count) {
        NSUInteger start = position;
        if (bytes[position] == 0)
            return nil;
        TKTLVTag tag = 0;
        NSUInteger length = 0;
        if (!RevenantReadBERTag(bytes, count, &position, &tag) || !RevenantReadBERLength(bytes, count, &position, &length))
            return nil;
        if (position + length > count)
            return nil;
        TKBERTLVRecord *record = [[self revenantAlloc] initRevenantWithTag:tag value:[NSData dataWithBytes:bytes + position length:length]
                                                                      data:[NSData dataWithBytes:bytes + start length:position + length - start]];
        [records addObject:record];
        position += length;
    }
    return records;
}

@end

@implementation TKSimpleTLVRecord

- (instancetype)initWithTag:(uint8_t)tag value:(NSData *)value
{
    uint8_t header[2] = {tag, (uint8_t)value.length};
    NSMutableData *data = [NSMutableData dataWithBytes:header length:2];
    [data appendData:value];
    if ((self = [self initRevenant])) {
        self.tag = tag;
        self.value = [value copy];
        self.data = data;
    }
    return self;
}

+ (nullable instancetype)recordFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    if (count < 2 || bytes[0] == 0x00 || bytes[0] == 0xFF || bytes[1] == 0xFF || 2 + (NSUInteger)bytes[1] > count)
        return nil;
    NSUInteger end = 2 + bytes[1];
    for (NSUInteger index = end; index < count; index++) {
        if (bytes[index] != 0)
            return nil;
    }
    TKSimpleTLVRecord *record = [[self revenantAlloc] initRevenant];
    record.tag = bytes[0];
    record.value = [NSData dataWithBytes:bytes + 2 length:bytes[1]];
    record.data = [NSData dataWithBytes:bytes length:end];
    return record;
}

+ (nullable NSArray<TKTLVRecord *> *)sequenceOfRecordsFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    NSMutableArray *records = [NSMutableArray array];
    NSUInteger position = 0;
    while (position < count) {
        if (count - position < 2 || bytes[position] == 0x00 || bytes[position] == 0xFF || bytes[position + 1] == 0xFF || position + 2 + (NSUInteger)bytes[position + 1] > count)
            return nil;
        NSUInteger length = bytes[position + 1];
        TKSimpleTLVRecord *record = [[self revenantAlloc] initRevenant];
        record.tag = bytes[position];
        record.value = [NSData dataWithBytes:bytes + position + 2 length:length];
        record.data = [NSData dataWithBytes:bytes + position length:length + 2];
        [records addObject:record];
        position += length + 2;
    }
    return records;
}

@end

@implementation TKCompactTLVRecord

- (instancetype)initWithTag:(uint8_t)tag value:(NSData *)value
{
    uint8_t header = (uint8_t)(((tag & 0x0F) << 4) | (value.length & 0x0F));
    NSMutableData *data = [NSMutableData dataWithBytes:&header length:1];
    [data appendData:value];
    if ((self = [self initRevenant])) {
        self.tag = tag & 0x0F;
        self.value = [value copy];
        self.data = data;
    }
    return self;
}

+ (nullable instancetype)recordFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    if (count == 0)
        return nil;
    NSUInteger length = bytes[0] & 0x0F;
    if (1 + length > count)
        return nil;
    for (NSUInteger index = 1 + length; index < count; index++) {
        if (bytes[index] != 0)
            return nil;
    }
    TKCompactTLVRecord *record = [[self revenantAlloc] initRevenant];
    record.tag = bytes[0] >> 4;
    record.value = [NSData dataWithBytes:bytes + 1 length:length];
    record.data = [NSData dataWithBytes:bytes length:1 + length];
    return record;
}

+ (nullable NSArray<TKTLVRecord *> *)sequenceOfRecordsFromData:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    NSUInteger count = data.length;
    NSMutableArray *records = [NSMutableArray array];
    NSUInteger position = 0;
    while (position < count) {
        NSUInteger length = bytes[position] & 0x0F;
        if (position + 1 + length > count)
            return nil;
        TKCompactTLVRecord *record = [[self revenantAlloc] initRevenant];
        record.tag = bytes[position] >> 4;
        record.value = [NSData dataWithBytes:bytes + position + 1 length:length];
        record.data = [NSData dataWithBytes:bytes + position length:length + 1];
        [records addObject:record];
        position += length + 1;
    }
    return records;
}

@end

@interface TKSmartCardATRInterfaceGroup ()
@property (nonatomic, readwrite, nullable) NSNumber *TA;
@property (nonatomic, readwrite, nullable) NSNumber *TB;
@property (nonatomic, readwrite, nullable) NSNumber *TC;
@property (nonatomic, readwrite, nullable) NSNumber *protocol;
@end

@implementation TKSmartCardATRInterfaceGroup

@synthesize TA = _TA;
@synthesize TB = _TB;
@synthesize TC = _TC;
@synthesize protocol = _protocol;

@end

@interface TKSmartCardATR () {
    NSArray<TKSmartCardATRInterfaceGroup *> *_interfaceGroups;
}
@end

@implementation TKSmartCardATR

@synthesize bytes = _bytes;
@synthesize protocols = _protocols;
@synthesize historicalBytes = _historicalBytes;
@synthesize historicalRecords = _historicalRecords;

- (instancetype)initWithBytes:(NSData *)bytes
{
    if ((self = [super init])) {
        __block NSUInteger position = 0;
        const uint8_t *input = bytes.bytes;
        NSUInteger count = bytes.length;
        if (![self parseWithReader:^int {
            return position < count ? input[position++] : -1;
        }]) {
            return nil;
        }
        _bytes = [bytes copy];
    }
    return self;
}

- (instancetype)initWithSource:(int (^)(void))source
{
    if ((self = [super init])) {
        if (![self parseWithReader:source])
            return nil;
    }
    return self;
}

- (BOOL)parseWithReader:(int (^)(void))reader
{
    NSMutableData *collected = [NSMutableData data];
    __block BOOL exhausted = NO;
    uint8_t (^next)(void) = ^uint8_t {
        int value = exhausted ? -1 : reader();
        if (value < 0 || value > 0xFF) {
            exhausted = YES;
            return 0;
        }
        uint8_t byte = (uint8_t)value;
        [collected appendBytes:&byte length:1];
        return byte;
    };
    next();
    if (exhausted)
        return NO;
    uint8_t t0 = next();
    if (exhausted)
        return NO;
    NSMutableArray<TKSmartCardATRInterfaceGroup *> *groups = [NSMutableArray array];
    NSMutableArray<NSNumber *> *protocols = [NSMutableArray array];
    uint8_t presence = t0 >> 4;
    NSNumber *protocol = nil;
    for (;;) {
        TKSmartCardATRInterfaceGroup *group = [[TKSmartCardATRInterfaceGroup alloc] init];
        if (presence & 0x1)
            group.TA = @(next());
        if (presence & 0x2)
            group.TB = @(next());
        if (presence & 0x4)
            group.TC = @(next());
        if (exhausted)
            return NO;
        group.protocol = protocol;
        [groups addObject:group];
        if (!(presence & 0x8))
            break;
        uint8_t td = next();
        if (exhausted)
            return NO;
        protocol = @(1 << (td & 0x0F));
        [protocols insertObject:protocol atIndex:0];
        presence = td >> 4;
    }
    NSMutableData *historical = [NSMutableData data];
    for (NSUInteger index = 0; index < (t0 & 0x0F); index++) {
        uint8_t byte = next();
        if (exhausted)
            return NO;
        [historical appendBytes:&byte length:1];
    }
    if (protocols.count == 0)
        [protocols addObject:@1];
    BOOL checkRequired = NO;
    for (NSNumber *announced in protocols) {
        if (announced.unsignedIntegerValue != 1)
            checkRequired = YES;
    }
    int check = reader();
    if (check >= 0 && check <= 0xFF) {
        uint8_t byte = (uint8_t)check;
        [collected appendBytes:&byte length:1];
    } else if (checkRequired) {
        return NO;
    }
    _bytes = [collected copy];
    _historicalBytes = [historical copy];
    _protocols = [protocols copy];
    _interfaceGroups = [groups copy];
    _historicalRecords = [self historicalRecordsFrom:historical];
    return YES;
}

- (NSArray<TKCompactTLVRecord *> *)historicalRecordsFrom:(NSData *)data
{
    const uint8_t *bytes = data.bytes;
    if (data.length == 0 || bytes[0] != 0x80)
        return nil;
    return [TKCompactTLVRecord sequenceOfRecordsFromData:[data subdataWithRange:NSMakeRange(1, data.length - 1)]];
}

- (nullable TKSmartCardATRInterfaceGroup *)interfaceGroupAtIndex:(NSInteger)index
{
    if (index < 1)
        [NSException raise:NSRangeException format:@"index %ld beyond bounds", (long)index];
    if ((NSUInteger)index > _interfaceGroups.count)
        return nil;
    return _interfaceGroups[index - 1];
}

- (nullable TKSmartCardATRInterfaceGroup *)interfaceGroupForProtocol:(TKSmartCardProtocol)protocol
{
    for (TKSmartCardATRInterfaceGroup *group in _interfaceGroups) {
        if (group.protocol && group.protocol.unsignedIntegerValue == protocol)
            return group;
    }
    return nil;
}

@end
