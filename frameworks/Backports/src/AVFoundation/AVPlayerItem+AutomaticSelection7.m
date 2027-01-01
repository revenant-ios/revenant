#include "../setup.h"
#include "../revenant_exchange.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantLegibleOutput.h"

static BOOL RevenantSystemSelectsAutomatically;

static AVMediaSelectionOption *RevenantAutomaticOption(AVPlayerItem *item, AVMediaSelectionGroup *group)
{
    AVPlayerItem *fresh = [AVPlayerItem playerItemWithAsset:item.asset];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:fresh];
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];
    while (fresh.status != AVPlayerItemStatusReadyToPlay && [end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    if (fresh.status != AVPlayerItemStatusReadyToPlay) {
        fprintf(stderr, "revenant: the automatic choice of %s cannot be read: the item did not become ready\n",
                [[item.asset description] UTF8String]);
        return nil;
    }
    NSDate *settled = [NSDate dateWithTimeIntervalSinceNow:0.3];
    while ([settled timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    AVMediaSelectionOption *option = [fresh selectedMediaOptionInMediaSelectionGroup:group];
    (void)player;
    return option;
}

void RevenantSelectAutomatically(AVPlayerItem *item, AVMediaSelectionGroup *group)
{
    if (!group)
        return;
    AVMediaSelectionOption *option = RevenantAutomaticOption(item, group);
    [item revenant_selectMediaOption:option inMediaSelectionGroup:group];
}

@implementation AVPlayerItem (RevenantAutomaticSelection7)

- (void)revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:(AVMediaSelectionGroup *)group
{
    if (RevenantSystemSelectsAutomatically)
        [self revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:group];
    else
        RevenantSelectAutomatically(self, group);
    [self revenant_selectionDidChange];
}

@end

REVENANT_SETUP(start, revenant_install_automatic_selection7)
{
    Class cls = [AVPlayerItem class];
    SEL original = @selector(selectMediaOptionAutomaticallyInMediaSelectionGroup:);
    SEL replacement = @selector(revenant_selectMediaOptionAutomaticallyInMediaSelectionGroup:);
    Method system = class_getInstanceMethod(cls, original);
    if (system) {
        RevenantSystemSelectsAutomatically = YES;
        revenant_exchange(cls, NO, original, replacement);
        return;
    }
    Method own = class_getInstanceMethod(cls, replacement);
    class_addMethod(cls, original, method_getImplementation(own), method_getTypeEncoding(own));
}
