#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantPlaybackEngine.h"

static char RevenantOutputItemKey;

@interface RevenantWeakPlaybackItem : NSObject
@property (nonatomic, weak) AVPlayerItem *item;
@end

@implementation RevenantWeakPlaybackItem
@end

void RevenantRecordVideoOutput(AVPlayerItemOutput *output, AVPlayerItem *item)
{
    if (![output isKindOfClass:[AVPlayerItemVideoOutput class]])
        return;
    RevenantWeakPlaybackItem *holder = [[RevenantWeakPlaybackItem alloc] init];
    holder.item = item;
    objc_setAssociatedObject(output, &RevenantOutputItemKey, holder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation AVPlayerItemVideoOutput (RevenantPlaybackCompositor9)

- (CVPixelBufferRef)revenant_copyPixelBufferForItemTime:(CMTime)itemTime itemTimeForDisplay:(CMTime *)itemTimeForDisplay
{
    RevenantWeakPlaybackItem *holder = objc_getAssociatedObject(self, &RevenantOutputItemKey);
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(holder.item);
    if (!engine || engine.sourceOutput == self)
        return [self revenant_copyPixelBufferForItemTime:itemTime itemTimeForDisplay:itemTimeForDisplay];
    if (itemTimeForDisplay)
        *itemTimeForDisplay = itemTime;
    return [engine copyComposedFrameForItemTime:itemTime];
}

- (BOOL)revenant_hasNewPixelBufferForItemTime:(CMTime)itemTime
{
    RevenantWeakPlaybackItem *holder = objc_getAssociatedObject(self, &RevenantOutputItemKey);
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(holder.item);
    if (!engine || engine.sourceOutput == self)
        return [self revenant_hasNewPixelBufferForItemTime:itemTime];
    return [engine hasComposedFrameForItemTime:itemTime];
}

@end
