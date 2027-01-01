#import <CoreAudioKit/CoreAudioKit.h>
#import <UIKit/UIKit.h>

@implementation CAInterAppAudioSwitcherView {
    BOOL _showingAppNames;
}

- (BOOL)isShowingAppNames
{
    return _showingAppNames;
}

- (void)setShowingAppNames:(BOOL)showingAppNames
{
    _showingAppNames = showingAppNames;
}

- (void)setOutputAudioUnit:(AudioUnit)au
{
}

- (CGFloat)contentWidth
{
    return 0;
}

@end
