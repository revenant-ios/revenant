#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>

REVENANT_CASE(automatic_selection)
{
    BOOL flip = (BOOL)negative;
    SEL selector = @selector(selectMediaOptionAutomaticallyInMediaSelectionGroup:);
    IMP implementation = class_getMethodImplementation([AVPlayerItem class], selector);
    Dl_info info;
    BOOL found = implementation && dladdr((void *)implementation, &info);
    BOOL backport = found && strstr(info.dli_fname, "Backports") != NULL;
    revenant_expect_true(@"selectMediaOptionAutomaticallyInMediaSelectionGroup: is the library's on iOS 6.1.3",
                         backport != flip, found ? [NSString stringWithUTF8String:info.dli_fname] : @"nothing");
    AVPlayerItem *empty = [AVPlayerItem playerItemWithAsset:[AVMutableComposition composition]];
    [empty selectMediaOptionAutomaticallyInMediaSelectionGroup:nil];
    revenant_expect_true(@"automatic selection in no group returns", YES != flip, @"returned");
}
