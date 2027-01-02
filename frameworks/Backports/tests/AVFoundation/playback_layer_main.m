#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>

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
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    [request finishWithComposedVideoFrame:source];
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

static void RevenantPump(NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

static void RevenantCheck(const char *name, BOOL value)
{
    printf("CHECK %s %s\n", name, value ? "yes" : "no");
}

static CALayer *RevenantOverlay(AVPlayerLayer *layer)
{
    for (CALayer *sublayer in layer.sublayers)
        if ([sublayer.name isEqualToString:@"revenant.playback.overlay"])
            return sublayer;
    return nil;
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        AVURLAsset *source = [AVURLAsset URLAssetWithURL:url options:nil];
        AVAssetTrack *video = [[source tracksWithMediaType:AVMediaTypeVideo] firstObject];
        AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
        composition.renderSize = video.naturalSize;
        composition.frameDuration = CMTimeMake(1, 12);
        composition.customVideoCompositorClass = [RevenantPassCompositor class];
        RevenantLayerInstruction *instruction = [[RevenantLayerInstruction alloc] init];
        instruction.timeRange = CMTimeRangeMake(kCMTimeZero, source.duration);
        instruction.tracks = @[@(video.trackID)];
        composition.instructions = @[instruction];

        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:source];
        item.videoComposition = composition;
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
        layer.frame = CGRectMake(0, 0, 640, 480);
        layer.videoGravity = AVLayerVideoGravityResizeAspect;
        [player play];
        NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];
        while (!RevenantOverlay(layer).contents && [end timeIntervalSinceNow] > 0)
            RevenantPump(0.05);
        CALayer *overlay = RevenantOverlay(layer);
        RevenantCheck("overlay_attached", overlay != nil);
        RevenantCheck("overlay_has_composed_frame", overlay.contents != nil);
        RevenantCheck("overlay_follows_bounds", overlay && CGRectEqualToRect(overlay.frame, layer.bounds));
        RevenantCheck("overlay_gravity_from_video_gravity", overlay && [overlay.contentsGravity isEqualToString:kCAGravityResizeAspect]);
        layer.videoGravity = AVLayerVideoGravityResize;
        RevenantPump(0.2);
        RevenantCheck("overlay_gravity_follows_change", overlay && [overlay.contentsGravity isEqualToString:kCAGravityResize]);
        [player pause];
        player = [AVPlayer playerWithPlayerItem:[AVPlayerItem playerItemWithAsset:source]];
        layer.player = player;
        RevenantCheck("overlay_removed_with_player", RevenantOverlay(layer) == nil);
    }
    return 0;
}
