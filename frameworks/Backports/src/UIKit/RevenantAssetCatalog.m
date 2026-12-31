#import "RevenantAssetCatalog.h"

static const uint32_t RevenantAttributePart = 2;
static const uint32_t RevenantAttributeScale = 12;
static const uint32_t RevenantAttributeThemeAppearance = 7;
static const uint32_t RevenantAttributeIdiom = 15;
static const uint32_t RevenantAttributeIdentifier = 17;
static const uint32_t RevenantAttributeHorizontalSizeClass = 20;
static const uint32_t RevenantAttributeVerticalSizeClass = 21;
static const uint32_t RevenantAttributeDisplayGamut = 24;

static const uint32_t RevenantResourceMetaData = 1005;
static const uint32_t RevenantMetaDataUTI = 1;
static const uint32_t RevenantMaximumBitmaps = 4096;
static const size_t RevenantRenditionOffsets = 176;

static BOOL RevenantReadBE32(RevenantSpan span, size_t offset, uint32_t *value)
{
    if (offset > span.length || span.length - offset < 4)
        return NO;
    const uint8_t *p = span.bytes + offset;
    *value = (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
    return YES;
}

static BOOL RevenantReadBE16(RevenantSpan span, size_t offset, uint16_t *value)
{
    if (offset > span.length || span.length - offset < 2)
        return NO;
    const uint8_t *p = span.bytes + offset;
    *value = (uint16_t)(p[0] << 8 | p[1]);
    return YES;
}

static NSInteger RevenantRank(uint32_t attribute, uint16_t held, RevenantAssetVariant variant)
{
    switch (attribute) {
    case RevenantAttributeIdentifier:
        return 0;
    case RevenantAttributeIdiom:
        return held == variant.idiom ? 3 : (held == 0 ? 2 : -1);
    case RevenantAttributeScale:
        if (held == variant.scale)
            return 3;
        if (held == 0)
            return 1;
        return held > variant.scale ? 2 : 1;
    case RevenantAttributeThemeAppearance:
        return held == variant.appearance ? 2 : -1;
    case RevenantAttributeDisplayGamut:
        if (held == variant.gamut)
            return 2;
        return held <= 1 ? 1 : -1;
    case RevenantAttributeHorizontalSizeClass:
        return held == variant.horizontalSizeClass ? 2 : (held == 0 ? 1 : -1);
    case RevenantAttributeVerticalSizeClass:
        return held == variant.verticalSizeClass ? 2 : (held == 0 ? 1 : -1);
    default:
        return held == 0 ? 1 : -1;
    }
}

static NSInteger RevenantWeight(uint32_t attribute)
{
    if (attribute == RevenantAttributeIdiom)
        return 100000;
    if (attribute == RevenantAttributeScale)
        return 1000;
    return 10;
}

@interface RevenantAssetRenditionEntry : NSObject
@property (nonatomic, readonly) RevenantSpan key;
@property (nonatomic, readonly) RevenantSpan value;
- (instancetype)initWithKey:(RevenantSpan)key value:(RevenantSpan)value;
@end

@implementation RevenantAssetRenditionEntry

@synthesize key = _key;
@synthesize value = _value;

- (instancetype)initWithKey:(RevenantSpan)key value:(RevenantSpan)value
{
    self = [super init];
    if (self) {
        _key = key;
        _value = value;
    }
    return self;
}

@end

@implementation RevenantAssetRendition {
    NSData *_file;
    NSUInteger _bitmapCount;
    RevenantSpan _payload;
    NSArray<NSNumber *> *_offsets;
    NSDictionary<NSNumber *, NSData *> *_resources;
}

@synthesize layout = _layout;
@synthesize width = _width;
@synthesize height = _height;
@synthesize scale = _scale;
@synthesize colorSpace = _colorSpace;
@synthesize flags = _flags;
@synthesize pixelFormat = _pixelFormat;
@synthesize typeIdentifier = _typeIdentifier;

- (instancetype)initWithFile:(NSData *)file value:(RevenantSpan)value
{
    self = [super init];
    if (!self)
        return nil;
    RevenantSpan span = value;
    if (span.length < RevenantRenditionOffsets + 4 || memcmp(span.bytes, "ISTC", 4))
        return nil;
    uint32_t layout = 0, width = 0, height = 0, scale = 0, colorSpace = 0, flags = 0, chainLength = 0, count = 0;
    if (!RevenantReadLE32(span, 8, &flags) || !RevenantReadLE32(span, 36, &layout) || !RevenantReadLE32(span, 12, &width) || !RevenantReadLE32(span, 16, &height) ||
        !RevenantReadLE32(span, 20, &scale) || !RevenantReadLE32(span, 28, &colorSpace) || !RevenantReadLE32(span, 168, &chainLength) ||
        !RevenantReadLE32(span, 172, &count) || count > RevenantMaximumBitmaps)
        return nil;
    uint8_t fourCC[4] = {span.bytes[27], span.bytes[26], span.bytes[25], span.bytes[24]};
    NSString *format = [[NSString alloc] initWithBytes:fourCC length:4 encoding:NSISOLatin1StringEncoding];
    _layout = layout;
    _width = width;
    _height = height;
    _scale = scale;
    _colorSpace = colorSpace;
    _flags = flags;
    _pixelFormat = format;
    _file = file;
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray arrayWithCapacity:count + 1];
    for (uint32_t index = 0; index <= count; index++) {
        uint32_t offset = 0;
        if (!RevenantReadLE32(span, RevenantRenditionOffsets + 4 * (size_t)index, &offset))
            return nil;
        if (index > 0 && offset < [offsets[index - 1] unsignedIntValue])
            return nil;
        [offsets addObject:@(offset)];
    }
    _offsets = offsets;
    size_t chainStart = RevenantRenditionOffsets + 4 * ((size_t)count + 1);
    RevenantSpan chain = RevenantSubspan(span, chainStart, chainLength);
    if (!chain.bytes && chainLength)
        return nil;
    NSMutableDictionary<NSNumber *, NSData *> *resources = [NSMutableDictionary dictionary];
    NSString *typeIdentifier = nil;
    size_t cursor = 0;
    while (cursor < chain.length) {
        uint32_t identifier = 0, length = 0;
        if (!RevenantReadLE32(chain, cursor, &identifier) || !RevenantReadLE32(chain, cursor + 4, &length))
            return nil;
        RevenantSpan data = RevenantSubspan(chain, cursor + 8, length);
        if (!data.bytes && length)
            return nil;
        if (!resources[@(identifier)] && data.bytes)
            resources[@(identifier)] = [NSData dataWithBytes:data.bytes length:data.length];
        if (identifier == RevenantResourceMetaData && data.length >= 8) {
            uint32_t uti = 0, flags = 0;
            if (RevenantReadLE32(data, 0, &uti) && RevenantReadLE32(data, 4, &flags) && (flags & RevenantMetaDataUTI))
                typeIdentifier = [[NSString alloc] initWithBytes:data.bytes + 8 length:MIN((size_t)uti, data.length - 8) encoding:NSUTF8StringEncoding];
        }
        cursor += 8 + (size_t)length;
    }
    _resources = resources;
    _typeIdentifier = typeIdentifier;
    _bitmapCount = count;
    size_t payloadStart = chainStart + chainLength;
    if (payloadStart > span.length || [offsets[count] unsignedLongValue] > span.length - payloadStart)
        return nil;
    _payload = RevenantSubspan(span, payloadStart, span.length - payloadStart);
    return self;
}

