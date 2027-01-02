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

@interface RevenantTwoTrackInstruction : NSObject <AVVideoCompositionInstruction>
@property (nonatomic, assign) CMTimeRange timeRange;
@property (nonatomic, strong) NSArray *tracks;
@end

@implementation RevenantTwoTrackInstruction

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

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        AVURLAsset *source = [AVURLAsset URLAssetWithURL:url options:nil];
        AVAssetTrack *video = [[source tracksWithMediaType:AVMediaTypeVideo] firstObject];
        AVMutableComposition *composition = [AVMutableComposition composition];
        NSMutableArray *ids = [NSMutableArray array];
        for (int index = 0; index < 2; index++) {
            AVMutableCompositionTrack *track = [composition addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
            [track insertTimeRange:CMTimeRangeMake(kCMTimeZero, source.duration) ofTrack:video atTime:kCMTimeZero error:nil];
            [ids addObject:@(track.trackID)];
        }
        AVMutableVideoComposition *videoComposition = [AVMutableVideoComposition videoComposition];
        videoComposition.renderSize = video.naturalSize;
        videoComposition.frameDuration = CMTimeMake(1, 12);
        videoComposition.customVideoCompositorClass = [RevenantPassCompositor class];
        RevenantTwoTrackInstruction *instruction = [[RevenantTwoTrackInstruction alloc] init];
        instruction.timeRange = CMTimeRangeMake(kCMTimeZero, source.duration);
        instruction.tracks = ids;
        videoComposition.instructions = @[instruction];

        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:composition];
        item.videoComposition = videoComposition;
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        [player play];
        NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];
        while (item.status == AVPlayerItemStatusUnknown && [end timeIntervalSinceNow] > 0)
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
        printf("STATUS %ld\n", (long)item.status);
        printf("ERROR %s\n", item.error ? "yes" : "no");
        if (item.error)
            printf("REASON %s\n", [[item.error.userInfo[NSLocalizedFailureReasonErrorKey] description] UTF8String] ?: "none");
    }
    return 0;
}
