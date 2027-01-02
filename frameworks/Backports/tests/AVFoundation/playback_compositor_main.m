#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

static NSLock *RevenantEventLock;
static NSMutableArray *RevenantEvents;
static NSInteger RevenantCompositorsMade;
static BOOL RevenantFailTimes;

static void RevenantNote(NSString *event)
{
    [RevenantEventLock lock];
    [RevenantEvents addObject:event];
    [RevenantEventLock unlock];
}

static NSUInteger RevenantCount(NSString *prefix)
{
    NSUInteger count = 0;
    [RevenantEventLock lock];
    for (NSString *event in RevenantEvents)
        if ([event hasPrefix:prefix])
            count++;
    [RevenantEventLock unlock];
    return count;
}

@interface RevenantInvertCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantInvertCompositor

- (instancetype)init
{
    if ((self = [super init]))
        RevenantCompositorsMade++;
    return self;
}

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
    RevenantNote([NSString stringWithFormat:@"context %.0fx%.0f", newRenderContext.size.width, newRenderContext.size.height]);
}

- (void)cancelAllPendingVideoCompositionRequests
{
    RevenantNote(@"cancel");
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    RevenantNote([NSString stringWithFormat:@"request %.2f", CMTimeGetSeconds(request.compositionTime)]);
    if (RevenantFailTimes && CMTimeGetSeconds(request.compositionTime) > 0.9 && CMTimeGetSeconds(request.compositionTime) < 1.1) {
        [request finishWithError:[NSError errorWithDomain:@"RevenantCheck" code:7 userInfo:nil]];
        return;
    }
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRef output = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(output, 0);
    size_t width = CVPixelBufferGetWidth(output), height = CVPixelBufferGetHeight(output);
    uint8_t *from = CVPixelBufferGetBaseAddress(source), *to = CVPixelBufferGetBaseAddress(output);
    size_t fromStride = CVPixelBufferGetBytesPerRow(source), toStride = CVPixelBufferGetBytesPerRow(output);
    for (size_t y = 0; y < height; y++)
        for (size_t x = 0; x < width; x++)
            for (int c = 0; c < 3; c++)
                to[y * toStride + x * 4 + c] = 255 - from[y * fromStride + x * 4 + c];
    CVPixelBufferUnlockBaseAddress(output, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:output];
    CFRelease(output);
}

@end

@interface RevenantOtherCompositor : RevenantInvertCompositor
@end

@implementation RevenantOtherCompositor
@end

@interface RevenantSlowStartCompositor : RevenantInvertCompositor
@end

@implementation RevenantSlowStartCompositor

- (instancetype)init
{
    [NSThread sleepForTimeInterval:0.5];
    return [super init];
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
    RevenantNote(@"slow context");
}

@end

@interface RevenantCheckInstruction : NSObject <AVVideoCompositionInstruction>
@property (nonatomic, assign) CMTimeRange timeRange;
@property (nonatomic, assign) CMPersistentTrackID trackID;
@end

@implementation RevenantCheckInstruction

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

static AVMutableVideoComposition *RevenantComposition(AVAsset *asset, Class compositor, CGSize size)
{
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = size;
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = compositor;
    RevenantCheckInstruction *instruction = [[RevenantCheckInstruction alloc] init];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.trackID = track.trackID;
    composition.instructions = @[instruction];
    return composition;
}

static void RevenantPump(NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

static BOOL RevenantWait(BOOL (^condition)(void), NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!condition() && [end timeIntervalSinceNow] > 0)
        RevenantPump(0.01);
    return condition();
}

