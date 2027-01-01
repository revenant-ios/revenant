#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>

int main(void)
{
    @autoreleasepool {
        printf("%s\n", [kCARendererColorSpace UTF8String]);
    }
    return 0;
}
