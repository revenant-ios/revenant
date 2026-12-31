#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "RevenantAssetCatalog.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(uint32_t, RevenantAssetLayoutFlag) {
    RevenantAssetFlagTemplate = 1 << 3,
};

typedef struct {
    double top;
    double left;
    double bottom;
    double right;
} RevenantAssetInsets;

CGImageRef _Nullable RevenantAssetCreateImage(RevenantAssetCatalog *catalog, RevenantAssetRendition *rendition, NSString *_Nullable *_Nullable unsupported) CF_RETURNS_RETAINED;
CGImageRef _Nullable RevenantAssetCreateVectorImage(RevenantAssetRendition *rendition, CGFloat scale, NSString *_Nullable *_Nullable unsupported) CF_RETURNS_RETAINED;
BOOL RevenantAssetCapInsets(RevenantAssetRendition *rendition, RevenantAssetInsets *insets);
NSInteger RevenantAssetEXIFOrientation(RevenantAssetRendition *rendition);

NS_ASSUME_NONNULL_END
