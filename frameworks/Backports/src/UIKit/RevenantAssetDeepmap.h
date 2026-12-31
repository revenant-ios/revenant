#import <Foundation/Foundation.h>
#import "RevenantAssetCatalog.h"

NS_ASSUME_NONNULL_BEGIN

NSData *_Nullable RevenantAssetDecodeDeepmap2(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported);
NSData *_Nullable RevenantAssetDecodeDeepmapLegacy(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported);

NS_ASSUME_NONNULL_END
