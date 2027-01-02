#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantPlaybackEngine.h"
#import "RevenantVideoCompositing.h"

static dispatch_once_t RevenantPlaybackHooksOnce;

@implementation AVPlayerItem (RevenantPlaybackCompositor9)

- (void)revenant_setVideoComposition:(AVVideoComposition *)composition
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(self);
    if (!RevenantCompositorClassOf(composition)) {
        if (engine) {
            [engine stop];
            RevenantSetEngineOfItem(self, nil);
        }
        [self revenant_setVideoComposition:composition];
        return;
    }
    if (!engine) {
        engine = [[RevenantPlaybackEngine alloc] initWithItem:self];
        RevenantSetEngineOfItem(self, engine);
    }
    RevenantInstallPlaybackHooks();
    [engine useComposition:composition];
}

- (AVVideoComposition *)revenant_videoComposition
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(self);
    if (engine && engine.requestedComposition)
        return engine.requestedComposition;
    return [self revenant_videoComposition];
}

- (AVPlayerItemStatus)revenant_status
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(self);
    if (engine.error)
        return AVPlayerItemStatusFailed;
    return [self revenant_status];
}

- (NSError *)revenant_error
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(self);
    if (engine.error)
        return engine.error;
    return [self revenant_error];
}

@end

void RevenantInstallPlaybackHooks(void)
{
    dispatch_once(&RevenantPlaybackHooksOnce, ^{
        revenant_exchange([AVPlayerItem class], NO, @selector(videoComposition), @selector(revenant_videoComposition));
        revenant_exchange([AVPlayerItem class], NO, @selector(status), @selector(revenant_status));
        revenant_exchange([AVPlayerItem class], NO, @selector(error), @selector(revenant_error));
        revenant_exchange([AVPlayerItemVideoOutput class], NO, @selector(copyPixelBufferForItemTime:itemTimeForDisplay:),
                          @selector(revenant_copyPixelBufferForItemTime:itemTimeForDisplay:));
        revenant_exchange([AVPlayerItemVideoOutput class], NO, @selector(hasNewPixelBufferForItemTime:),
                          @selector(revenant_hasNewPixelBufferForItemTime:));
    });
}

REVENANT_SETUP(start, revenant_install_playback_item_setter9)
{
    revenant_exchange([AVPlayerItem class], NO, @selector(setVideoComposition:), @selector(revenant_setVideoComposition:));
}
