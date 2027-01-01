#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantPlaybackEngine.h"

static char RevenantOutputItemKey;
static char RevenantSourceOutputKey;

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

void RevenantSetSourceOutput(AVPlayerItem *item, AVPlayerItemOutput *output)
{
    objc_setAssociatedObject(item, &RevenantSourceOutputKey, output, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

NSArray *RevenantVisibleOutputs(AVPlayerItem *item, NSArray *outputs)
{
    AVPlayerItemOutput *source = objc_getAssociatedObject(item, &RevenantSourceOutputKey);
    if (!source)
        return outputs;
    NSMutableArray *visible = [NSMutableArray arrayWithCapacity:outputs.count];
    for (AVPlayerItemOutput *output in outputs)
        if (output != source)
            [visible addObject:output];
    return visible;
}
