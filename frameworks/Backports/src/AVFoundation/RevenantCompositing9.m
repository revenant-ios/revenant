#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import "RevenantVideoCompositing.h"
#if defined(__ARM_NEON)
#include <arm_neon.h>
#endif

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

#if defined(__ARM_NEON)
typedef struct {
    int16_t lumaBase, luma, vr, ug, vg, ub;
} RevenantDecodeFactors;

static const RevenantDecodeFactors RevenantDecodeFactorsOf[2] = {
    {16, 298, 409, -100, -208, 516},
    {0, 256, 359, -88, -183, 454},
};

static inline __attribute__((always_inline)) uint8x16_t RevenantDecodeChannel(const int32x4_t luma[4], int32x4_t low, int32x4_t high)
{
    int32x4x2_t first = vzipq_s32(low, low), second = vzipq_s32(high, high);
    int16x8_t left = vcombine_s16(vrshrn_n_s32(vaddq_s32(luma[0], first.val[0]), 8), vrshrn_n_s32(vaddq_s32(luma[1], first.val[1]), 8));
    int16x8_t right = vcombine_s16(vrshrn_n_s32(vaddq_s32(luma[2], second.val[0]), 8), vrshrn_n_s32(vaddq_s32(luma[3], second.val[1]), 8));
    return vcombine_u8(vqmovun_s16(left), vqmovun_s16(right));
}

