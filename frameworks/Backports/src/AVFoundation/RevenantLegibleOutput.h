#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>

@interface RevenantLegibleCue : NSObject
@property (nonatomic, readonly) CMTime start;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly) CMSampleBufferRef sample;
- (instancetype)initWithStart:(CMTime)start text:(NSString *)text sample:(CMSampleBufferRef)sample;
@end

NSArray *RevenantReadLegibleCues(AVAsset *asset, CMPersistentTrackID trackID);
typedef NSArray *(*RevenantLegibleReadFunction)(AVAsset *asset, CMPersistentTrackID trackID);
void RevenantSetLegibleReadFunction(RevenantLegibleReadFunction function);
NSString *RevenantLegibleText(NSData *bytes);

@interface AVPlayerItemLegibleOutput (RevenantInternal)
- (void)revenant_attachToItem:(AVPlayerItem *)item;
- (void)revenant_detach;
- (void)revenant_tick;
- (void)revenant_selectionChanged;
@end
