#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import "RevenantVideoCompositing.h"

NSString *const RevenantCompositionErrorDomain = @"RevenantCompositionErrorDomain";

NSError *RevenantCompositionError(NSString *reason)
{
    return [NSError errorWithDomain:RevenantCompositionErrorDomain code:1
                           userInfo:@{NSLocalizedDescriptionKey: @"The custom video compositor cannot process these frames on iOS 6", NSLocalizedFailureReasonErrorKey: reason}];
}

Class RevenantCompositorClassOf(AVVideoComposition *composition)
{
    if ([composition respondsToSelector:@selector(customVideoCompositorClass)])
        return [composition performSelector:@selector(customVideoCompositorClass)];
    return Nil;
}

BOOL RevenantSupportedPixelFormat(id format)
{
    OSType type = [format unsignedIntValue];
    return type == kCVPixelFormatType_32BGRA || type == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        || type == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
}

CMPersistentTrackID RevenantTrackIDOf(id value)
{
    if ([value isKindOfClass:[NSNumber class]])
        return (CMPersistentTrackID)[value intValue];
    CMPersistentTrackID trackID = kCMPersistentTrackID_Invalid;
    [value getValue:&trackID];
    return trackID;
}

NSSet *RevenantRequiredTrackIDs(AVVideoComposition *composition, AVAsset *asset)
{
    NSMutableSet *required = [NSMutableSet set];
    for (id instruction in composition.instructions) {
        if ([instruction respondsToSelector:@selector(requiredSourceTrackIDs)]) {
            NSArray *ids = [instruction performSelector:@selector(requiredSourceTrackIDs)];
            for (id value in ids)
                [required addObject:@(RevenantTrackIDOf(value))];
        } else if ([instruction respondsToSelector:@selector(layerInstructions)]) {
            for (AVVideoCompositionLayerInstruction *layer in [instruction layerInstructions])
                [required addObject:@(layer.trackID)];
        }
    }
    if (required.count == 0)
        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeVideo])
            [required addObject:@(track.trackID)];
    return required;
}

typedef struct {
    int32_t y[256], vr[256], ug[256], vg[256], ub[256];
} RevenantDecodeTable;

typedef struct {
    int32_t yR[256], yG[256], yB[256], uR[256], uG[256], uB[256], vR[256], vG[256], vB[256];
} RevenantEncodeTable;

static RevenantDecodeTable RevenantDecodeTables[2];
static RevenantEncodeTable RevenantEncodeTables[2];

static void RevenantBuildTables(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (int i = 0; i < 256; i++) {
            RevenantDecodeTable *video = &RevenantDecodeTables[0], *full = &RevenantDecodeTables[1];
            video->y[i] = 298 * (i - 16) + 128;
            video->vr[i] = 409 * (i - 128);
            video->ug[i] = -100 * (i - 128);
            video->vg[i] = -208 * (i - 128);
            video->ub[i] = 516 * (i - 128);
            full->y[i] = 256 * i + 128;
            full->vr[i] = 359 * (i - 128);
            full->ug[i] = -88 * (i - 128);
            full->vg[i] = -183 * (i - 128);
            full->ub[i] = 454 * (i - 128);
            RevenantEncodeTable *encodeVideo = &RevenantEncodeTables[0], *encodeFull = &RevenantEncodeTables[1];
            encodeVideo->yR[i] = 66 * i;
            encodeVideo->yG[i] = 129 * i;
            encodeVideo->yB[i] = 25 * i;
            encodeVideo->uR[i] = -38 * i;
            encodeVideo->uG[i] = -74 * i;
            encodeVideo->uB[i] = 112 * i;
            encodeVideo->vR[i] = 112 * i;
            encodeVideo->vG[i] = -94 * i;
            encodeVideo->vB[i] = -18 * i;
            encodeFull->yR[i] = 77 * i;
            encodeFull->yG[i] = 150 * i;
            encodeFull->yB[i] = 29 * i;
            encodeFull->uR[i] = -43 * i;
            encodeFull->uG[i] = -85 * i;
            encodeFull->uB[i] = 128 * i;
            encodeFull->vR[i] = 128 * i;
            encodeFull->vG[i] = -107 * i;
            encodeFull->vB[i] = -21 * i;
        }
    });
}

static uint8_t RevenantClampByte(int32_t value)
{
    return value < 0 ? 0 : value > 255 ? 255 : (uint8_t)value;
}

static BOOL RevenantIsBiPlanar(OSType format)
{
    return format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
}

static int RevenantRangeOf(OSType format)
{
    return format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange ? 1 : 0;
}

static void RevenantDecodeToBGRA(CVPixelBufferRef source, CVPixelBufferRef destination, int range)
{
    const RevenantDecodeTable *t = &RevenantDecodeTables[range];
    size_t width = CVPixelBufferGetWidth(destination), height = CVPixelBufferGetHeight(destination);
    const uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(source, 0);
    size_t lumaStride = CVPixelBufferGetBytesPerRowOfPlane(source, 0);
    const uint8_t *chroma = CVPixelBufferGetBaseAddressOfPlane(source, 1);
    size_t chromaStride = CVPixelBufferGetBytesPerRowOfPlane(source, 1);
    uint8_t *out = CVPixelBufferGetBaseAddress(destination);
    size_t outStride = CVPixelBufferGetBytesPerRow(destination);
    for (size_t y = 0; y < height; y++) {
        const uint8_t *yRow = luma + y * lumaStride;
        const uint8_t *cRow = chroma + (y >> 1) * chromaStride;
        uint8_t *o = out + y * outStride;
        for (size_t x = 0; x < width; x++) {
            size_t pair = x & ~(size_t)1;
            int32_t cb = cRow[pair], cr = cRow[pair + 1];
            int32_t ys = t->y[yRow[x]];
            o[0] = RevenantClampByte((ys + t->ub[cb]) >> 8);
            o[1] = RevenantClampByte((ys + t->ug[cb] + t->vg[cr]) >> 8);
            o[2] = RevenantClampByte((ys + t->vr[cr]) >> 8);
            o[3] = 255;
            o += 4;
        }
    }
}

