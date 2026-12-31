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
    RevenantAssetLayoutRawData = 1000,
    RevenantAssetLayoutColor = 1009,
};

@class RevenantAssetRendition;

@interface RevenantAssetCatalog : NSObject
+ (nullable instancetype)catalogAtPath:(NSString *)path;
- (nullable RevenantAssetRendition *)renditionNamed:(NSString *)name variant:(RevenantAssetVariant)variant layout:(RevenantAssetLayout)layout;
@end

@interface RevenantAssetRendition : NSObject
@property (nonatomic, readonly) uint32_t layout;
@property (nonatomic, readonly) uint32_t width;
@property (nonatomic, readonly) uint32_t height;
@property (nonatomic, readonly) uint32_t scale;
@property (nonatomic, readonly) uint32_t colorSpace;
@property (nonatomic, readonly, copy) NSString *pixelFormat;
@property (nonatomic, readonly, copy, nullable) NSString *typeIdentifier;
- (nullable NSData *)resourceWithIdentifier:(uint32_t)identifier;
- (RevenantSpan)payload;
- (RevenantSpan)bitmapAtIndex:(NSUInteger)index;
- (NSUInteger)bitmapCount;
- (nullable NSData *)dataPayload;
@end

NS_ASSUME_NONNULL_END