- (NSData *)resourceWithIdentifier:(uint32_t)identifier
{
    return _resources[@(identifier)];
}

- (RevenantSpan)payload
{
    return _payload;
}

- (RevenantSpan)bitmapAtIndex:(NSUInteger)index
{
    if (index >= _bitmapCount)
        return (RevenantSpan){NULL, 0};
    size_t start = [_offsets[index] unsignedLongValue], end = [_offsets[index + 1] unsignedLongValue];
    return RevenantSubspan(_payload, start, end - start);
}

- (NSUInteger)bitmapCount
{
    return _bitmapCount;
}

- (NSData *)dataPayload
{
    RevenantSpan bitmap = [self bitmapAtIndex:0];
    uint32_t compression = 0, length = 0;
    if (bitmap.length < 12 || memcmp(bitmap.bytes, "DWAR", 4))
        return nil;
    if (!RevenantReadLE32(bitmap, 4, &compression) || !RevenantReadLE32(bitmap, 8, &length))
        return nil;
    if (compression != 0 || length > bitmap.length - 12)
        return nil;
    return [NSData dataWithBytes:bitmap.bytes + 12 length:length];
}

@end

@implementation RevenantAssetCatalog {
    NSData *_file;
    RevenantSpan _span;
    uint32_t _blockTable;
    uint32_t _blockCount;
    uint32_t _facetKeysTree;
    uint32_t _renditionsTree;
    NSArray<NSNumber *> *_keyFormat;
    NSDictionary<NSString *, NSDictionary<NSNumber *, NSNumber *> *> *_facets;
    NSDictionary<NSNumber *, NSArray<RevenantAssetRenditionEntry *> *> *_renditions;
}

