#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    const uint8_t *_Nullable bytes;
    size_t length;
} RevenantSpan;

typedef struct {
    uint16_t idiom;
    uint16_t scale;
    uint16_t appearance;
    uint16_t gamut;
    uint16_t horizontalSizeClass;
    uint16_t verticalSizeClass;
} RevenantAssetVariant;

typedef NS_ENUM(uint32_t, RevenantAssetLayout) {
    RevenantAssetLayoutAny = 0,
    RevenantAssetLayoutVector = 9,
    RevenantAssetLayoutRawData = 1000,
    RevenantAssetLayoutColor = 1009,
};


static inline BOOL RevenantReadLE32(RevenantSpan span, size_t offset, uint32_t *value)
{
    if (offset > span.length || span.length - offset < 4)
        return NO;
    const uint8_t *p = span.bytes + offset;
    *value = (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
    return YES;
}

static inline BOOL RevenantReadLE16(RevenantSpan span, size_t offset, uint16_t *value)
{
    if (offset > span.length || span.length - offset < 2)
        return NO;
    const uint8_t *p = span.bytes + offset;
    *value = (uint16_t)(p[0] | p[1] << 8);
    return YES;
}

static inline RevenantSpan RevenantSubspan(RevenantSpan span, size_t offset, size_t length)
{
    if (!span.bytes || offset > span.length || length > span.length - offset)
        return (RevenantSpan){NULL, 0};
    return (RevenantSpan){span.bytes + offset, length};
}

@class RevenantAssetRendition;

@interface RevenantAssetCatalog : NSObject
+ (nullable instancetype)catalogAtPath:(NSString *)path;
- (nullable RevenantAssetRendition *)renditionNamed:(NSString *)name variant:(RevenantAssetVariant)variant layout:(RevenantAssetLayout)layout;
- (nullable RevenantAssetRendition *)renditionWithAttributes:(NSDictionary<NSNumber *, NSNumber *> *)attributes;
- (BOOL)containsName:(NSString *)name;
@end

@interface RevenantAssetRendition : NSObject
@property (nonatomic, readonly) uint32_t layout;
@property (nonatomic, readonly) uint32_t width;
@property (nonatomic, readonly) uint32_t height;
@property (nonatomic, readonly) uint32_t scale;
@property (nonatomic, readonly) uint32_t colorSpace;
@property (nonatomic, readonly) uint32_t flags;
@property (nonatomic, readonly, copy) NSString *pixelFormat;
@property (nonatomic, readonly, copy, nullable) NSString *typeIdentifier;
- (nullable NSData *)resourceWithIdentifier:(uint32_t)identifier;
- (RevenantSpan)payload;
- (RevenantSpan)bitmapAtIndex:(NSUInteger)index;
- (NSUInteger)bitmapCount;
- (nullable NSData *)dataPayload;
@end

NS_ASSUME_NONNULL_END
