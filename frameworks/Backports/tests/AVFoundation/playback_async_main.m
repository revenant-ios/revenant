#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#include <signal.h>
#include <unistd.h>

static NSLock *RevenantLock;
static NSMutableArray *RevenantEvents;
static NSInteger RevenantMode;
static AVPlayerItem *RevenantWatched;

static void RevenantNote(NSString *event)
{
    [RevenantLock lock];
    [RevenantEvents addObject:event];
    [RevenantLock unlock];
}

static NSInteger RevenantIndexOf(NSString *prefix, NSInteger from)
{
    [RevenantLock lock];
    NSInteger found = -1;
    for (NSInteger index = from; index < (NSInteger)RevenantEvents.count; index++)
        if ([RevenantEvents[index] hasPrefix:prefix]) {
            found = index;
            break;
        }
    [RevenantLock unlock];
    return found;
}

static NSInteger RevenantEventCount(void)
{
    [RevenantLock lock];
    NSInteger count = (NSInteger)RevenantEvents.count;
    [RevenantLock unlock];
    return count;
}

static void RevenantCheck(const char *name, BOOL value)
{
    printf("CHECK %s %s\n", name, value ? "yes" : "no");
}

static void RevenantWatchdog(int signal)
{
    printf("CHECK watchdog no\n");
    _exit(1);
}

@interface RevenantDelayedCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantDelayedCompositor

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
    RevenantNote(@"cancel");
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    double seconds = CMTimeGetSeconds(request.compositionTime);
    NSString *label = [NSString stringWithFormat:@"%.3f", seconds];
    RevenantNote([@"start " stringByAppendingString:label]);
    [RevenantLock lock];
    NSInteger mode = RevenantMode;
    [RevenantLock unlock];
    BOOL slow = (seconds > 0.9 && seconds < 1.1);
    double delay = slow ? 0.8 : 0.3;
    CVPixelBufferRef source = [request sourceFrameByTrackID:[[request.sourceTrackIDs firstObject] intValue]];
    CVPixelBufferRetain(source);
    dispatch_queue_t queue = dispatch_queue_create("revenant.check.compositor", DISPATCH_QUEUE_SERIAL);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), queue, ^{
        if (mode == 2) {
            AVPlayerItemStatus status = RevenantWatched.status;
            NSError *error = RevenantWatched.error;
            AVVideoComposition *composition = RevenantWatched.videoComposition;
            RevenantNote([NSString stringWithFormat:@"read %ld %d %d", (long)status, error == nil, composition != nil]);
        }
        CVPixelBufferRef output = [request.renderContext newPixelBuffer];
        CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
        CVPixelBufferLockBaseAddress(output, 0);
        memcpy(CVPixelBufferGetBaseAddress(output), CVPixelBufferGetBaseAddress(source),
               CVPixelBufferGetBytesPerRow(output) * CVPixelBufferGetHeight(output));
        CVPixelBufferUnlockBaseAddress(output, 0);
        CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
        CVPixelBufferRelease(source);
        void (^finish)(void) = ^{
            RevenantNote([@"finish " stringByAppendingString:label]);
            [request finishWithComposedVideoFrame:output];
            CVPixelBufferRelease(output);
        };
        if (mode == 1)
            dispatch_async(dispatch_get_main_queue(), finish);
        else
            finish();
    });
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

static AVMutableVideoComposition *RevenantComposition(AVAsset *asset)
{
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = track.naturalSize;
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = [RevenantDelayedCompositor class];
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
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.002]];
}

static BOOL RevenantWait(BOOL (^condition)(void), NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!condition() && [end timeIntervalSinceNow] > 0)
        RevenantPump(0.005);
    return condition();
}

static double RevenantDisplayed(AVPlayerItemVideoOutput *output, CMTime time, BOOL *hasNew, CVPixelBufferRef *frameOut)
{
    CMTime display = kCMTimeInvalid;
    *hasNew = [output hasNewPixelBufferForItemTime:time];
    CVPixelBufferRef frame = [output copyPixelBufferForItemTime:time itemTimeForDisplay:&display];
    if (frameOut)
        *frameOut = frame;
    else if (frame)
        CVBufferRelease(frame);
    return frame && CMTIME_IS_VALID(display) ? CMTimeGetSeconds(display) : -1.0;
}

