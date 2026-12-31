#import <UIKit/UIKit.h>
#import <Network/Network.h>
#include <dlfcn.h>
#include <stdio.h>
#include "frameworks.h"

static int failures;

static void check(const char *framework, const char *name, Class class)
{
    Dl_info info = {0};
    BOOL known = class && dladdr((__bridge const void *)class, &info) != 0;
    failures += !known;
    printf("%s %s %s\n", known ? "ok" : "FAIL", framework, name);
}

int main(void)
{
    @autoreleasepool {
#define CHECK(framework, name) check(#framework, #name, [name class]);
        FRAMEWORK_CLASSES(CHECK)
#undef CHECK
        nw_path_monitor_t monitor = nw_path_monitor_create();
        failures += monitor == nil;
        printf("%s Network nw_path_monitor_create\n", monitor ? "ok" : "FAIL");
        CAMetalLayer *layer = [CAMetalLayer layer];
        layer.bounds = CGRectMake(0, 0, 32, 32);
        BOOL waits = [layer nextDrawable] == nil;
        layer.device = MTLCreateSystemDefaultDevice();
        id<CAMetalDrawable> drawable = [layer nextDrawable];
        BOOL draws = waits && (layer.device ? drawable.layer == layer && drawable.texture.width == 32 : drawable == nil);
        failures += !draws;
        printf("%s QuartzCore nextDrawable, Metal device %d\n", draws ? "ok" : "FAIL", layer.device != nil);
        printf("GATEWAY-DONE %d\n", failures);
    }
    return failures != 0;
}
