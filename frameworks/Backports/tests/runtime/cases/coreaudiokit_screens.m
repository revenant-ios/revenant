#import "../app/revenant_check.h"
#import <UIKit/UIKit.h>
#import <CoreAudioKit/CoreAudioKit.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wnonnull"

REVENANT_CASE(coreaudiokit_screens)
{
    Class unit = NSClassFromString(@"AUViewController");
    Class switcher = NSClassFromString(@"CAInterAppAudioSwitcherView");
    Class transport = NSClassFromString(@"CAInterAppAudioTransportView");
    Class central = NSClassFromString(@"CABTMIDICentralViewController");
    Class peripheral = NSClassFromString(@"CABTMIDILocalPeripheralViewController");
    revenant_expect_true(@"the CoreAudioKit classes resolve to the backport",
                         unit && switcher && transport && central && peripheral && [unit isSubclassOfClass:[UIViewController class]]
                         && [central isSubclassOfClass:[UITableViewController class]] && [transport isSubclassOfClass:[UIView class]] != (BOOL)negative,
                         @"a class is missing");
    if (!unit || !switcher || !transport || !central || !peripheral)
        return;

    AUViewController *controller = [[AUViewController alloc] init];
    [controller beginRequestWithExtensionContext:nil];
    revenant_expect_true(@"an audio unit view controller presents as a view controller", (controller.view != nil) != (BOOL)negative, @"no view");

    CAInterAppAudioSwitcherView *switcherView = [[CAInterAppAudioSwitcherView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    switcherView.showingAppNames = YES;
    revenant_expect_true(@"the switcher keeps whether app names show", switcherView.showingAppNames != (BOOL)negative, @"the flag did not stick");
    revenant_expect_true(@"the switcher has no width without inter-app audio", (switcherView.contentWidth == 0) != (BOOL)negative,
                         [NSString stringWithFormat:@"%g", switcherView.contentWidth]);
    [switcherView setOutputAudioUnit:NULL];

    CAInterAppAudioTransportView *transportView = [[CAInterAppAudioTransportView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    transportView.enabled = YES;
    transportView.labelColor = [UIColor redColor];
    revenant_expect_true(@"the transport keeps its enabled state and label color",
                         (transportView.enabled && [transportView.labelColor isEqual:[UIColor redColor]]) != (BOOL)negative, @"the state did not stick");
    revenant_expect_true(@"nothing plays, records or connects without an inter-app host",
                         (!transportView.playing && !transportView.recording && !transportView.connected) != (BOOL)negative, @"a host is connected");

    CABTMIDICentralViewController *midi = [[CABTMIDICentralViewController alloc] init];
    UIViewController *midiHolder = midi;
    UIWindow *window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    window.rootViewController = midiHolder;
    [window makeKeyAndVisible];
    revenant_expect_true(@"the Bluetooth MIDI central screen is titled and lists no devices",
                         ([midi.title isEqualToString:@"Bluetooth MIDI"] && [midi.tableView numberOfSections] == 0) != (BOOL)negative,
                         midi.title ?: @"no title");

    CABTMIDILocalPeripheralViewController *local = [[CABTMIDILocalPeripheralViewController alloc] init];
    revenant_expect_true(@"the Bluetooth MIDI peripheral screen loads its view", ([local.view isKindOfClass:[UIView class]] && [local.title isEqualToString:@"Bluetooth MIDI"]) != (BOOL)negative,
                         local.title ?: @"no title");
    window.hidden = YES;
}
