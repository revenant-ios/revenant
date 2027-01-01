#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#include <signal.h>
#include <unistd.h>
#include <stdlib.h>

static void RevenantCheck(const char *name, BOOL value)
{
    printf("CHECK %s %s\n", name, value ? "yes" : "no");
}

static void RevenantWatchdog(int signal)
{
    printf("CHECK watchdog no\n");
    _exit(1);
}

static void RevenantPump(NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
}

static BOOL RevenantWait(BOOL (^condition)(void), NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!condition() && [end timeIntervalSinceNow] > 0)
        RevenantPump(0.01);
    return condition();
}

@interface RevenantPassCompositor : NSObject <AVVideoCompositing>
- (OSType)passFormat;
@end

@implementation RevenantPassCompositor

- (OSType)passFormat
{
    return kCVPixelFormatType_32BGRA;
}

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @([self passFormat])};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @([self passFormat])};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRef output = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(output, 0);
    size_t planes = CVPixelBufferIsPlanar(source) ? CVPixelBufferGetPlaneCount(source) : 1;
    for (size_t plane = 0; plane < planes; plane++) {
        BOOL planar = CVPixelBufferIsPlanar(source);
        uint8_t *from = planar ? CVPixelBufferGetBaseAddressOfPlane(source, plane) : CVPixelBufferGetBaseAddress(source);
        uint8_t *to = planar ? CVPixelBufferGetBaseAddressOfPlane(output, plane) : CVPixelBufferGetBaseAddress(output);
        size_t fromStride = planar ? CVPixelBufferGetBytesPerRowOfPlane(source, plane) : CVPixelBufferGetBytesPerRow(source);
        size_t toStride = planar ? CVPixelBufferGetBytesPerRowOfPlane(output, plane) : CVPixelBufferGetBytesPerRow(output);
        size_t rows = planar ? CVPixelBufferGetHeightOfPlane(source, plane) : CVPixelBufferGetHeight(source);
        for (size_t y = 0; y < rows; y++)
            memcpy(to + y * toStride, from + y * fromStride, fromStride < toStride ? fromStride : toStride);
    }
    CVPixelBufferUnlockBaseAddress(output, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:output];
    CFRelease(output);
}

@end

@interface RevenantPass420 : RevenantPassCompositor
@end

@implementation RevenantPass420

- (OSType)passFormat
{
    return kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
}

@end

@interface RevenantPassBGRAtoYUV : RevenantPassCompositor
@end

@implementation RevenantPassBGRAtoYUV

- (OSType)passFormat
{
    return kCVPixelFormatType_32BGRA;
}

@end

@interface RevenantLumaInvert : NSObject <AVVideoCompositing>
@end

@implementation RevenantLumaInvert

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRef output = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(output, 0);
    for (size_t plane = 0; plane < 2; plane++) {
        size_t rows = CVPixelBufferGetHeight(output) >> plane, bytes = CVPixelBufferGetWidth(output) >> plane;
        if (plane == 1)
            bytes *= 2;
        uint8_t *from = CVPixelBufferGetBaseAddressOfPlane(source, plane), *to = CVPixelBufferGetBaseAddressOfPlane(output, plane);
        size_t fromStride = CVPixelBufferGetBytesPerRowOfPlane(source, plane), toStride = CVPixelBufferGetBytesPerRowOfPlane(output, plane);
        for (size_t y = 0; y < rows; y++)
            for (size_t x = 0; x < bytes; x++)
                to[y * toStride + x] = plane == 0 ? 255 - from[y * fromStride + x] : from[y * fromStride + x];
    }
    CVPixelBufferUnlockBaseAddress(output, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:output];
    CFRelease(output);
}

@end

@interface RevenantLumaToGray : NSObject <AVVideoCompositing>
@end

@implementation RevenantLumaToGray

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRef output = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(output, 0);
    uint8_t *luma = CVPixelBufferGetBaseAddressOfPlane(source, 0), *to = CVPixelBufferGetBaseAddress(output);
    size_t lumaStride = CVPixelBufferGetBytesPerRowOfPlane(source, 0), toStride = CVPixelBufferGetBytesPerRow(output);
    for (size_t y = 0; y < CVPixelBufferGetHeight(output); y++)
        for (size_t x = 0; x < CVPixelBufferGetWidth(output); x++) {
            uint8_t value = luma[y * lumaStride + x];
            uint8_t *p = to + y * toStride + x * 4;
            p[0] = value;
            p[1] = value;
            p[2] = value;
            p[3] = 255;
        }
    CVPixelBufferUnlockBaseAddress(output, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:output];
    CFRelease(output);
}

