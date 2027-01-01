#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>
#include <signal.h>
#include <unistd.h>
#include <math.h>

static volatile int64_t RevenantPassRequests;
static volatile int RevenantSlowCallsOnMain;

static void RevenantCheck(const char *name, BOOL value)
{
    printf("CHECK %s %s\n", name, value ? "yes" : "no");
}

static void RevenantWatchdog(int signal)
{
    printf("CHECK watchdog no\n");
    _exit(1);
}

static void RevenantPump(NSTimeInterval seconds, NSString *mode)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:mode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
}

static BOOL RevenantWait(BOOL (^condition)(void), NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!condition() && [end timeIntervalSinceNow] > 0)
        RevenantPump(0.01, NSDefaultRunLoopMode);
    return condition();
}

@interface RevenantPassCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantPassCompositor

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
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    @synchronized ([RevenantPassCompositor class]) {
        RevenantPassRequests++;
    }
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    [request finishWithComposedVideoFrame:source];
}

@end

static NSLock *RevenantFlightLock;
static NSInteger RevenantFlightNow;
static NSInteger RevenantFlightMax;
static NSMutableArray *RevenantFlightStarts;

@interface RevenantDelayedPassCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantDelayedPassCompositor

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
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    double seconds = CMTimeGetSeconds(request.compositionTime);
    BOOL slow = (seconds > 2.95 && seconds < 3.05);
    [RevenantFlightLock lock];
    RevenantFlightNow++;
    if (RevenantFlightNow > RevenantFlightMax)
        RevenantFlightMax = RevenantFlightNow;
    [RevenantFlightStarts addObject:[NSNumber numberWithDouble:seconds]];
    [RevenantFlightLock unlock];
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRetain(source);
    dispatch_queue_t queue = dispatch_queue_create("revenant.check.delayed", DISPATCH_QUEUE_SERIAL);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((slow ? 0.8 : 0.1) * NSEC_PER_SEC)), queue, ^{
        [request finishWithComposedVideoFrame:source];
        CVPixelBufferRelease(source);
        [RevenantFlightLock lock];
        RevenantFlightNow--;
        [RevenantFlightLock unlock];
    });
}

@end

@interface RevenantPass420Compositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantPass420Compositor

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
    [request finishWithComposedVideoFrame:source];
}

@end

@interface RevenantRefusingCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantRefusingCompositor

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_422YpCbCr8)};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_422YpCbCr8)};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    [request finishWithError:[NSError errorWithDomain:@"RevenantCheck" code:1 userInfo:nil]];
}

@end

@interface RevenantSlowAsset : AVURLAsset
@end

@implementation RevenantSlowAsset

- (NSArray *)tracksWithMediaType:(NSString *)mediaType
{
    if ([NSThread isMainThread])
        RevenantSlowCallsOnMain++;
    [NSThread sleepForTimeInterval:0.3];
    return [super tracksWithMediaType:mediaType];
}

- (CMTime)duration
{
    if ([NSThread isMainThread])
        RevenantSlowCallsOnMain++;
    [NSThread sleepForTimeInterval:0.3];
    return [super duration];
}

@end

@interface RevenantLayerInstruction : NSObject <AVVideoCompositionInstruction>
@property (nonatomic, assign) CMTimeRange timeRange;
@property (nonatomic, strong) NSArray *tracks;
@end

@implementation RevenantLayerInstruction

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
    return self.tracks;
}

- (CMPersistentTrackID)passthroughTrackID
{
    return kCMPersistentTrackID_Invalid;
}

@end

static AVMutableVideoComposition *RevenantComposition(AVURLAsset *asset, Class compositor)
{
    AVAssetTrack *video = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = video.naturalSize;
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = compositor;
    RevenantLayerInstruction *instruction = [[RevenantLayerInstruction alloc] init];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.tracks = @[@(video.trackID)];
    composition.instructions = @[instruction];
    return composition;
}

static CALayer *RevenantOverlay(AVPlayerLayer *layer)
{
    for (CALayer *sublayer in layer.sublayers)
        if ([sublayer.name isEqualToString:@"revenant.playback.overlay"])
            return sublayer;
    return nil;
}

static BOOL RevenantHasContents(AVPlayerLayer *layer)
{
    CALayer *overlay = RevenantOverlay(layer);
    return overlay && overlay.contents != nil;
}

