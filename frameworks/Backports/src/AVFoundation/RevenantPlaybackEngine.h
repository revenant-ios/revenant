#import <AVFoundation/AVFoundation.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>

@interface RevenantPlaybackEngine : NSObject

- (instancetype)initWithItem:(AVPlayerItem *)item;
- (void)useComposition:(AVVideoComposition *)composition;
- (void)stop;
- (AVVideoComposition *)composition;
- (AVVideoComposition *)requestedComposition;
- (AVPlayerItemVideoOutput *)sourceOutput;
- (NSError *)error;
- (BOOL)hasComposedFrameForItemTime:(CMTime)time;
- (CVPixelBufferRef)copyComposedFrameForItemTime:(CMTime)time displayTime:(CMTime *)displayTime pixelFormat:(OSType)format CF_RETURNS_RETAINED;
- (void)attachLayer:(AVPlayerLayer *)layer;
- (void)detachLayer:(AVPlayerLayer *)layer;
- (void)noteRead;

@end

RevenantPlaybackEngine *RevenantEngineOfItem(AVPlayerItem *item);
void RevenantSetEngineOfItem(AVPlayerItem *item, RevenantPlaybackEngine *engine);
NSHashTable *RevenantPlayerLayers(void);
NSLock *RevenantPlayerLayersLock(void);
void RevenantInstallPlaybackHooks(void);
void RevenantRecordVideoOutput(AVPlayerItemOutput *output, AVPlayerItem *item);
AVPlayerItem *RevenantVideoOutputItem(AVPlayerItemVideoOutput *output);
NSArray *RevenantVisibleOutputs(AVPlayerItem *item, NSArray *outputs);
void RevenantSetSourceOutput(AVPlayerItem *item, AVPlayerItemOutput *output);
void RevenantDetachOverlay(AVPlayerLayer *layer);

@interface AVPlayerItem (RevenantPlaybackCompositor9)
- (void)revenant_setVideoComposition:(AVVideoComposition *)composition;
- (AVVideoComposition *)revenant_videoComposition;
- (AVPlayerItemStatus)revenant_status;
- (NSError *)revenant_error;
@end

@interface AVPlayerItemVideoOutput (RevenantPlaybackCompositor9)
- (instancetype)revenant_initWithPixelBufferAttributes:(NSDictionary *)attributes;
- (CVPixelBufferRef)revenant_copyPixelBufferForItemTime:(CMTime)itemTime itemTimeForDisplay:(CMTime *)itemTimeForDisplay;
- (BOOL)revenant_hasNewPixelBufferForItemTime:(CMTime)itemTime;
@end

@interface AVPlayerLayer (RevenantPlaybackCompositor9)
- (void)revenant_setPlayer:(AVPlayer *)player;
@end
