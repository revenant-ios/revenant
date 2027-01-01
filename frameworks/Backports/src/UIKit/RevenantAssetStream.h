#import "RevenantAssetCatalog.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(uint32_t, RevenantEncoding) {
    RevenantEncodingUncompressed = 0,
    RevenantEncodingRLE = 1,
    RevenantEncodingZIP = 2,
    RevenantEncodingLZVN = 3,
    RevenantEncodingLZFSE = 4,
    RevenantEncodingPalette = 8,
    RevenantEncodingDeepmapLegacy = 10,
    RevenantEncodingDeepmap2 = 11,
};

static inline void RevenantAssetRefuse(NSString *_Nullable *_Nullable unsupported, NSString *reason)
{
    if (unsupported)
        *unsupported = reason;
}

BOOL RevenantAssetIsAppleStream(RevenantSpan data);
NSData *_Nullable RevenantAssetDecodeAppleStreams(RevenantSpan data, size_t limit);
NSData *_Nullable RevenantAssetDecompress(uint32_t encoding, RevenantSpan data, size_t limit, NSString *_Nullable *_Nullable unsupported);

NS_ASSUME_NONNULL_END