static void RevenantSeek(AVPlayerItem *item, double seconds)
{
    [item seekToTime:CMTimeMakeWithSeconds(seconds, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    signal(SIGALRM, RevenantWatchdog);
    alarm(150);
    RevenantLock = [[NSLock alloc] init];
    RevenantEvents = [NSMutableArray array];
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
        RevenantWatched = item;
        AVPlayerItemVideoOutput *output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
            (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [item addOutput:output];
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        item.videoComposition = RevenantComposition(asset);
        RevenantWait(^BOOL{ return item.status == AVPlayerItemStatusReadyToPlay; }, 10);
        RevenantMode = 0;
        RevenantSeek(item, 0.5);

        CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
        BOOL hasNew = NO;
        double first = RevenantDisplayed(output, CMTimeMakeWithSeconds(0.5, 600), &hasNew, NULL);
        double tookFirst = CFAbsoluteTimeGetCurrent() - started;
        RevenantCheck("copy_does_not_wait_for_the_compositor", tookFirst < 0.1);
        RevenantCheck("cold_copy_is_nil_until_ready", first < 0);
        BOOL ready = RevenantWait(^BOOL{
            BOOL new = NO;
            return RevenantDisplayed(output, CMTimeMakeWithSeconds(0.5, 600), &new, NULL) > 0;
        }, 5);
        RevenantCheck("frame_is_shown_when_finished", ready);
        BOOL newAfterCopy = [output hasNewPixelBufferForItemTime:CMTimeMakeWithSeconds(0.5, 600)];
        RevenantCheck("has_new_is_no_after_copy", !newAfterCopy);

        RevenantSeek(item, 1.0);
        BOOL earlier = NO;
        double pending = RevenantDisplayed(output, CMTimeMakeWithSeconds(1.0, 600), &earlier, NULL);
        RevenantCheck("copy_returns_latest_ready_while_pending", pending > 0 && pending < 1.0);
        RevenantCheck("target_frame_arrives", RevenantWait(^BOOL{
            BOOL new = NO;
            return RevenantDisplayed(output, CMTimeMakeWithSeconds(1.0, 600), &new, NULL) >= 1.0;
        }, 5));

        RevenantMode = 1;
        RevenantSeek(item, 1.5);
        RevenantCheck("finish_on_main_queue_does_not_hang", RevenantWait(^BOOL{
            BOOL new = NO;
            return RevenantDisplayed(output, CMTimeMakeWithSeconds(1.5, 600), &new, NULL) >= 1.5;
        }, 5));

        RevenantMode = 2;
        RevenantSeek(item, 2.0);
        RevenantCheck("compositor_can_read_item_from_its_queue", RevenantWait(^BOOL{
            BOOL new = NO;
            return RevenantDisplayed(output, CMTimeMakeWithSeconds(2.0, 600), &new, NULL) >= 2.0;
        }, 5));

        RevenantMode = 0;
        RevenantSeek(item, 2.5);
        RevenantWait(^BOOL{
            BOOL new = NO;
            RevenantDisplayed(output, CMTimeMakeWithSeconds(2.5, 600), &new, NULL);
            return RevenantIndexOf(@"start 2.500", 0) >= 0;
        }, 2);
        NSInteger cancelsBefore = RevenantEventCount();
        RevenantSeek(item, 0.2);
        RevenantWait(^BOOL{
            BOOL new = NO;
            RevenantDisplayed(output, CMTimeMakeWithSeconds(0.2, 600), &new, NULL);
            return RevenantIndexOf(@"cancel", cancelsBefore) >= 0;
        }, 2);
        NSInteger startOfRunning = RevenantIndexOf(@"start 2.500", 0);
        NSInteger finishOfRunning = RevenantIndexOf(@"finish 2.500", 0);
        NSInteger cancelAfter = RevenantIndexOf(@"cancel", cancelsBefore);
        RevenantCheck("cancel_reaches_running_request", startOfRunning >= 0 && cancelAfter > startOfRunning
                      && (finishOfRunning < 0 || cancelAfter < finishOfRunning));
        RevenantPump(1.0);

    }
    return 0;
}
