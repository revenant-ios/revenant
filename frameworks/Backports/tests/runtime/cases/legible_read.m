#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>

NSArray *RevenantReadLegibleCues(AVAsset *asset, CMPersistentTrackID trackID);

REVENANT_CASE(legible_read)
{
    BOOL flip = (BOOL)negative;
    AVAsset *empty = [AVMutableComposition composition];
    NSArray *missing = RevenantReadLegibleCues(empty, 1);
    BOOL none = missing != nil && missing.count == 0;
    revenant_expect_true(@"a track that does not exist has no cues, and the read returns an empty list, not a failure",
                         none != flip, missing ? [NSString stringWithFormat:@"%lu cues", (unsigned long)missing.count] : @"nil");
    NSArray *invalid = RevenantReadLegibleCues(empty, kCMPersistentTrackID_Invalid);
    revenant_expect_true(@"no track selected has no cues", (invalid != nil && invalid.count == 0) != flip,
                         invalid ? @"empty" : @"nil");
    IMP implementation = (IMP)dlsym(RTLD_DEFAULT, "RevenantReadLegibleCues");
    Dl_info info;
    BOOL library = implementation && dladdr((void *)implementation, &info) && strstr(info.dli_fname, "Backports") != NULL;
    revenant_expect_true(@"the cue reader is the library's on iOS 6.1.3", library != flip,
                         implementation && dladdr((void *)implementation, &info) ? [NSString stringWithUTF8String:info.dli_fname] : @"nothing");
}
