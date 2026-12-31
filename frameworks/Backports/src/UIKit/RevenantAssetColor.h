#import <Foundation/Foundation.h>
#import "RevenantAssetCatalog.h"

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    double red;
    double green;
    double blue;
    double alpha;
} RevenantColorValue;

BOOL RevenantAssetColorNamed(RevenantAssetCatalog *catalog, NSString *name, RevenantAssetVariant variant, RevenantColorValue *color, NSString *_Nullable *_Nullable unsupported);
BOOL RevenantAssetColorDecode(RevenantSpan payload, RevenantColorValue *color, NSString *_Nullable *_Nullable unsupported);

NS_ASSUME_NONNULL_END