@end

@interface RevenantFormatInstruction : NSObject <AVVideoCompositionInstruction>
@property (nonatomic, assign) CMTimeRange timeRange;
@property (nonatomic, assign) CMPersistentTrackID trackID;
@end

@implementation RevenantFormatInstruction

- (BOOL)enablePostProcessing
{
    return NO;
}

- (BOOL)containsTweening
{
    return NO;
}

- (NSArray *)requiredSourceTrackIDs
{
    return @[@(self.trackID)];
}

- (CMPersistentTrackID)passthroughTrackID
{
    return kCMPersistentTrackID_Invalid;
}

@end

static AVMutableVideoComposition *RevenantComposition(AVAsset *asset, Class compositor)
{
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = track.naturalSize;
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = compositor;
    RevenantFormatInstruction *instruction = [[RevenantFormatInstruction alloc] init];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.trackID = track.trackID;
    composition.instructions = @[instruction];
    return composition;
}

static CVPixelBufferRef RevenantFrameAt(AVPlayer *player, AVPlayerItemVideoOutput *output, double seconds)
{
    CMTime time = CMTimeMakeWithSeconds(seconds, 600);
    __block BOOL sought = NO;
    [player seekToTime:time toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero completionHandler:^(BOOL finished) { sought = finished; }];
    RevenantWait(^BOOL{ return sought; }, 5);
    RevenantWait(^BOOL{ return [output hasNewPixelBufferForItemTime:time]; }, 5);
    return [output copyPixelBufferForItemTime:time itemTimeForDisplay:NULL];
}

static BOOL RevenantSamplesEqual(CVPixelBufferRef composed, CVPixelBufferRef plain)
{
    if (!composed || !plain)
        return NO;
    CVPixelBufferLockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    BOOL equal = CVPixelBufferGetWidth(composed) == CVPixelBufferGetWidth(plain)
        && CVPixelBufferGetHeight(composed) == CVPixelBufferGetHeight(plain)
        && CVPixelBufferGetPixelFormatType(composed) == CVPixelBufferGetPixelFormatType(plain);
    size_t width = CVPixelBufferGetWidth(plain), height = CVPixelBufferGetHeight(plain);
    uint8_t *a = CVPixelBufferGetBaseAddressOfPlane(composed, 0), *b = CVPixelBufferGetBaseAddressOfPlane(plain, 0);
    size_t strideA = CVPixelBufferGetBytesPerRowOfPlane(composed, 0), strideB = CVPixelBufferGetBytesPerRowOfPlane(plain, 0);
    for (size_t y = 0; equal && y < height; y += 5)
        for (size_t x = 0; equal && x < width; x += 7)
            if (a[y * strideA + x] != 255 - b[y * strideB + x])
                equal = NO;
    CVPixelBufferUnlockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    return equal;
}

static BOOL RevenantGrayMatchesLuma(CVPixelBufferRef composed, CVPixelBufferRef plain)
{
    if (!composed || !plain || CVPixelBufferGetPixelFormatType(composed) != kCVPixelFormatType_32BGRA)
        return NO;
    CVPixelBufferLockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    BOOL equal = YES;
    size_t width = CVPixelBufferGetWidth(plain), height = CVPixelBufferGetHeight(plain);
    uint8_t *a = CVPixelBufferGetBaseAddress(composed), *b = CVPixelBufferGetBaseAddressOfPlane(plain, 0);
    size_t strideA = CVPixelBufferGetBytesPerRow(composed), strideB = CVPixelBufferGetBytesPerRowOfPlane(plain, 0);
    for (size_t y = 0; equal && y < height; y += 5)
        for (size_t x = 0; equal && x < width; x += 7) {
            uint8_t *p = a + y * strideA + x * 4;
            if (p[0] != b[y * strideB + x] || p[1] != b[y * strideB + x] || p[2] != b[y * strideB + x])
                equal = NO;
        }
    CVPixelBufferUnlockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    return equal;
}