+ (instancetype)catalogAtPath:(NSString *)path
{
    static NSMutableDictionary *catalogs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        catalogs = [NSMutableDictionary dictionary];
    });
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL];
    if (!attributes)
        return nil;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@|%@", path, attributes[NSFileSystemFileNumber], attributes[NSFileModificationDate], attributes[NSFileSize]];
    @synchronized(catalogs) {
        RevenantAssetCatalog *catalog = catalogs[key];
        if (!catalog) {
            catalog = [[self alloc] initWithPath:path];
            if (catalog)
                catalogs[key] = catalog;
        }
        return catalog;
    }
}

- (instancetype)initWithPath:(NSString *)path
{
    self = [super init];
    if (!self)
        return nil;
    _file = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:NULL];
    if (!_file)
        return nil;
    _span = (RevenantSpan){_file.bytes, _file.length};
    uint32_t tableOffset = 0, variablesOffset = 0, variablesLength = 0;
    if (_span.length < 32 || memcmp(_span.bytes, "BOMStore", 8) || !RevenantReadBE32(_span, 16, &tableOffset) ||
        !RevenantReadBE32(_span, 24, &variablesOffset) || !RevenantReadBE32(_span, 28, &variablesLength))
        return nil;
    _blockTable = tableOffset;
    if (!RevenantReadBE32(_span, tableOffset, &_blockCount))
        return nil;
    RevenantSpan variables = RevenantSubspan(_span, variablesOffset, variablesLength);
    uint32_t variableCount = 0;
    if (!variables.bytes || !RevenantReadBE32(variables, 0, &variableCount))
        return nil;
    NSMutableDictionary<NSString *, NSNumber *> *named = [NSMutableDictionary dictionary];
    size_t cursor = 4;
    for (uint32_t index = 0; index < variableCount; index++) {
        if (cursor > variables.length || variables.length - cursor < 5)
            return nil;
        uint32_t block = 0;
        RevenantReadBE32(variables, cursor, &block);
        size_t nameLength = variables.bytes[cursor + 4];
        if (variables.length - (cursor + 5) < nameLength)
            return nil;
        NSString *name = [[NSString alloc] initWithBytes:variables.bytes + cursor + 5 length:nameLength encoding:NSUTF8StringEncoding];
        if (name)
            named[name] = @(block);
        cursor += 5 + nameLength;
    }
    NSNumber *facetKeys = named[@"FACETKEYS"], *renditions = named[@"RENDITIONS"], *keyFormat = named[@"KEYFORMAT"];
    if (!facetKeys || !renditions || !keyFormat)
        return nil;
    _facetKeysTree = facetKeys.unsignedIntValue;
    _renditionsTree = renditions.unsignedIntValue;
    RevenantSpan format = [self block:keyFormat.unsignedIntValue];
    uint32_t attributes = 0;
    if (format.length < 12 || memcmp(format.bytes, "tmfk", 4) || !RevenantReadLE32(format, 8, &attributes))
        return nil;
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (uint32_t index = 0; index < attributes; index++) {
        uint32_t attribute = 0;
        if (!RevenantReadLE32(format, 12 + 4 * (size_t)index, &attribute))
            return nil;
        [order addObject:@(attribute)];
    }
    _keyFormat = order;
    NSMutableDictionary<NSString *, NSDictionary<NSNumber *, NSNumber *> *> *facets = [NSMutableDictionary dictionary];
    [self enumerateTree:_facetKeysTree usingBlock:^BOOL(RevenantSpan token, RevenantSpan key) {
        uint16_t count = 0;
        if (!RevenantReadLE16(token, 4, &count))
            return YES;
        NSMutableDictionary<NSNumber *, NSNumber *> *attributes = [NSMutableDictionary dictionary];
        for (uint16_t index = 0; index < count; index++) {
            uint16_t name = 0, value = 0;
            if (!RevenantReadLE16(token, 6 + 4 * (size_t)index, &name) || !RevenantReadLE16(token, 8 + 4 * (size_t)index, &value))
                break;
            attributes[@(name)] = @(value);
        }
        NSString *text = key.length ? [[NSString alloc] initWithBytes:key.bytes length:key.length encoding:NSUTF8StringEncoding] : nil;
        if (text && attributes[@(RevenantAttributeIdentifier)] && !facets[text])
            facets[text] = attributes;
        return YES;
    }];
    _facets = facets;
    return self;
}

