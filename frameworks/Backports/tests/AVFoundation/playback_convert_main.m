#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import "RevenantVideoCompositing.h"

static void RevenantFree(void *context, const void *base)
{
    free((void *)base);
}

static BOOL RevenantPlaneIs(CVPixelBufferRef buffer, size_t plane, size_t components, const uint8_t *expected)
{
    const uint8_t *base = CVPixelBufferGetBaseAddressOfPlane(buffer, plane);
    size_t stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, plane);
    for (size_t y = 0; y < CVPixelBufferGetHeightOfPlane(buffer, plane); y++)
        for (size_t x = 0; x < CVPixelBufferGetWidthOfPlane(buffer, plane); x++)
            for (size_t c = 0; c < components; c++)
                if (base[y * stride + x * components + c] != expected[c])
                    return NO;
    return YES;
}

static BOOL RevenantEncodes(size_t width, size_t height)
{
    uint8_t *pixels = malloc(width * height * 4);
    for (size_t i = 0; i < width * height; i++) {
        pixels[i * 4] = 200;
        pixels[i * 4 + 1] = 100;
        pixels[i * 4 + 2] = 50;
        pixels[i * 4 + 3] = 255;
    }
    CVPixelBufferRef source = NULL;
    CVPixelBufferCreateWithBytes(NULL, width, height, kCVPixelFormatType_32BGRA, pixels, width * 4, RevenantFree, NULL, NULL, &source);
    CVPixelBufferRef encoded = RevenantConvertPixelBuffer(source, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
    CVPixelBufferRelease(source);
    if (!encoded)
        return NO;
    CVPixelBufferLockBaseAddress(encoded, kCVPixelBufferLock_ReadOnly);
    const uint8_t luma[] = {99}, chroma[] = {179, 99};
    BOOL holds = RevenantPlaneIs(encoded, 0, 1, luma) && RevenantPlaneIs(encoded, 1, 2, chroma);
    if (!holds)
        printf("GOT %d %d %d\n", *(uint8_t *)CVPixelBufferGetBaseAddressOfPlane(encoded, 0),
               ((uint8_t *)CVPixelBufferGetBaseAddressOfPlane(encoded, 1))[0], ((uint8_t *)CVPixelBufferGetBaseAddressOfPlane(encoded, 1))[1]);
    CVPixelBufferUnlockBaseAddress(encoded, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferRelease(encoded);
    return holds;
}

static int RevenantByte(double value)
{
    return value < 0 ? 0 : value > 255 ? 255 : (int)value;
}

static const int RevenantToLuma[2][3] = {{66, 129, 25}, {77, 150, 29}};
static const int RevenantToCb[2][3] = {{-38, -74, 112}, {-43, -85, 128}};
static const int RevenantToCr[2][3] = {{112, -94, -18}, {128, -107, -21}};

static BOOL RevenantEncodedAsFormula(CVPixelBufferRef encoded, const uint8_t *pixels, size_t width, size_t height, int full)
{
    const uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(encoded, 0), *chroma = CVPixelBufferGetBaseAddressOfPlane(encoded, 1);
    size_t lumaStride = CVPixelBufferGetBytesPerRowOfPlane(encoded, 0), chromaStride = CVPixelBufferGetBytesPerRowOfPlane(encoded, 1);
    for (size_t y = 0; y < height; y += 2)
        for (size_t x = 0; x < width; x += 2) {
            double cb = 0, cr = 0, count = 0;
            for (size_t dy = y; dy < y + 2 && dy < height; dy++)
                for (size_t dx = x; dx < x + 2 && dx < width; dx++, count++) {
                    const uint8_t *p = pixels + (dy * width + dx) * 4;
                    const int *l = RevenantToLuma[full], *u = RevenantToCb[full], *v = RevenantToCr[full];
                    int expected = RevenantByte(floor((l[0] * p[2] + l[1] * p[1] + l[2] * p[0] + 128) / 256.0) + (full ? 0 : 16));
                    if (luma[dy * lumaStride + dx] != expected)
                        return NO;
                    cb += u[0] * p[2] + u[1] * p[1] + u[2] * p[0];
                    cr += v[0] * p[2] + v[1] * p[1] + v[2] * p[0];
                }
            const uint8_t *c = chroma + (y / 2) * chromaStride + x;
            if (c[0] != RevenantByte(floor(cb / (256 * count) + 0.5) + 128) || c[1] != RevenantByte(floor(cr / (256 * count) + 0.5) + 128))
                return NO;
        }
    return YES;
}

static BOOL RevenantDecodedAsFormula(CVPixelBufferRef decoded, CVPixelBufferRef encoded, size_t width, size_t height, int full)
{
    const uint8_t *out = CVPixelBufferGetBaseAddress(decoded);
    size_t stride = CVPixelBufferGetBytesPerRow(decoded);
    const uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(encoded, 0), *chroma = CVPixelBufferGetBaseAddressOfPlane(encoded, 1);
    size_t lumaStride = CVPixelBufferGetBytesPerRowOfPlane(encoded, 0), chromaStride = CVPixelBufferGetBytesPerRowOfPlane(encoded, 1);
    const int video[] = {298, 409, -100, -208, 516}, wide[] = {256, 359, -88, -183, 454};
    const int *f = full ? wide : video;
    for (size_t y = 0; y < height; y++)
        for (size_t x = 0; x < width; x++) {
            const uint8_t *c = chroma + (y / 2) * chromaStride + (x & ~(size_t)1), *p = out + y * stride + x * 4;
            int l = f[0] * (luma[y * lumaStride + x] - (full ? 0 : 16)) + 128, cb = c[0] - 128, cr = c[1] - 128;
            if (p[0] != RevenantByte(floor((l + f[4] * cb) / 256.0)) || p[1] != RevenantByte(floor((l + f[2] * cb + f[3] * cr) / 256.0))
                || p[2] != RevenantByte(floor((l + f[1] * cr) / 256.0)) || p[3] != 255)
                return NO;
        }
    return YES;
}

static BOOL RevenantFollowsFormula(BOOL extremes, BOOL decoding)
{
    uint32_t seed = 7;
    for (int full = 0; full < 2; full++)
        for (size_t width = 1; width <= 70; width++)
            for (size_t height = 1; height <= 5; height++) {
                uint8_t *pixels = malloc(width * height * 4);
                for (size_t i = 0; i < width * height * 4; i++) {
                    seed = seed * 1664525 + 1013904223;
                    pixels[i] = extremes ? ((seed >> 24) & 1 ? 255 : 0) : (uint8_t)(seed >> 24);
                }
                OSType format = full ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
                CVPixelBufferRef source = NULL;
                CVPixelBufferCreateWithBytes(NULL, width, height, kCVPixelFormatType_32BGRA, pixels, width * 4, NULL, NULL, NULL, &source);
                CVPixelBufferRef encoded = RevenantConvertPixelBuffer(source, format);
                CVPixelBufferLockBaseAddress(encoded, 0);
                BOOL holds;
                if (decoding) {
                    for (size_t plane = 0; plane < 2; plane++) {
                        uint8_t *base = CVPixelBufferGetBaseAddressOfPlane(encoded, plane);
                        size_t bytes = CVPixelBufferGetWidthOfPlane(encoded, plane) * (plane + 1);
                        for (size_t y = 0; y < CVPixelBufferGetHeightOfPlane(encoded, plane); y++)
                            for (size_t x = 0; x < bytes; x++) {
                                seed = seed * 1664525 + 1013904223;
                                base[y * CVPixelBufferGetBytesPerRowOfPlane(encoded, plane) + x] = extremes ? ((seed >> 24) & 1 ? 255 : 0) : (uint8_t)(seed >> 24);
                            }
                    }
                    CVPixelBufferRef decoded = RevenantConvertPixelBuffer(encoded, kCVPixelFormatType_32BGRA);
                    CVPixelBufferLockBaseAddress(decoded, kCVPixelBufferLock_ReadOnly);
                    holds = RevenantDecodedAsFormula(decoded, encoded, width, height, full);
                    CVPixelBufferUnlockBaseAddress(decoded, kCVPixelBufferLock_ReadOnly);
                    CVPixelBufferRelease(decoded);
                } else {
                    holds = RevenantEncodedAsFormula(encoded, pixels, width, height, full);
                }
                CVPixelBufferUnlockBaseAddress(encoded, 0);
                CVPixelBufferRelease(encoded);
                CVPixelBufferRelease(source);
                free(pixels);
                if (!holds) {
                    printf("GOT a difference at %zux%zu, range %d\n", width, height, full);
                    return NO;
                }
            }
    return YES;
}

int main(void)
{
    setlinebuf(stdout);
    printf("CHECK even_size %s\n", RevenantEncodes(6, 4) ? "yes" : "no");
    printf("CHECK odd_width %s\n", RevenantEncodes(5, 4) ? "yes" : "no");
    printf("CHECK odd_height %s\n", RevenantEncodes(6, 3) ? "yes" : "no");
    printf("CHECK odd_size %s\n", RevenantEncodes(5, 3) ? "yes" : "no");
    printf("CHECK encode_random %s\n", RevenantFollowsFormula(NO, NO) ? "yes" : "no");
    printf("CHECK encode_extremes %s\n", RevenantFollowsFormula(YES, NO) ? "yes" : "no");
    printf("CHECK decode_random %s\n", RevenantFollowsFormula(NO, YES) ? "yes" : "no");
    printf("CHECK decode_extremes %s\n", RevenantFollowsFormula(YES, YES) ? "yes" : "no");
    return 0;
}