static double RevenantMeanBGR(CVPixelBufferRef buffer)
{
    CVPixelBufferLockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    double sum = 0;
    size_t count = 0;
    uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
    size_t stride = CVPixelBufferGetBytesPerRow(buffer);
    for (size_t y = 0; y < CVPixelBufferGetHeight(buffer); y += 5)
        for (size_t x = 0; x < CVPixelBufferGetWidth(buffer); x += 7)
            for (int c = 0; c < 3; c++) {
                sum += base[y * stride + x * 4 + c];
                count++;
            }
    CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    return sum / count;
}

static double RevenantMeanLuma(CVPixelBufferRef buffer)
{
    CVPixelBufferLockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    double sum = 0;
    size_t count = 0;
    uint8_t *base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0);
    size_t stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0);
    for (size_t y = 0; y < CVPixelBufferGetHeight(buffer); y += 5)
        for (size_t x = 0; x < CVPixelBufferGetWidth(buffer); x += 7) {
            sum += base[y * stride + x];
            count++;
        }
    CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    return sum / count;
}

static double RevenantMeanDifference(CVPixelBufferRef a, CVPixelBufferRef b)
{
    if (!a || !b || CVPixelBufferGetPixelFormatType(a) != CVPixelBufferGetPixelFormatType(b)
        || CVPixelBufferGetWidth(a) != CVPixelBufferGetWidth(b) || CVPixelBufferGetHeight(a) != CVPixelBufferGetHeight(b))
        return 255;
    CVPixelBufferLockBaseAddress(a, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
    BOOL planar = CVPixelBufferIsPlanar(a);
    size_t planes = planar ? CVPixelBufferGetPlaneCount(a) : 1;
    double sum = 0;
    size_t count = 0;
    for (size_t plane = 0; plane < planes; plane++) {
        uint8_t *p = planar ? CVPixelBufferGetBaseAddressOfPlane(a, plane) : CVPixelBufferGetBaseAddress(a);
        uint8_t *q = planar ? CVPixelBufferGetBaseAddressOfPlane(b, plane) : CVPixelBufferGetBaseAddress(b);
        size_t pStride = planar ? CVPixelBufferGetBytesPerRowOfPlane(a, plane) : CVPixelBufferGetBytesPerRow(a);
        size_t qStride = planar ? CVPixelBufferGetBytesPerRowOfPlane(b, plane) : CVPixelBufferGetBytesPerRow(b);
        size_t rows = planar ? CVPixelBufferGetHeightOfPlane(a, plane) : CVPixelBufferGetHeight(a);
        size_t bytes = planar ? CVPixelBufferGetWidthOfPlane(a, plane) * (plane == 0 ? 1 : 2) : CVPixelBufferGetWidth(a) * 4;
        for (size_t y = 0; y < rows; y++)
            for (size_t x = 0; x < bytes; x++) {
                sum += abs((int)p[y * pStride + x] - (int)q[y * qStride + x]);
                count++;
            }
    }
    CVPixelBufferUnlockBaseAddress(b, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(a, kCVPixelBufferLock_ReadOnly);
    return sum / count;
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    signal(SIGALRM, RevenantWatchdog);
    alarm(150);
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];

        AVPlayerItem *lumaItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *lumaOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)}];
        [lumaItem addOutput:lumaOutput];
        AVPlayer *lumaPlayer = [AVPlayer playerWithPlayerItem:lumaItem];
        lumaItem.videoComposition = RevenantComposition(asset, [RevenantLumaInvert class]);
        AVPlayerItem *plainItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *plainOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)}];
        [plainItem addOutput:plainOutput];
        AVPlayer *plainPlayer = [AVPlayer playerWithPlayerItem:plainItem];
        RevenantWait(^BOOL{ return lumaItem.status == AVPlayerItemStatusReadyToPlay; }, 10);

        CVPixelBufferRef composed = RevenantFrameAt(lumaPlayer, lumaOutput, 0.5);
        CVPixelBufferRef plain = RevenantFrameAt(plainPlayer, plainOutput, 0.5);
        RevenantCheck("ready_with_420v_source_and_render", lumaItem.status == AVPlayerItemStatusReadyToPlay && lumaItem.error == nil);
        RevenantCheck("420v_output_is_the_render_format", composed && CVPixelBufferGetPixelFormatType(composed) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange);
        RevenantCheck("420v_luma_is_inverted", RevenantSamplesEqual(composed, plain));
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        AVPlayerItem *grayItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *grayOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [grayItem addOutput:grayOutput];
        AVPlayer *grayPlayer = [AVPlayer playerWithPlayerItem:grayItem];
        grayItem.videoComposition = RevenantComposition(asset, [RevenantLumaToGray class]);
        AVPlayerItem *fullItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *fullOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)}];
        [fullItem addOutput:fullOutput];
        AVPlayer *fullPlayer = [AVPlayer playerWithPlayerItem:fullItem];
        RevenantWait(^BOOL{ return grayItem.status == AVPlayerItemStatusReadyToPlay; }, 10);
        composed = RevenantFrameAt(grayPlayer, grayOutput, 0.5);
        plain = RevenantFrameAt(fullPlayer, fullOutput, 0.5);
        RevenantCheck("420f_source_to_bgra_render_is_luma", RevenantGrayMatchesLuma(composed, plain));
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        AVPlayerItem *bgraItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *bgraOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [bgraItem addOutput:bgraOutput];
        AVPlayer *bgraPlayer = [AVPlayer playerWithPlayerItem:bgraItem];
        bgraItem.videoComposition = RevenantComposition(asset, [RevenantLumaInvert class]);
        AVPlayerItem *referenceItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *referenceOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [referenceItem addOutput:referenceOutput];
        AVPlayer *referencePlayer = [AVPlayer playerWithPlayerItem:referenceItem];
        RevenantWait(^BOOL{ return bgraItem.status == AVPlayerItemStatusReadyToPlay; }, 10);
        composed = RevenantFrameAt(bgraPlayer, bgraOutput, 0.5);
        plain = RevenantFrameAt(referencePlayer, referenceOutput, 0.5);
        double sum = RevenantMeanBGR(composed) + RevenantMeanBGR(plain);
        RevenantCheck("bgra_output_of_420v_render_is_inverted_luma", composed && CVPixelBufferGetPixelFormatType(composed) == kCVPixelFormatType_32BGRA
                      && sum > 215 && sum < 295);
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        AVPlayerItem *decodeItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *decodeOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [decodeItem addOutput:decodeOutput];
        AVPlayer *decodePlayer = [AVPlayer playerWithPlayerItem:decodeItem];
        decodeItem.videoComposition = RevenantComposition(asset, [RevenantPass420 class]);
        AVPlayerItem *decodeReference = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *decodeReferenceOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [decodeReference addOutput:decodeReferenceOutput];
        AVPlayer *decodeReferencePlayer = [AVPlayer playerWithPlayerItem:decodeReference];
        RevenantWait(^BOOL{ return decodeItem.status == AVPlayerItemStatusReadyToPlay; }, 10);
        composed = RevenantFrameAt(decodePlayer, decodeOutput, 0.5);
        plain = RevenantFrameAt(decodeReferencePlayer, decodeReferenceOutput, 0.5);
        RevenantCheck("bgra_from_420v_matches_apple_mean_within_3", RevenantMeanDifference(composed, plain) <= 3);
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        AVPlayerItem *encodeItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *encodeOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)}];
        [encodeItem addOutput:encodeOutput];
        AVPlayer *encodePlayer = [AVPlayer playerWithPlayerItem:encodeItem];
        encodeItem.videoComposition = RevenantComposition(asset, [RevenantPassBGRAtoYUV class]);
        AVPlayerItem *encodeReference = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *encodeReferenceOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)}];
        [encodeReference addOutput:encodeReferenceOutput];
        AVPlayer *encodeReferencePlayer = [AVPlayer playerWithPlayerItem:encodeReference];
        RevenantWait(^BOOL{ return encodeItem.status == AVPlayerItemStatusReadyToPlay; }, 10);
        composed = RevenantFrameAt(encodePlayer, encodeOutput, 0.5);
        plain = RevenantFrameAt(encodeReferencePlayer, encodeReferenceOutput, 0.5);
        RevenantCheck("backport_420v_from_bgra_matches_plain_mean_within_2", RevenantMeanDifference(composed, plain) <= 2);
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);
    }
    return 0;
}
