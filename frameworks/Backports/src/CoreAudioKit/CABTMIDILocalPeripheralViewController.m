#import <CoreAudioKit/CoreAudioKit.h>
#import <UIKit/UIKit.h>

@implementation CABTMIDILocalPeripheralViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.title = @"Bluetooth MIDI";
    self.view.backgroundColor = [UIColor groupTableViewBackgroundColor];
}

@end
