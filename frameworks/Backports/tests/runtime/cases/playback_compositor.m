#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>

@interface RevenantPlaybackNoopCompositor : NSObject <AVVideoCompositing>
@end

@implementation RevenantPlaybackNoopCompositor
- (NSDictionary *)sourcePixelBufferAttributes { return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}; }
- (NSDictionary *)requiredPixelBufferAttributesForRenderContext { return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}; }
- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext {}
- (void)cancelAllPendingVideoCompositionRequests {}
- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request {}
@end

static NSString *RevenantImageOf(Class cls, SEL selector)
{
    IMP implementation = class_getMethodImplementation(cls, selector);
    Dl_info info;
    if (!implementation || !dladdr((void *)implementation, &info))
        return @"nothing";
    return [NSString stringWithUTF8String:info.dli_fname];
}

REVENANT_CASE(playback_compositor)
{
    BOOL flip = (BOOL)negative;
    BOOL hooked = [RevenantImageOf([AVPlayerItem class], @selector(setVideoComposition:)) rangeOfString:@"Backports"].location != NSNotFound
        && [RevenantImageOf([AVPlayerLayer class], @selector(setPlayer:)) rangeOfString:@"Backports"].location != NSNotFound;
    revenant_expect_true(@"the playback hooks are the library's in an ordinary app", hooked != flip,
                         [NSString stringWithFormat:@"setVideoComposition: in %@", RevenantImageOf([AVPlayerItem class], @selector(setVideoComposition:))]);

    AVMutableComposition *empty = [AVMutableComposition composition];
    AVPlayerItem *custom = [AVPlayerItem playerItemWithAsset:empty];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = CGSizeMake(320, 240);
    composition.frameDuration = CMTimeMake(1, 30);
    composition.customVideoCompositorClass = [RevenantPlaybackNoopCompositor class];
    custom.videoComposition = composition;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (custom.status != AVPlayerItemStatusFailed && [deadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    BOOL failed = custom.status == AVPlayerItemStatusFailed && custom.error != nil;
    revenant_expect_true(@"a custom compositor on an item with no video track fails the item with an error",
                         failed != flip, [NSString stringWithFormat:@"status %ld error %@", (long)custom.status, custom.error]);

    AVPlayerItem *plain = [AVPlayerItem playerItemWithAsset:empty];
    AVMutableVideoComposition *builtin = [AVMutableVideoComposition videoComposition];
    builtin.renderSize = CGSizeMake(320, 240);
    builtin.frameDuration = CMTimeMake(1, 30);
    plain.videoComposition = builtin;
    BOOL plainFailed = plain.status == AVPlayerItemStatusFailed;
    revenant_expect_true(@"an item with a composition that has no custom compositor is not failed by the library",
                         (!plainFailed) != flip, [NSString stringWithFormat:@"status %ld", (long)plain.status]);

    AVPlayerItem *failing = [AVPlayerItem playerItemWithAsset:empty];
    AVPlayerLayer *shown = [AVPlayerLayer playerLayerWithPlayer:[AVPlayer playerWithPlayerItem:failing]];
    shown.hidden = YES;
    AVMutableVideoComposition *refused = [AVMutableVideoComposition videoComposition];
    refused.renderSize = CGSizeMake(320, 240);
    refused.frameDuration = CMTimeMake(1, 30);
    refused.customVideoCompositorClass = [RevenantPlaybackNoopCompositor class];
    failing.videoComposition = refused;
    NSDate *overlayDeadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (failing.status != AVPlayerItemStatusFailed && [overlayDeadline timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    BOOL overlaid = NO;
    for (CALayer *sublayer in shown.sublayers)
        if ([sublayer.name isEqualToString:@"revenant.playback.overlay"])
            overlaid = YES;
    revenant_expect_true(@"a layer made by playerLayerWithPlayer: gets the overlay of a failed item", overlaid != flip,
                         [NSString stringWithFormat:@"status %ld", (long)failing.status]);
    revenant_expect_true(@"a failed item leaves the application's hidden value alone", shown.hidden == YES,
                         [NSString stringWithFormat:@"hidden %d", shown.hidden]);
}
