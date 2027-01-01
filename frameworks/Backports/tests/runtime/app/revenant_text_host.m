#import "revenant_check.h"
#import <UIKit/UIKit.h>

void revenant_text_host(void)
{
    (void)[UIApplication sharedApplication];
    void *graphics = dlopen("/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices", RTLD_NOW);
    void (*initialize)(void) = graphics ? dlsym(graphics, "GSInitialize") : NULL;
    void (*webkit)(void) = dlsym(RTLD_DEFAULT, "WebKitInitialize");
    printf("text host: GSInitialize %d, WebKitInitialize %d\n", initialize != NULL, webkit != NULL);
    fflush(stdout);
    if (initialize)
        initialize();
    if (webkit)
        webkit();
}