static CVPixelBufferRef RevenantFrameAt(AVPlayer *player, AVPlayerItemVideoOutput *output, double seconds)
{
    __block BOOL sought = NO;
    [player seekToTime:CMTimeMakeWithSeconds(seconds, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero
     completionHandler:^(BOOL finished) { sought = finished; }];
    RevenantWait(^BOOL{ return sought; }, 5);
    CMTime time = CMTimeMakeWithSeconds(seconds, 600);
    RevenantWait(^BOOL{ return [output hasNewPixelBufferForItemTime:time]; }, 5);
    return [output copyPixelBufferForItemTime:time itemTimeForDisplay:NULL];
}

static BOOL RevenantInvertedEqual(CVPixelBufferRef composed, CVPixelBufferRef plain)
{
    if (!composed || !plain)
        return NO;
    CVPixelBufferLockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    BOOL equal = CVPixelBufferGetWidth(composed) == CVPixelBufferGetWidth(plain)
        && CVPixelBufferGetHeight(composed) == CVPixelBufferGetHeight(plain);
    size_t width = CVPixelBufferGetWidth(plain), height = CVPixelBufferGetHeight(plain);
    uint8_t *a = CVPixelBufferGetBaseAddress(composed), *b = CVPixelBufferGetBaseAddress(plain);
    size_t strideA = CVPixelBufferGetBytesPerRow(composed), strideB = CVPixelBufferGetBytesPerRow(plain);
    for (size_t y = 0; equal && y < height; y++)
        for (size_t x = 0; equal && x < width; x++)
            for (int c = 0; c < 3; c++)
                if (a[y * strideA + x * 4 + c] != 255 - b[y * strideB + x * 4 + c]) {
                    equal = NO;
                    break;
                }
    CVPixelBufferUnlockBaseAddress(plain, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(composed, kCVPixelBufferLock_ReadOnly);
    return equal;
}

static BOOL RevenantSameFrame(CVPixelBufferRef first, CVPixelBufferRef second)
{
    if (!first || !second)
        return NO;
    CVPixelBufferLockBaseAddress(first, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(second, kCVPixelBufferLock_ReadOnly);
    BOOL same = CVPixelBufferGetWidth(first) == CVPixelBufferGetWidth(second)
        && CVPixelBufferGetHeight(first) == CVPixelBufferGetHeight(second)
        && memcmp(CVPixelBufferGetBaseAddress(first), CVPixelBufferGetBaseAddress(second),
                  CVPixelBufferGetBytesPerRow(second) * CVPixelBufferGetHeight(second)) == 0;
    CVPixelBufferUnlockBaseAddress(second, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferUnlockBaseAddress(first, kCVPixelBufferLock_ReadOnly);
    return same;
}

static void RevenantCheck(const char *name, BOOL value)
{
    printf("CHECK %s %s\n", name, value ? "yes" : "no");
}

static void RevenantWriteMovie(NSURL *url)
{
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @320, AVVideoHeightKey: @240}];
    input.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int frame = 0; frame < 48; frame++) {
        while (!input.readyForMoreMediaData)
            [NSThread sleepForTimeInterval:0.001];
        CVPixelBufferRef buffer = NULL;
        CVPixelBufferCreate(NULL, 320, 240, kCVPixelFormatType_32BGRA, NULL, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
        size_t stride = CVPixelBufferGetBytesPerRow(buffer);
        for (int y = 0; y < 240; y++)
            for (int x = 0; x < 320; x++) {
                uint8_t *p = base + y * stride + x * 4;
                p[0] = (uint8_t)(x * 255 / 319);
                p[1] = (uint8_t)(y * 255 / 239);
                p[2] = (uint8_t)(frame * 5);
                p[3] = 255;
            }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 12)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC));
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    RevenantEventLock = [[NSLock alloc] init];
    RevenantEvents = [NSMutableArray array];
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        if (![[NSFileManager defaultManager] fileExistsAtPath:url.path])
            RevenantWriteMovie(url);
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [item addOutput:output];
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        AVPlayerItem *plainItem = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayerItemVideoOutput *plainOutput = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [plainItem addOutput:plainOutput];
        AVPlayer *plainPlayer = [AVPlayer playerWithPlayerItem:plainItem];

        item.videoComposition = RevenantComposition(asset, [RevenantInvertCompositor class], CGSizeMake(320, 240));
        RevenantCheck("composition_installed", item.videoComposition != nil);
        RevenantCheck("composition_class_kept", item.videoComposition.customVideoCompositorClass == [RevenantInvertCompositor class]);
        RevenantCheck("context_on_set", RevenantWait(^BOOL{ return RevenantCount(@"context ") > 0; }, 5));
        RevenantWait(^BOOL{ return item.status == AVPlayerItemStatusReadyToPlay; }, 10);
        RevenantCheck("item_ready", item.status == AVPlayerItemStatusReadyToPlay);

        CVPixelBufferRef composed = RevenantFrameAt(player, output, 0.5);
        CVPixelBufferRef plain = RevenantFrameAt(plainPlayer, plainOutput, 0.5);
        RevenantCheck("paused_frame_inverted", RevenantInvertedEqual(composed, plain));
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        NSUInteger before = RevenantCount(@"request ");
        [player play];
        RevenantPump(1.0);
        [player pause];
        RevenantCheck("requests_while_playing", RevenantCount(@"request ") > before);
        RevenantPump(0.25);
        NSUInteger atPause = RevenantCount(@"request ");
        RevenantPump(0.5);
        RevenantCheck("no_requests_while_paused", RevenantCount(@"request ") == atPause);

        NSUInteger cancels = RevenantCount(@"cancel");
        composed = RevenantFrameAt(player, output, 0.2);
        plain = RevenantFrameAt(plainPlayer, plainOutput, 0.2);
        RevenantCheck("seek_cancels_pending", RevenantCount(@"cancel") > cancels);
        RevenantCheck("seeked_frame_inverted", RevenantInvertedEqual(composed, plain));
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);

        item.videoComposition = RevenantComposition(asset, [RevenantSlowStartCompositor class], CGSizeMake(320, 240));
        composed = RevenantFrameAt(player, output, 2.0);
        if (composed) CVBufferRelease(composed);
        composed = RevenantFrameAt(player, output, 1.0);
        if (composed) CVBufferRelease(composed);
        RevenantCheck("replacement_survives_a_seek", RevenantWait(^BOOL{ return RevenantCount(@"slow context") > 0; }, 5));

        NSUInteger contexts = RevenantCount(@"context ");
        item.videoComposition = RevenantComposition(asset, [RevenantOtherCompositor class], CGSizeMake(160, 120));
        RevenantCheck("context_on_resize", RevenantWait(^BOOL{ return RevenantCount(@"context ") > contexts; }, 5));
        NSUInteger requests = RevenantCount(@"request ");
        [player play];
        RevenantPump(0.5);
        [player pause];
        RevenantCheck("replacement_class_used", RevenantCount(@"request ") > requests && RevenantCompositorsMade >= 2);
        composed = RevenantFrameAt(player, output, 0.5);
        RevenantCheck("resized_output_is_render_size", composed && CVPixelBufferGetWidth(composed) == 160 && CVPixelBufferGetHeight(composed) == 120);
        if (composed) CVBufferRelease(composed);

        item.videoComposition = nil;
        composed = RevenantFrameAt(player, output, 0.5);
        plain = RevenantFrameAt(plainPlayer, plainOutput, 0.5);
        RevenantCheck("removed_composition_is_plain", RevenantSameFrame(composed, plain));
        if (composed) CVBufferRelease(composed);
        if (plain) CVBufferRelease(plain);
    }
    return 0;
}
