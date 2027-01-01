#import <AVFoundation/AVFoundation.h>
#ifdef REVENANT_DIRECT
#import "RevenantLegibleOutput.h"
#endif

static void RevenantPumpUntil(BOOL (^done)(void), NSTimeInterval seconds)
{
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done() && [end timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

static long RevenantTrackOf(AVMediaSelectionOption *option)
{
    return option ? (long)[(id)option trackID] : -1;
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    @autoreleasepool {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]] options:nil];
        AVMediaSelectionGroup *group = nil;
        AVPlayerItem *item = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayer *player = [AVPlayer playerWithPlayerItem:item];
        (void)player;
        RevenantPumpUntil(^BOOL{ return item.status == AVPlayerItemStatusReadyToPlay; }, 10);
        group = [asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];

        AVPlayerItem *fresh = [AVPlayerItem playerItemWithAsset:asset];
        AVPlayer *freshPlayer = [AVPlayer playerWithPlayerItem:fresh];
        (void)freshPlayer;
        RevenantPumpUntil(^BOOL{ return fresh.status == AVPlayerItemStatusReadyToPlay; }, 10);
        RevenantPumpUntil(^BOOL{ return [fresh selectedMediaOptionInMediaSelectionGroup:group] != nil; }, 2);
        printf("AUTO %ld\n", RevenantTrackOf([fresh selectedMediaOptionInMediaSelectionGroup:group]));

        printf("START %ld\n", RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]));
        [item selectMediaOption:group.options[4] inMediaSelectionGroup:group];
        printf("MANUAL %ld\n", RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]));
#ifdef REVENANT_DIRECT
        RevenantSelectAutomatically(item, group);
#else
        [item selectMediaOptionAutomaticallyInMediaSelectionGroup:group];
#endif
        RevenantPumpUntil(^BOOL{ return NO; }, 0.3);
        long after = RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]);
        printf("AFTER %ld\n", after);
        printf("MATCH %s\n", after == RevenantTrackOf([fresh selectedMediaOptionInMediaSelectionGroup:group]) ? "yes" : "no");
    }
    return 0;
}