static size_t RevenantDecodeRow(const uint8_t *luma, const uint8_t *chroma, uint8_t *out, size_t width, int range)
{
    const RevenantDecodeFactors f = RevenantDecodeFactorsOf[range];
    const uint8x8_t lumaBase = vdup_n_u8((uint8_t)f.lumaBase), chromaBase = vdup_n_u8(128);
    size_t x = 0;
    for (; x + 16 <= width; x += 16) {
        __builtin_prefetch(luma + x + 128);
        __builtin_prefetch(chroma + x + 128);
        uint8x16_t y = vld1q_u8(luma + x);
        uint8x8x2_t c = vld2_u8(chroma + x);
        int16x8_t yLow = vreinterpretq_s16_u16(vsubl_u8(vget_low_u8(y), lumaBase));
        int16x8_t yHigh = vreinterpretq_s16_u16(vsubl_u8(vget_high_u8(y), lumaBase));
        int16x8_t cb = vreinterpretq_s16_u16(vsubl_u8(c.val[0], chromaBase));
        int16x8_t cr = vreinterpretq_s16_u16(vsubl_u8(c.val[1], chromaBase));
        int32x4_t ys[4] = {
            vmull_n_s16(vget_low_s16(yLow), f.luma), vmull_n_s16(vget_high_s16(yLow), f.luma),
            vmull_n_s16(vget_low_s16(yHigh), f.luma), vmull_n_s16(vget_high_s16(yHigh), f.luma),
        };
        uint8x16x4_t pixels;
        pixels.val[0] = RevenantDecodeChannel(ys, vmull_n_s16(vget_low_s16(cb), f.ub), vmull_n_s16(vget_high_s16(cb), f.ub));
        pixels.val[1] = RevenantDecodeChannel(ys,
                                              vmlal_n_s16(vmull_n_s16(vget_low_s16(cb), f.ug), vget_low_s16(cr), f.vg),
                                              vmlal_n_s16(vmull_n_s16(vget_high_s16(cb), f.ug), vget_high_s16(cr), f.vg));
        pixels.val[2] = RevenantDecodeChannel(ys, vmull_n_s16(vget_low_s16(cr), f.vr), vmull_n_s16(vget_high_s16(cr), f.vr));
        pixels.val[3] = vdupq_n_u8(255);
        vst4q_u8(out + x * 4, pixels);
    }
    return x;
}
#else
static size_t RevenantDecodeRow(const uint8_t *luma, const uint8_t *chroma, uint8_t *out, size_t width, int range)
{
    return 0;
}
#endif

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
        size_t done = RevenantDecodeRow(yRow, cRow, o, width, range);
        o += done * 4;
        for (size_t x = done; x < width; x++) {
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

typedef struct {
    const RevenantEncodeTable *table;
    const uint8_t *in;
    size_t inStride;
    uint8_t *luma;
    size_t lumaStride;
    uint8_t *chroma;
    size_t chromaStride;
    int32_t lumaOffset;
} RevenantEncodePlanes;

static inline __attribute__((always_inline)) void RevenantEncodeBlock(const RevenantEncodePlanes *e, size_t x, size_t y, size_t columns, size_t rows)
{
    const RevenantEncodeTable *t = e->table;
    int32_t uSum = 0, vSum = 0;
    for (size_t dy = 0; dy < rows; dy++) {
        const uint8_t *p = e->in + (y + dy) * e->inStride + x * 4;
        uint8_t *l = e->luma + (y + dy) * e->lumaStride + x;
        for (size_t dx = 0; dx < columns; dx++, p += 4) {
            int32_t b = p[0], g = p[1], r = p[2];
            l[dx] = RevenantClampByte(((t->yR[r] + t->yG[g] + t->yB[b] + 128) >> 8) + e->lumaOffset);
            uSum += t->uR[r] + t->uG[g] + t->uB[b];
            vSum += t->vR[r] + t->vG[g] + t->vB[b];
        }
    }
    int shift = 6 + (int)columns + (int)rows;
    int32_t half = 1 << (shift - 1);
    uint8_t *c = e->chroma + (y >> 1) * e->chromaStride + x;
    c[0] = RevenantClampByte(((uSum + half) >> shift) + 128);
    c[1] = RevenantClampByte(((vSum + half) >> shift) + 128);
}

#if defined(__ARM_NEON)
typedef struct {
    uint8_t yR, yG, yB, lumaOffset;
    int16_t uR, uG, uB, vR, vG, vB;
} RevenantEncodeFactors;

static const RevenantEncodeFactors RevenantEncodeFactorsOf[2] = {
    {66, 129, 25, 16, -38, -74, 112, 112, -94, -18},
    {77, 150, 29, 0, -43, -85, 128, 128, -107, -21},
};

static inline __attribute__((always_inline)) void RevenantEncodeLuma(uint8x16x4_t p, const RevenantEncodeFactors *f, uint8_t *out)
{
    const uint8x8_t red = vdup_n_u8(f->yR), green = vdup_n_u8(f->yG), blue = vdup_n_u8(f->yB);
    uint16x8_t low = vmlal_u8(vmlal_u8(vmull_u8(vget_low_u8(p.val[2]), red), vget_low_u8(p.val[1]), green), vget_low_u8(p.val[0]), blue);
    uint16x8_t high = vmlal_u8(vmlal_u8(vmull_u8(vget_high_u8(p.val[2]), red), vget_high_u8(p.val[1]), green), vget_high_u8(p.val[0]), blue);
    vst1q_u8(out, vaddq_u8(vcombine_u8(vrshrn_n_u16(low, 8), vrshrn_n_u16(high, 8)), vdupq_n_u8(f->lumaOffset)));
}

static inline __attribute__((always_inline)) uint8x8_t RevenantEncodeChroma(int16x8_t r, int16x8_t g, int16x8_t b, int16_t red, int16_t green, int16_t blue)
{
    int32x4_t low = vmlal_n_s16(vmlal_n_s16(vmull_n_s16(vget_low_s16(r), red), vget_low_s16(g), green), vget_low_s16(b), blue);
    int32x4_t high = vmlal_n_s16(vmlal_n_s16(vmull_n_s16(vget_high_s16(r), red), vget_high_s16(g), green), vget_high_s16(b), blue);
    return vqmovun_s16(vaddq_s16(vcombine_s16(vrshrn_n_s32(low, 10), vrshrn_n_s32(high, 10)), vdupq_n_s16(128)));
}

static size_t RevenantEncodeRows(const RevenantEncodePlanes *e, size_t y, size_t width, int range)
{
    const RevenantEncodeFactors f = RevenantEncodeFactorsOf[range];
    const uint8_t *first = e->in + y * e->inStride, *second = first + e->inStride;
    uint8_t *luma = e->luma + y * e->lumaStride, *chroma = e->chroma + (y >> 1) * e->chromaStride;
    size_t x = 0;
    for (; x + 16 <= width; x += 16) {
        __builtin_prefetch(first + x * 4 + 256);
        __builtin_prefetch(first + x * 4 + 288);
        __builtin_prefetch(second + x * 4 + 256);
        __builtin_prefetch(second + x * 4 + 288);
        uint8x16x4_t top = vld4q_u8(first + x * 4), bottom = vld4q_u8(second + x * 4);
        RevenantEncodeLuma(top, &f, luma + x);
        RevenantEncodeLuma(bottom, &f, luma + e->lumaStride + x);
        int16x8_t b = vreinterpretq_s16_u16(vpadalq_u8(vpaddlq_u8(top.val[0]), bottom.val[0]));
        int16x8_t g = vreinterpretq_s16_u16(vpadalq_u8(vpaddlq_u8(top.val[1]), bottom.val[1]));
        int16x8_t r = vreinterpretq_s16_u16(vpadalq_u8(vpaddlq_u8(top.val[2]), bottom.val[2]));
        uint8x8x2_t pairs;
        pairs.val[0] = RevenantEncodeChroma(r, g, b, f.uR, f.uG, f.uB);
        pairs.val[1] = RevenantEncodeChroma(r, g, b, f.vR, f.vG, f.vB);
        vst2_u8(chroma + x, pairs);
    }
    return x;
}
#else
static size_t RevenantEncodeRows(const RevenantEncodePlanes *e, size_t y, size_t width, int range)
{
    return 0;
}
#endif

static void RevenantEncodeFromBGRA(CVPixelBufferRef source, CVPixelBufferRef destination, int range)
{
    size_t width = CVPixelBufferGetWidth(source), height = CVPixelBufferGetHeight(source);
    size_t evenWidth = width & ~(size_t)1, evenHeight = height & ~(size_t)1;
    const RevenantEncodePlanes planes = {
        &RevenantEncodeTables[range],
        CVPixelBufferGetBaseAddress(source), CVPixelBufferGetBytesPerRow(source),
        CVPixelBufferGetBaseAddressOfPlane(destination, 0), CVPixelBufferGetBytesPerRowOfPlane(destination, 0),
        CVPixelBufferGetBaseAddressOfPlane(destination, 1), CVPixelBufferGetBytesPerRowOfPlane(destination, 1),
        range ? 0 : 16,
    };
    for (size_t y = 0; y < evenHeight; y += 2) {
        for (size_t x = RevenantEncodeRows(&planes, y, evenWidth, range); x < evenWidth; x += 2)
            RevenantEncodeBlock(&planes, x, y, 2, 2);
        if (evenWidth < width)
            RevenantEncodeBlock(&planes, evenWidth, y, 1, 2);
    }
    if (evenHeight < height) {
        for (size_t x = 0; x < evenWidth; x += 2)
            RevenantEncodeBlock(&planes, x, evenHeight, 2, 1);
        if (evenWidth < width)
            RevenantEncodeBlock(&planes, evenWidth, evenHeight, 1, 1);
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
