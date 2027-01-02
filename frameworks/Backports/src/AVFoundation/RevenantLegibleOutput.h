#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>

@interface RevenantLegibleCue : NSObject
@property (nonatomic, readonly) CMTime start;
@property (nonatomic, readonly, copy) NSString *text;
@property (nonatomic, readonly) CMSampleBufferRef sample;
- (instancetype)initWithStart:(CMTime)start text:(NSString *)text sample:(CMSampleBufferRef)sample;
@end

NSArray *RevenantReadLegibleCues(AVAsset *asset, CMPersistentTrackID trackID);
NSString *RevenantLegibleText(NSData *bytes);

@interface AVPlayerItemLegibleOutput (RevenantInternal)
- (void)revenant_attachToItem:(AVPlayerItem *)item;
- (void)revenant_detach;
- (void)revenant_tick;
- (void)revenant_selectionChanged;
@end

@interface RevenantAutomaticChoice : NSObject
- (AVMediaSelectionGroup *)group;
- (void)cancel;
@end

void RevenantSelectAutomatically(AVPlayerItem *item, AVMediaSelectionGroup *group);

@interface AVPlayerItem (RevenantLegibleSelection)
- (void)revenant_selectMediaOption:(AVMediaSelectionOption *)option inMediaSelectionGroup:(AVMediaSelectionGroup *)group;
- (void)revenant_selectionDidChange;
- (void)revenant_replaceAutomaticChoiceInGroup:(AVMediaSelectionGroup *)group with:(RevenantAutomaticChoice *)choice;
- (void)revenant_finishAutomaticChoice:(RevenantAutomaticChoice *)choice;
@end