static void RevenantCheckHidden(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:item]];
    AVPlayerItem *other = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerLayer *bystander = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:other]];
    layer.hidden = YES;
    bystander.hidden = YES;
    item.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    RevenantWait(^BOOL{ return RevenantOverlay(layer) != nil; }, 5);
    item.videoComposition = nil;
    RevenantCheck("stop_keeps_app_hidden_values", layer.hidden && bystander.hidden);

    AVPlayerItem *refused = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *refusedPlayer = [AVPlayer playerWithPlayerItem:refused];
    AVPlayerLayer *refusedLayer = [AVPlayerLayer playerLayerWithPlayer:refusedPlayer];
    AVPlayerLayer *visible = [AVPlayerLayer playerLayerWithPlayer:refusedPlayer];
    refusedLayer.hidden = NO;
    visible.hidden = YES;
    refused.videoComposition = RevenantComposition(asset, [RevenantRefusingCompositor class]);
    RevenantWait(^BOOL{ return refused.status == AVPlayerItemStatusFailed; }, 5);
    RevenantCheck("failure_keeps_app_hidden_values", refusedLayer.hidden == NO && visible.hidden == YES && refused.status == AVPlayerItemStatusFailed);
}

static void RevenantCheckItemChange(AVURLAsset *asset)
{
    AVPlayerItem *first = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:first];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    first.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    [player play];
    RevenantWait(^BOOL{ return RevenantHasContents(layer); }, 5);
    [player replaceCurrentItemWithPlayerItem:[AVPlayerItem playerItemWithAsset:asset]];
    RevenantPump(0.2, NSDefaultRunLoopMode);
    [player pause];
    RevenantCheck("replace_item_removes_overlay", !RevenantHasContents(layer));

    AVPlayerItem *queued = [AVPlayerItem playerItemWithAsset:asset];
    AVQueuePlayer *queue = [AVQueuePlayer queuePlayerWithItems:@[queued, [AVPlayerItem playerItemWithAsset:asset]]];
    AVPlayerLayer *queueLayer = [AVPlayerLayer playerLayerWithPlayer:queue];
    queued.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    [queue play];
    RevenantWait(^BOOL{ return RevenantHasContents(queueLayer); }, 5);
    [queue advanceToNextItem];
    RevenantPump(0.2, NSDefaultRunLoopMode);
    [queue pause];
    RevenantCheck("advance_removes_overlay", !RevenantHasContents(queueLayer));
}

static void RevenantCheckAnimations(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    item.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    [player play];
    RevenantWait(^BOOL{ return RevenantHasContents(layer); }, 5);
    RevenantPump(0.5, NSDefaultRunLoopMode);
    [player pause];
    CALayer *overlay = RevenantOverlay(layer);
    BOOL silent = overlay != nil;
    for (NSString *key in @[@"contents", @"bounds", @"position", @"contentsGravity"])
        silent = silent && [(id)overlay.actions[key] isKindOfClass:[NSNull class]];
    RevenantCheck("overlay_disables_implicit_animations", silent && [[overlay animationKeys] count] == 0);
}

static void RevenantCheckOutputs(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerItemVideoOutput *output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [item addOutput:output];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:item]];
    item.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    RevenantWait(^BOOL{ return RevenantOverlay(layer) != nil; }, 5);
    BOOL only = item.outputs.count == 1 && item.outputs.firstObject == output;
    item.videoComposition = nil;
    RevenantCheck("app_sees_only_its_own_outputs", only && item.outputs.count == 1 && item.outputs.firstObject == output);
}

static void RevenantCheckClassMethodLayer(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:item]];
    item.videoComposition = RevenantComposition(asset, [RevenantPassCompositor class]);
    RevenantWait(^BOOL{ return RevenantOverlay(layer) != nil; }, 5);
    RevenantCheck("class_method_layer_gets_overlay", RevenantOverlay(layer) != nil);
    item.videoComposition = nil;
}

static void RevenantCheckAsyncLoad(AVURLAsset *asset)
{
    RevenantSlowAsset *slow = [[RevenantSlowAsset alloc] initWithURL:asset.URL options:nil];
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:slow];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:item]];
    AVMutableVideoComposition *composition = RevenantComposition(asset, [RevenantPassCompositor class]);
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    item.videoComposition = composition;
    CFAbsoluteTime took = CFAbsoluteTimeGetCurrent() - started;
    RevenantCheck("setting_composition_does_not_wait_for_asset", took < 0.1);
    RevenantWait(^BOOL{ return RevenantHasContents(layer); }, 5);
    RevenantCheck("asset_is_read_off_main_thread", RevenantSlowCallsOnMain == 0);
    item.videoComposition = nil;
}