- (RevenantSpan)block:(uint32_t)index
{
    if (index >= _blockCount)
        return (RevenantSpan){NULL, 0};
    size_t pointer = (size_t)_blockTable + 4 + 8 * (size_t)index;
    uint32_t address = 0, length = 0;
    if (!RevenantReadBE32(_span, pointer, &address) || !RevenantReadBE32(_span, pointer + 4, &length))
        return (RevenantSpan){NULL, 0};
    return RevenantSubspan(_span, address, length);
}

- (void)enumerateTree:(uint32_t)variable usingBlock:(BOOL (^)(RevenantSpan value, RevenantSpan key))block
{
    RevenantSpan tree = [self block:variable];
    uint32_t child = 0;
    if (tree.length < 12 || memcmp(tree.bytes, "tree", 4) || !RevenantReadBE32(tree, 8, &child))
        return;
    RevenantSpan node = [self block:child];
    for (int depth = 0; depth < 32 && node.length >= 12; depth++) {
        uint16_t leaf = 0, count = 0;
        uint32_t next = 0;
        RevenantReadBE16(node, 0, &leaf);
        RevenantReadBE16(node, 2, &count);
        if (leaf || !count || !RevenantReadBE32(node, 12, &next))
            break;
        node = [self block:next];
    }
    for (int hops = 0; hops < 1000000 && node.length >= 12; hops++) {
        uint16_t leaf = 0, count = 0;
        RevenantReadBE16(node, 0, &leaf);
        RevenantReadBE16(node, 2, &count);
        if (!leaf)
            return;
        for (uint16_t index = 0; index < count; index++) {
            uint32_t valueIndex = 0, keyIndex = 0;
            if (!RevenantReadBE32(node, 12 + 8 * (size_t)index, &valueIndex) || !RevenantReadBE32(node, 16 + 8 * (size_t)index, &keyIndex))
                break;
            if (!block([self block:valueIndex], [self block:keyIndex]))
                return;
        }
        uint32_t next = 0;
        if (!RevenantReadBE32(node, 4, &next) || !next)
            return;
        node = [self block:next];
    }
}

- (NSArray<RevenantAssetRenditionEntry *> *)entriesForIdentifier:(uint16_t)identifier
{
    @synchronized (self) {
        if (!_renditions) {
            NSUInteger position = [_keyFormat indexOfObject:@(RevenantAttributeIdentifier)];
            NSMutableDictionary<NSNumber *, NSMutableArray<RevenantAssetRenditionEntry *> *> *groups = [NSMutableDictionary dictionary];
            if (position != NSNotFound) {
                [self enumerateTree:_renditionsTree usingBlock:^BOOL(RevenantSpan value, RevenantSpan key) {
                    uint16_t held = 0;
                    if (!RevenantReadLE16(key, 2 * position, &held))
                        return YES;
                    NSMutableArray *list = groups[@(held)];
                    if (!list) {
                        list = [NSMutableArray array];
                        groups[@(held)] = list;
                    }
                    [list addObject:[[RevenantAssetRenditionEntry alloc] initWithKey:key value:value]];
                    return YES;
                }];
            }
            _renditions = groups;
        }
        return _renditions[@(identifier)];
    }
}

