#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

enum {
    revenant_option_mix_with_others = 0x1,
    revenant_option_duck_others = 0x2,
    revenant_option_allow_bluetooth = 0x4,
    revenant_option_default_to_speaker = 0x8,
};

static OSStatus revenant_initialize_audio_session(void)
{
    static dispatch_once_t once;
    static OSStatus status;
    dispatch_once(&once, ^{
        status = AudioSessionInitialize(NULL, NULL, NULL, NULL);
    });
    return status == kAudioSessionAlreadyInitialized ? noErr : status;
}

static OSStatus revenant_set_flag(AudioSessionPropertyID property, BOOL on)
{
    UInt32 value = on ? 1 : 0;
    return AudioSessionSetProperty(property, sizeof value, &value);
}

@implementation AVAudioSession (RevenantCategoryModeOptions)

- (BOOL)setCategory:(AVAudioSessionCategory)category mode:(AVAudioSessionMode)mode options:(AVAudioSessionCategoryOptions)options error:(NSError **)outError
{
    AVAudioSessionCategory previousCategory = self.category;
    AVAudioSessionCategoryOptions previousOptions = self.categoryOptions;

    if (![self setCategory:category withOptions:options error:outError])
        return NO;

    OSStatus status = revenant_initialize_audio_session();
    if (status == noErr) {
        status = revenant_set_flag(kAudioSessionProperty_OverrideCategoryMixWithOthers, (options & revenant_option_mix_with_others) != 0);
        if (status == noErr)
            status = revenant_set_flag(kAudioSessionProperty_OtherMixableAudioShouldDuck, (options & revenant_option_duck_others) != 0);
        if (status == noErr)
            status = revenant_set_flag(kAudioSessionProperty_OverrideCategoryEnableBluetoothInput, (options & revenant_option_allow_bluetooth) != 0);
        if (status == noErr)
            status = revenant_set_flag(kAudioSessionProperty_OverrideCategoryDefaultToSpeaker, (options & revenant_option_default_to_speaker) != 0);
    }
    if (status != noErr) {
        [self setCategory:previousCategory withOptions:previousOptions error:NULL];
        if (outError)
            *outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
        return NO;
    }

    NSError *modeError = nil;
    BOOL modeOK = [self setMode:mode error:&modeError];
    if (!modeOK && outError)
        *outError = modeError;
    return modeOK;
}

@end
