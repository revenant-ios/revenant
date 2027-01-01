#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import "RevenantPlaybackEngine.h"

@implementation AVPlayerLayer (RevenantPlaybackCompositor9)

- (void)revenant_setPlayer:(AVPlayer *)player
{
    AVPlayer *previous = self.player;
    RevenantPlaybackEngine *old = RevenantEngineOfItem(previous.currentItem);
    [old detachLayer:self];
    [self revenant_setPlayer:player];
    [RevenantPlayerLayersLock() lock];
    [RevenantPlayerLayers() addObject:self];
    [RevenantPlayerLayersLock() unlock];
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(player.currentItem);
    if (engine.composition)
        [engine attachLayer:self];
}

@end

REVENANT_SETUP(start, revenant_install_playback_layer9)
{
    revenant_exchange([AVPlayerLayer class], NO, @selector(setPlayer:), @selector(revenant_setPlayer:));
}
