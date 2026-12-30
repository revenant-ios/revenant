#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static UInt32 revenant_session_flag(AudioSessionPropertyID property)
{
    UInt32 value = 0xFFFF;
    UInt32 size = sizeof value;
    OSStatus status = AudioSessionGetProperty(property, &size, &value);
    return status == noErr ? value : 0xFFFF;
}

REVENANT_CASE(avfoundation_audio_session_options)
{
    BOOL flip = (BOOL)negative;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *error = nil;

    BOOL playback = [session setCategory:AVAudioSessionCategoryPlayback
                                    mode:AVAudioSessionModeDefault
                                 options:AVAudioSessionCategoryOptionMixWithOthers | AVAudioSessionCategoryOptionDuckOthers
                                   error:&error];
    revenant_expect_true(@"playback with mix and duck is accepted on iOS 6", playback != flip,
                         [NSString stringWithFormat:@"error %@", error]);
    UInt32 mix = revenant_session_flag(kAudioSessionProperty_OverrideCategoryMixWithOthers);
    UInt32 duck = revenant_session_flag(kAudioSessionProperty_OtherMixableAudioShouldDuck);
    revenant_expect_true(@"MixWithOthers is set through the iOS 6 session property", (mix == 1) != flip,
                         [NSString stringWithFormat:@"cmix %u", (unsigned)mix]);
    revenant_expect_true(@"DuckOthers is set through the iOS 6 session property", (duck == 1) != flip,
                         [NSString stringWithFormat:@"duck %u", (unsigned)duck]);

    BOOL record = [session setCategory:AVAudioSessionCategoryPlayAndRecord
                                  mode:AVAudioSessionModeDefault
                               options:AVAudioSessionCategoryOptionAllowBluetooth | AVAudioSessionCategoryOptionDefaultToSpeaker
                                 error:&error];
    revenant_expect_true(@"play and record with Bluetooth and speaker is accepted on iOS 6", record != flip,
                         [NSString stringWithFormat:@"error %@", error]);
    UInt32 bluetooth = revenant_session_flag(kAudioSessionProperty_OverrideCategoryEnableBluetoothInput);
    UInt32 speaker = revenant_session_flag(kAudioSessionProperty_OverrideCategoryDefaultToSpeaker);
    revenant_expect_true(@"AllowBluetooth is set through the iOS 6 session property", (bluetooth == 1) != flip,
                         [NSString stringWithFormat:@"cblu %u", (unsigned)bluetooth]);
    revenant_expect_true(@"DefaultToSpeaker is set through the iOS 6 session property", (speaker == 1) != flip,
                         [NSString stringWithFormat:@"cspk %u", (unsigned)speaker]);

    BOOL cleared = [session setCategory:AVAudioSessionCategoryPlayback
                                   mode:AVAudioSessionModeDefault
                                options:0
                                  error:&error];
    UInt32 mixAfter = revenant_session_flag(kAudioSessionProperty_OverrideCategoryMixWithOthers);
    revenant_expect_true(@"clearing the options clears the iOS 6 session property", (cleared && mixAfter == 0) != flip,
                         [NSString stringWithFormat:@"cmix %u", (unsigned)mixAfter]);

    // 0x40 is AVAudioSessionCategoryOptionAllowAirPlay: no legacy AudioSession property implements routing to
    // AirPlay, so this bit must still be refused, the way every option bit was refused before this backport.
    error = nil;
    BOOL airplay = [session setCategory:AVAudioSessionCategoryPlayback
                                    mode:AVAudioSessionModeDefault
                                 options:0x40
                                   error:&error];
    revenant_expect_true(@"a category option this backport does not implement is still refused", (!airplay) != flip,
                         [NSString stringWithFormat:@"error %@", error]);
}