static void RevenantEncodeFromBGRA(CVPixelBufferRef source, CVPixelBufferRef destination, int range)
{
    const RevenantEncodeTable *t = &RevenantEncodeTables[range];
    int32_t lumaOffset = range ? 0 : 16;
    size_t width = CVPixelBufferGetWidth(source), height = CVPixelBufferGetHeight(source);
    const uint8_t *in = CVPixelBufferGetBaseAddress(source);
    size_t inStride = CVPixelBufferGetBytesPerRow(source);
    uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(destination, 0);
    size_t lumaStride = CVPixelBufferGetBytesPerRowOfPlane(destination, 0);
    uint8_t *chroma = CVPixelBufferGetBaseAddressOfPlane(destination, 1);
    size_t chromaStride = CVPixelBufferGetBytesPerRowOfPlane(destination, 1);
    for (size_t y = 0; y < height; y += 2)
        for (size_t x = 0; x < width; x += 2) {
            int32_t uSum = 0, vSum = 0;
            for (size_t dy = 0; dy < 2; dy++) {
                const uint8_t *p = in + (y + dy) * inStride + x * 4;
                uint8_t *l = luma + (y + dy) * lumaStride + x;
                for (size_t dx = 0; dx < 2; dx++, p += 4) {
                    int32_t b = p[0], g = p[1], r = p[2];
                    l[dx] = RevenantClampByte(((t->yR[r] + t->yG[g] + t->yB[b] + 128) >> 8) + lumaOffset);
                    uSum += t->uR[r] + t->uG[g] + t->uB[b];
                    vSum += t->vR[r] + t->vG[g] + t->vB[b];
                }
            }
            uint8_t *c = chroma + (y >> 1) * chromaStride + x;
            c[0] = RevenantClampByte(((uSum + 512) >> 10) + 128);
            c[1] = RevenantClampByte(((vSum + 512) >> 10) + 128);
        }
}

static void RevenantRemapBiPlanar(CVPixelBufferRef source, CVPixelBufferRef destination, int fromRange, int toRange)
{
    uint8_t lumaMap[256], chromaMap[256];
    for (int i = 0; i < 256; i++) {
        if (fromRange == toRange) {
            lumaMap[i] = (uint8_t)i;
            chromaMap[i] = (uint8_t)i;
        } else if (fromRange == 0) {
            lumaMap[i] = RevenantClampByte(((i - 16) * 255 + 109) / 219);
            chromaMap[i] = RevenantClampByte(((i - 128) * 255 + 112) / 224 + 128);
        } else {
            lumaMap[i] = RevenantClampByte((i * 219 + 127) / 255 + 16);
            chromaMap[i] = RevenantClampByte(((i - 128) * 224 + 127) / 255 + 128);
        }
    }
    for (int plane = 0; plane < 2; plane++) {
        size_t width = CVPixelBufferGetWidthOfPlane(source, plane), rows = CVPixelBufferGetHeightOfPlane(source, plane);
        const uint8_t *from = CVPixelBufferGetBaseAddressOfPlane(source, plane);
        size_t fromStride = CVPixelBufferGetBytesPerRowOfPlane(source, plane);
        uint8_t *to = CVPixelBufferGetBaseAddressOfPlane(destination, plane);
        size_t toStride = CVPixelBufferGetBytesPerRowOfPlane(destination, plane);
        const uint8_t *map = plane == 0 ? lumaMap : chromaMap;
        size_t bytes = plane == 0 ? width : width * 2;
        for (size_t y = 0; y < rows; y++) {
            const uint8_t *s = from + y * fromStride;
            uint8_t *d = to + y * toStride;
            for (size_t x = 0; x < bytes; x++)
                d[x] = map[s[x]];
        }
    }
}

CVPixelBufferRef RevenantConvertPixelBuffer(CVPixelBufferRef source, OSType format)
{
    OSType from = CVPixelBufferGetPixelFormatType(source);
    if (from == format)
        return (CVPixelBufferRef)CFRetain(source);
    BOOL fromBGRA = from == kCVPixelFormatType_32BGRA, toBGRA = format == kCVPixelFormatType_32BGRA;
    if (!((fromBGRA && RevenantIsBiPlanar(format)) || (RevenantIsBiPlanar(from) && toBGRA) || (RevenantIsBiPlanar(from) && RevenantIsBiPlanar(format))))
        return NULL;
    RevenantBuildTables();
    CVPixelBufferRef destination = NULL;
    if (CVPixelBufferCreate(kCFAllocatorDefault, CVPixelBufferGetWidth(source), CVPixelBufferGetHeight(source), format, NULL, &destination) != kCVReturnSuccess)
        return NULL;
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(destination, 0);
    if (fromBGRA)
        RevenantEncodeFromBGRA(source, destination, RevenantRangeOf(format));
    else if (toBGRA)
        RevenantDecodeToBGRA(source, destination, RevenantRangeOf(from));
    else
        RevenantRemapBiPlanar(source, destination, RevenantRangeOf(from), RevenantRangeOf(format));
    CVPixelBufferUnlockBaseAddress(destination, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    return destination;
}
