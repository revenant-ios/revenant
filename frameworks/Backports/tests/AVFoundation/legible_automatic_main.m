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

static void RevenantAutomatic(AVPlayerItem *item, AVMediaSelectionGroup *group)
{
#ifdef REVENANT_DIRECT
    RevenantSelectAutomatically(item, group);
#else
    [item selectMediaOptionAutomaticallyInMediaSelectionGroup:group];
#endif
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
        NSDate *called = [NSDate date];
        RevenantAutomatic(item, group);
        printf("RETURNS %s\n", -[called timeIntervalSinceNow] < 0.25 ? "at once" : "late");
        long automatic = RevenantTrackOf([fresh selectedMediaOptionInMediaSelectionGroup:group]);
        RevenantPumpUntil(^BOOL{ return RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]) == automatic; }, 10);
        long after = RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]);
        printf("AFTER %ld\n", after);
        printf("MATCH %s\n", after == automatic ? "yes" : "no");

        RevenantAutomatic(item, group);
        [item selectMediaOption:group.options[4] inMediaSelectionGroup:group];
        RevenantPumpUntil(^BOOL{ return NO; }, 1.5);
        printf("LATER MANUAL %ld\n", RevenantTrackOf([item selectedMediaOptionInMediaSelectionGroup:group]));
    }
    return 0;
}