- (NSInteger)scoreKey:(RevenantSpan)key facet:(NSDictionary<NSNumber *, NSNumber *> *)facet variant:(RevenantAssetVariant)variant anyPart:(BOOL)anyPart
{
    if (key.length < 2 * _keyFormat.count)
        return -1;
    NSInteger total = 0;
    for (NSUInteger position = 0; position < _keyFormat.count; position++) {
        uint32_t attribute = _keyFormat[position].unsignedIntValue;
        uint16_t held = 0;
        RevenantReadLE16(key, 2 * position, &held);
        NSNumber *named = facet[@(attribute)];
        NSInteger rank = named ? (named.unsignedShortValue == held ? 2 : -1) : RevenantRank(attribute, held, variant);
        if (anyPart && attribute == RevenantAttributePart)
            rank = 1;
        if (rank < 0)
            return -1;
        total += rank * RevenantWeight(attribute);
    }
    return total;
}

- (BOOL)containsName:(NSString *)name
{
    return [name isKindOfClass:[NSString class]] && _facets[name] != nil;
}

- (RevenantAssetRendition *)renditionWithAttributes:(NSDictionary<NSNumber *, NSNumber *> *)attributes
{
    NSNumber *identifier = attributes[@(RevenantAttributeIdentifier)] ?: @0;
    NSUInteger count = _keyFormat.count;
    NSMutableData *wantedData = [NSMutableData dataWithLength:2 * count];
    uint16_t *wanted = wantedData.mutableBytes;
    for (NSNumber *name in attributes) {
        NSUInteger position = [_keyFormat indexOfObject:name];
        if (position == NSNotFound)
            return nil;
        wanted[position] = attributes[name].unsignedShortValue;
    }
    for (RevenantAssetRenditionEntry *entry in [self entriesForIdentifier:identifier.unsignedShortValue]) {
        if (entry.key.length < 2 * count)
            continue;
        BOOL match = YES;
        for (NSUInteger position = 0; position < count && match; position++) {
            uint16_t held = 0;
            RevenantReadLE16(entry.key, 2 * position, &held);
            match = held == wanted[position];
        }
        if (match)
            return [[RevenantAssetRendition alloc] initWithFile:_file value:entry.value];
    }
    return nil;
}

- (RevenantAssetRendition *)renditionNamed:(NSString *)name variant:(RevenantAssetVariant)variant layout:(RevenantAssetLayout)layout
{
    if (![name isKindOfClass:[NSString class]] || !name.length)
        return nil;
    NSDictionary<NSNumber *, NSNumber *> *facet = _facets[name];
    NSNumber *identifier = facet[@(RevenantAttributeIdentifier)];
    if (!identifier)
        return nil;
    NSMutableArray<RevenantAssetRenditionEntry *> *candidates = [NSMutableArray array];
    NSMutableArray<NSNumber *> *scores = [NSMutableArray array];
    for (RevenantAssetRenditionEntry *entry in [self entriesForIdentifier:identifier.unsignedShortValue]) {
        NSInteger score = [self scoreKey:entry.key facet:facet variant:variant anyPart:layout == RevenantAssetLayoutVector];
        if (score >= 0) {
            [candidates addObject:entry];
            [scores addObject:@(score)];
        }
    }
    while (candidates.count) {
        NSUInteger best = 0;
        for (NSUInteger index = 1; index < candidates.count; index++)
            if ([scores[index] integerValue] > [scores[best] integerValue])
                best = index;
        RevenantAssetRendition *rendition = [[RevenantAssetRendition alloc] initWithFile:_file value:candidates[best].value];
        [candidates removeObjectAtIndex:best];
        [scores removeObjectAtIndex:best];
        if (rendition && (layout == RevenantAssetLayoutAny || rendition.layout == layout))
            return rendition;
    }
    return nil;
}

@end
