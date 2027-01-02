#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantPlaybackEngine.h"

static char RevenantOutputFormatKey;

@implementation AVPlayerItemVideoOutput (RevenantPlaybackCompositor9)

- (instancetype)revenant_initWithPixelBufferAttributes:(NSDictionary *)attributes
{
    AVPlayerItemVideoOutput *output = [self revenant_initWithPixelBufferAttributes:attributes];
    NSNumber *format = attributes[(id)kCVPixelBufferPixelFormatTypeKey];
    if (output && format)
        objc_setAssociatedObject(output, &RevenantOutputFormatKey, format, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return output;
}

- (CVPixelBufferRef)revenant_copyPixelBufferForItemTime:(CMTime)itemTime itemTimeForDisplay:(CMTime *)itemTimeForDisplay
{
    RevenantPlaybackEngine *engine = RevenantEngineOfItem(RevenantVideoOutputItem(self));
    if (!engine || engine.sourceOutput == self)
        return [self revenant_copyPixelBufferForItemTime:itemTime itemTimeForDisplay:itemTimeForDisplay];
    [engine noteRead];
    CMTime displayed = itemTime;
    NSNumber *format = objc_getAssociatedObject(self, &RevenantOutputFormatKey);
    CVPixelBufferRef frame = [engine copyComposedFrameForItemTime:itemTime displayTime:&displayed pixelFormat:format.unsignedIntValue];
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

REVENANT_SETUP(start, revenant_install_video_output_format9)
{
    revenant_exchange([AVPlayerItemVideoOutput class], NO, @selector(initWithPixelBufferAttributes:), @selector(revenant_initWithPixelBufferAttributes:));
}
