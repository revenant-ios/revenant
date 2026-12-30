#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>

REVENANT_CASE(avfoundation_audio_session_options)
{
    BOOL flip = (BOOL)negative;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    struct {
        AVAudioSessionCategory category;
        AVAudioSessionMode mode;
        AVAudioSessionCategoryOptions options;
        BOOL accepted;
    } rows[] = {
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, AVAudioSessionCategoryOptionMixWithOthers, YES},
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, AVAudioSessionCategoryOptionMixWithOthers | AVAudioSessionCategoryOptionDuckOthers, YES},
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, 0, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeDefault, 0x4, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeDefault, AVAudioSessionCategoryOptionDefaultToSpeaker, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeDefault, 0x4 | AVAudioSessionCategoryOptionDefaultToSpeaker, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeVoiceChat, 0x4, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeDefault, 0x4, YES},
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, 0, YES},
        {AVAudioSessionCategoryPlayAndRecord, AVAudioSessionModeDefault, 0x4, YES},
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, AVAudioSessionCategoryOptionDefaultToSpeaker, NO},
        {AVAudioSessionCategoryPlayback, AVAudioSessionModeDefault, AVAudioSessionCategoryOptionAllowAirPlay, NO},
    };
    for (size_t index = 0; index < sizeof rows / sizeof rows[0]; index++) {
        AVAudioSessionCategory category = session.category;
        AVAudioSessionMode mode = session.mode;
        AVAudioSessionCategoryOptions options = session.categoryOptions;
        NSError *error = nil;
        BOOL accepted = [session setCategory:rows[index].category
                                        mode:rows[index].mode
                                     options:rows[index].options
                                       error:&error];
        BOOL wanted = rows[index].accepted;
        BOOL settled = [session.category isEqualToString:wanted ? rows[index].category : category]
            && [session.mode isEqualToString:wanted ? rows[index].mode : mode]
            && session.categoryOptions == (wanted ? rows[index].options : options);
        BOOL ok = accepted == wanted && settled && (wanted || error != nil);
        revenant_expect_true([NSString stringWithFormat:@"row %zu: %@, %@, options 0x%lx is %@", index, rows[index].category, rows[index].mode,
                              (unsigned long)rows[index].options, wanted ? @"applied" : @"refused and rolled back"],
                             ok != flip,
                             [NSString stringWithFormat:@"accepted %d, options 0x%lx, error %@", accepted,
                              (unsigned long)session.categoryOptions, error]);
    }
}
