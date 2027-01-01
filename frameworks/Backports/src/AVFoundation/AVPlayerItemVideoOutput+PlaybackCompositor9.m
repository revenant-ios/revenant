#import <AVFoundation/AVFoundation.h>
#import "RevenantPlaybackEngine.h"

@implementation AVPlayerItemVideoOutput (RevenantPlaybackCompositor9)

- (CVPixelBufferRef)revenant_copyPixelBufferForItemTime:(CMTime)itemTime itemTimeForDisplay:(CMTime *)itemTimeForDisplay
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(RevenantVideoOutputItem(self));
    if (!engine || engine.sourceOutput == self)
        return [self revenant_copyPixelBufferForItemTime:itemTime itemTimeForDisplay:itemTimeForDisplay];
    [engine noteRead];
    CMTime displayed = itemTime;
    CVPixelBufferRef frame = [engine copyComposedFrameForItemTime:itemTime displayTime:&displayed];
    if (itemTimeForDisplay)
        *itemTimeForDisplay = displayed;
    return frame;
}

- (BOOL)revenant_hasNewPixelBufferForItemTime:(CMTime)itemTime
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(RevenantVideoOutputItem(self));
    if (!engine || engine.sourceOutput == self)
        return [self revenant_hasNewPixelBufferForItemTime:itemTime];
    [engine noteRead];
    return [engine hasComposedFrameForItemTime:itemTime];
}

@end