static void RevenantCheckBackgroundSet(AVURLAsset *asset)
{
    CFRunLoopAddCommonMode(CFRunLoopGetMain(), CFSTR("revenant.check.tracking"));
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    AVMutableVideoComposition *composition = RevenantComposition(asset, [RevenantPassCompositor class]);
    dispatch_semaphore_t set = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        item.videoComposition = composition;
        dispatch_semaphore_signal(set);
    });
    RevenantWait(^BOOL{ return dispatch_semaphore_wait(set, DISPATCH_TIME_NOW) == 0; }, 5);
    [player play];
    RevenantCheck("background_set_shows_frames", RevenantWait(^BOOL{ return RevenantHasContents(layer); }, 5));

    int64_t before = RevenantPassRequests;
    RevenantPump(1.0, @"revenant.check.tracking");
    int64_t during = RevenantPassRequests - before;
    [player pause];
    RevenantCheck("frames_advance_during_event_tracking", during >= 10);
    item.videoComposition = nil;
}

static CVPixelBufferRef RevenantDisplayedFrame(AVPlayerItemVideoOutput *output, double seconds, double *shown)
{
    CMTime display = kCMTimeInvalid;
    CVPixelBufferRef frame = [output copyPixelBufferForItemTime:CMTimeMakeWithSeconds(seconds, 600) itemTimeForDisplay:&display];
    *shown = frame && CMTIME_IS_VALID(display) ? CMTimeGetSeconds(display) : -1.0;
    return frame;
}

static void RevenantCheckInFlight(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerItemVideoOutput *output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [item addOutput:output];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    item.videoComposition = RevenantComposition(asset, [RevenantDelayedPassCompositor class]);
    RevenantWait(^BOOL{ return item.status == AVPlayerItemStatusReadyToPlay; }, 10);
    RevenantFlightMax = 0;
    [player seekToTime:CMTimeMakeWithSeconds(0.2, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    [player play];
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:1.5];
    while ([end timeIntervalSinceNow] > 0) {
        double shown = 0;
        CVPixelBufferRelease(RevenantDisplayedFrame(output, CMTimeGetSeconds(item.currentTime), &shown));
        RevenantPump(0.01, NSDefaultRunLoopMode);
    }
    [player pause];
    RevenantCheck("requests_in_flight_are_bounded", RevenantFlightMax >= 1 && RevenantFlightMax <= 2);
    item.videoComposition = nil;
}

static void RevenantCheckYUVOverlay(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    item.videoComposition = RevenantComposition(asset, [RevenantPass420Compositor class]);
    [player play];
    BOOL shown = RevenantWait(^BOOL{ return RevenantHasContents(layer); }, 5);
    [player pause];
    CGImageRef image = (__bridge CGImageRef)RevenantOverlay(layer).contents;
    RevenantCheck("yuv_render_is_shown_as_bgra", shown && image != NULL && CGImageGetBitsPerPixel(image) == 32);
    item.videoComposition = nil;
}

static void RevenantCheckLateFrames(AVURLAsset *asset)
{
    AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
    AVPlayerItemVideoOutput *output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [item addOutput:output];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
    item.videoComposition = RevenantComposition(asset, [RevenantDelayedPassCompositor class]);
    RevenantWait(^BOOL{ return item.status == AVPlayerItemStatusReadyToPlay; }, 10);
    [player seekToTime:CMTimeMakeWithSeconds(3.0, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    RevenantWait(^BOOL{
        double shown = 0;
        CVPixelBufferRelease(RevenantDisplayedFrame(output, 3.0, &shown));
        [RevenantFlightLock lock];
        BOOL started = [RevenantFlightStarts containsObject:[NSNumber numberWithDouble:3.0]];
        [RevenantFlightLock unlock];
        return started;
    }, 3);
    [player seekToTime:CMTimeMakeWithSeconds(2.9, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    BOOL reached = NO, late = NO;
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:3.0];
    while ([end timeIntervalSinceNow] > 0) {
        double shown = 0;
        CVPixelBufferRelease(RevenantDisplayedFrame(output, 2.9, &shown));
        if (fabs(shown - 2.9) < 0.01)
            reached = YES;
        else if (reached)
            late = YES;
        RevenantPump(0.01, NSDefaultRunLoopMode);
    }
    RevenantCheck("late_frames_are_dropped", reached && !late);
    item.videoComposition = nil;
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    RevenantFlightLock = [[NSLock alloc] init];
    RevenantFlightStarts = [NSMutableArray array];
    signal(SIGALRM, RevenantWatchdog);
    alarm(150);
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        RevenantCheckHidden(asset);
        RevenantCheckItemChange(asset);
        RevenantCheckAnimations(asset);
        RevenantCheckOutputs(asset);
        RevenantCheckClassMethodLayer(asset);
        RevenantCheckAsyncLoad(asset);
        RevenantCheckBackgroundSet(asset);
        RevenantCheckInFlight(asset);
        RevenantCheckLateFrames(asset);
        RevenantCheckYUVOverlay(asset);
    }
    return 0;
}
