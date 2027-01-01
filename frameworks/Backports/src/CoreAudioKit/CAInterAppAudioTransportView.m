#import <CoreAudioKit/CoreAudioKit.h>
#import <UIKit/UIKit.h>

@implementation CAInterAppAudioTransportView {
    BOOL _enabled;
    UIColor *_labelColor;
    UIFont *_currentTimeLabelFont;
    UIColor *_rewindButtonColor;
    UIColor *_playButtonColor;
    UIColor *_pauseButtonColor;
    UIColor *_recordButtonColor;
}

@synthesize labelColor = _labelColor, currentTimeLabelFont = _currentTimeLabelFont, rewindButtonColor = _rewindButtonColor,
            playButtonColor = _playButtonColor, pauseButtonColor = _pauseButtonColor, recordButtonColor = _recordButtonColor;

- (BOOL)isEnabled
{
    return _enabled;
}

- (void)setEnabled:(BOOL)enabled
{
    _enabled = enabled;
}

- (void)setOutputAudioUnit:(AudioUnit)au
{
}

- (BOOL)isPlaying
{
    return NO;
}

- (BOOL)isRecording
{
    return NO;
}

- (BOOL)isConnected
{
    return NO;
}

@end
