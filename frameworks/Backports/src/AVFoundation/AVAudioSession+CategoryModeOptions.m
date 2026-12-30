#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static const AVAudioSessionCategoryOptions revenant_allow_bluetooth = 0x4;

@implementation AVAudioSession (RevenantCategoryModeOptions)

- (BOOL)revenant_applyCategory:(AVAudioSessionCategory)category mode:(AVAudioSessionMode)mode options:(AVAudioSessionCategoryOptions)options error:(NSError **)outError
{
    if (![self setCategory:category withOptions:options error:outError])
        return NO;
    if (![self.mode isEqualToString:mode]) {
        if (![self setMode:mode error:outError])
            return NO;
        if ((options & ~self.categoryOptions) != 0 && ![self setCategory:category withOptions:options error:outError])
            return NO;
    }
    if ((options & ~self.categoryOptions & revenant_allow_bluetooth) != 0) {
        UInt32 enabled = 1;
        AudioSessionSetProperty(kAudioSessionProperty_OverrideCategoryEnableBluetoothInput, sizeof enabled, &enabled);
    }
    AVAudioSessionCategoryOptions dropped = options & ~self.categoryOptions;
    if (dropped == 0)
        return YES;
    if (outError)
        *outError = [NSError errorWithDomain:NSOSStatusErrorDomain
                                        code:AVAudioSessionErrorCodeBadParam
                                    userInfo:@{NSLocalizedDescriptionKey:
                                        [NSString stringWithFormat:@"iOS 6 does not apply category option bits 0x%lx", (unsigned long)dropped]}];
    return NO;
}

- (BOOL)setCategory:(AVAudioSessionCategory)category mode:(AVAudioSessionMode)mode options:(AVAudioSessionCategoryOptions)options error:(NSError **)outError
{
    AVAudioSessionCategory previousCategory = self.category;
    AVAudioSessionMode previousMode = self.mode;
    AVAudioSessionCategoryOptions previousOptions = self.categoryOptions;

    if ([self revenant_applyCategory:category mode:mode options:options error:outError])
        return YES;
    [self revenant_applyCategory:previousCategory mode:previousMode options:previousOptions error:NULL];
    return NO;
}

@end
