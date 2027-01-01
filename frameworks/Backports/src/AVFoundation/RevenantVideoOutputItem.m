#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantPlaybackEngine.h"

static char RevenantOutputItemKey;

@interface RevenantWeakPlaybackItem : NSObject
@property (nonatomic, weak) AVPlayerItem *item;
@end

@implementation RevenantWeakPlaybackItem

@synthesize item = _item;

@end

void RevenantRecordVideoOutput(AVPlayerItemOutput *output, AVPlayerItem *item)
{
    if (![output isKindOfClass:[AVPlayerItemVideoOutput class]])
        return;
    RevenantWeakPlaybackItem *holder = [[RevenantWeakPlaybackItem alloc] init];
    holder.item = item;
    objc_setAssociatedObject(output, &RevenantOutputItemKey, holder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

AVPlayerItem *RevenantVideoOutputItem(AVPlayerItemVideoOutput *output)
{
    RevenantWeakPlaybackItem *holder = objc_getAssociatedObject(output, &RevenantOutputItemKey);
    return holder.item;
}
