#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

CGColorConversionInfoRef __revenant_fb_CGColorConversionInfoCreate(CGColorSpaceRef src, CGColorSpaceRef dst);
CGColorConversionInfoRef __revenant_fb_CGColorConversionInfoCreateFromList(CFDictionaryRef options, CGColorSpaceRef space,
                                                                         CGColorConversionInfoTransformType transform, CGColorRenderingIntent intent, ...);

int main(void)
{
    @autoreleasepool {
        CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
        CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
        int failures = 0;

        CGColorConversionInfoRef single = __revenant_fb_CGColorConversionInfoCreate(srgb, p3);
        if (!single) {
            printf("single pair: no conversion\n");
            failures++;
        }
        CFRelease(single);

        CGColorConversionInfoRef refusedSecond = __revenant_fb_CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformFromSpace,
                                                                                                 kCGRenderingIntentDefault, p3, kCGColorConversionTransformToSpace,
                                                                                                 kCGRenderingIntentDefault, device, kCGColorConversionTransformFromSpace,
                                                                                                 kCGRenderingIntentDefault, p3, kCGColorConversionTransformToSpace,
                                                                                                 kCGRenderingIntentDefault, NULL);
        if (refusedSecond) {
            printf("a list whose second pair is refused made a conversion\n");
            failures++;
            CFRelease(refusedSecond);
        }

        CGColorConversionInfoRef chain = __revenant_fb_CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformFromSpace,
                                                                                          kCGRenderingIntentDefault, p3, kCGColorConversionTransformToSpace,
                                                                                          kCGRenderingIntentDefault, p3, kCGColorConversionTransformFromSpace,
                                                                                          kCGRenderingIntentDefault, srgb, kCGColorConversionTransformToSpace,
                                                                                          kCGRenderingIntentDefault, NULL);
        if (!chain) {
            printf("a two-pair list made no conversion\n");
            failures++;
        }
        CFRelease(chain);

        CGColorSpaceRelease(srgb);
        CGColorSpaceRelease(p3);
        CGColorSpaceRelease(device);
        if (failures == 0)
            printf("conversion list test passed\n");
        return failures;
    }
}
