#import <UIKit/UIKit.h>
#import "RevenantAssetCatalog.h"

NS_ASSUME_NONNULL_BEGIN

RevenantAssetCatalog *_Nullable RevenantAssetCatalogInBundle(NSBundle *_Nullable bundle);
RevenantAssetVariant RevenantAssetVariantForTraits(UITraitCollection *_Nullable traits);
void RevenantAssetLogUnsupported(NSString *name, NSString *reason);
UIImage *_Nullable RevenantAssetUIImageNamed(NSString *name, NSBundle *_Nullable bundle, UITraitCollection *_Nullable traits);

NS_ASSUME_NONNULL_END
