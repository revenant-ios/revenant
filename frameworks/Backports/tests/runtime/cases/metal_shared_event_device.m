#import "../app/revenant_check.h"
#import <Metal/Metal.h>

REVENANT_CASE(metal_shared_event_device)
{
    BOOL flip = (BOOL)negative;
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) {
        revenant_expect_true(@"the device draws with Metal", NO, @"no device");
        return;
    }
    id<MTLSharedEvent> event = [device newSharedEvent];
    revenant_expect_true(@"a shared event names the device that made it", (event && event.device == device) != flip,
                         [NSString stringWithFormat:@"device %@", event.device]);
}
