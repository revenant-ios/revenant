#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdio.h>

CGColorRef __revenant_fb_CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options);

static int failures;

static void expect_formula(const char *name, CGColorSpaceRef space, CGColorRef colour, const CGFloat *expected, size_t count, double tolerance)
{
    CGColorRef ours = __revenant_fb_CGColorCreateCopyByMatchingToColorSpace(space, kCGRenderingIntentDefault, colour, NULL);
    double largest = 0;
    if (!ours || CGColorGetNumberOfComponents(ours) != count) {
        printf("%-34s NULL or a component count other than %zu\n", name, count);
        failures++;
        return;
    }
    const CGFloat *o = CGColorGetComponents(ours);
    for (size_t i = 0; i < count; i++)
        if (fabs(o[i] - expected[i]) > largest)
            largest = fabs(o[i] - expected[i]);
    printf("%-34s largest difference from the formula %.5f (tolerance %.5f); macOS is not compared here, as its CMYK is not iOS 6.1.3's\n", name, largest, tolerance);
    if (largest > tolerance)
        failures++;
}

static void formula_of(CGFloat r, CGFloat g, CGFloat b, CGFloat alpha, CGFloat out[5])
{
    CGFloat key = 1 - fmax(r, fmax(g, b));
    CGFloat scale = key < 1 ? 1 / (1 - key) : 0;
    out[0] = (1 - r - key) * scale;
    out[1] = (1 - g - key) * scale;
    out[2] = (1 - b - key) * scale;
    out[3] = key;
    out[4] = alpha;
}

static void compare(const char *name, CGColorSpaceRef space, CGColorRef colour, double tolerance)
{
    CGColorRef ours = __revenant_fb_CGColorCreateCopyByMatchingToColorSpace(space, kCGRenderingIntentDefault, colour, NULL);
    CGColorRef apple = CGColorCreateCopyByMatchingToColorSpace(space, kCGRenderingIntentDefault, colour, NULL);
    if (!ours || !apple) {
        printf("%-34s %s: ours %s, Apple %s\n", name, ours || apple ? "differs" : "both NULL", ours ? "colour" : "NULL", apple ? "colour" : "NULL");
        if ((ours == NULL) != (apple == NULL))
            failures++;
        return;
    }
    size_t count = CGColorGetNumberOfComponents(apple);
    double largest = 0;
    if (count != CGColorGetNumberOfComponents(ours)) {
        printf("%-34s component counts differ\n", name);
        failures++;
        return;
    }
    const CGFloat *a = CGColorGetComponents(apple), *o = CGColorGetComponents(ours);
    for (size_t i = 0; i < count; i++)
        if (fabs(a[i] - o[i]) > largest)
            largest = fabs(a[i] - o[i]);
    printf("%-34s largest difference %.5f (tolerance %.5f)\n", name, largest, tolerance);
    if (largest > tolerance)
        failures++;
    CGColorRelease(ours);
    CGColorRelease(apple);
}

int main(void)
{
    @autoreleasepool {
        CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
        CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        CGColorSpaceRef cmyk = CGColorSpaceCreateDeviceCMYK();
        CGFloat rgb[4] = {1, .5, 0, 1}, grey[2] = {.5, 1}, cmykComponents[5] = {1, .5, 0, 0, 1}, srgbRed[4] = {1, 0, 0, 1}, p3Green[4] = {0, 1, 0, 1};

        CGColorRef deviceRGB = CGColorCreate(device, rgb);
        compare("device RGB -> sRGB", srgb, deviceRGB, 1e-3);
        compare("device RGB -> Display P3", p3, deviceRGB, 1e-3);
        compare("device grey .5 -> sRGB", srgb, CGColorCreate(gray, grey), 1e-3);
        compare("device CMYK -> sRGB", srgb, CGColorCreate(cmyk, cmykComponents), 1e-3);
        compare("sRGB -> device RGB", device, CGColorCreate(srgb, rgb), 1e-3);
        expect_formula("sRGB -> device CMYK by the plain formula", cmyk, CGColorCreate(srgb, rgb), (CGFloat[5]){0, .5, 1, 0, 1}, 5, 1e-3);
        compare("Display P3 green -> sRGB", srgb, CGColorCreate(p3, p3Green), 6e-3);
        compare("sRGB red -> Display P3", p3, CGColorCreate(srgb, srgbRed), 6e-3);
        CGFloat deviceRGBHalf[4] = {1, .5, 0, .5}, greyHalf[2] = {.5, .5}, cmykHalf[5] = {1, .5, 0, 0, .5}, srgbRedHalf[4] = {1, 0, 0, .5};
        compare("device RGB alpha .5 -> sRGB", srgb, CGColorCreate(device, deviceRGBHalf), 1e-3);
        compare("device grey alpha .5 -> sRGB", srgb, CGColorCreate(gray, greyHalf), 1e-3);
        compare("device CMYK alpha .5 -> sRGB", srgb, CGColorCreate(cmyk, cmykHalf), 1e-3);
        compare("device CMYK -> device RGB", device, CGColorCreate(cmyk, cmykComponents), 3.0 / 255);
        compare("sRGB red alpha .5 -> Display P3", p3, CGColorCreate(srgb, srgbRedHalf), 6e-3);
        CGFloat formulaHalf[5];
        formula_of(1, .5, 0, .5, formulaHalf);
        expect_formula("sRGB alpha .5 -> device CMYK", cmyk, CGColorCreate(srgb, deviceRGBHalf), formulaHalf, 5, 1e-3);
        CGColorRef p3GreenRGB = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, CGColorCreate(p3, p3Green), NULL);
        if (p3GreenRGB && CGColorGetNumberOfComponents(p3GreenRGB) == 4) {
            const CGFloat *rgbOfP3 = CGColorGetComponents(p3GreenRGB);
            CGFloat fromP3[5];
            formula_of(rgbOfP3[0], rgbOfP3[1], rgbOfP3[2], 1, fromP3);
            expect_formula("Display P3 green -> device CMYK", cmyk, CGColorCreate(p3, p3Green), fromP3, 5, 6e-3);
        } else {
            printf("%-34s the sRGB match is NULL\n", "Display P3 green -> device CMYK");
            failures++;
        }
        CGColorRelease(p3GreenRGB);

        CGColorSpaceRef pattern = CGColorSpaceCreatePattern(NULL);
        CGColorRef patternColour = CGColorCreateGenericRGB(1, 0, 0, 1);
        CGColorRef ours = __revenant_fb_CGColorCreateCopyByMatchingToColorSpace(pattern, kCGRenderingIntentDefault, patternColour, NULL);
        printf("%-34s %s\n", "pattern destination", ours ? "colour" : "NULL");
        if (ours)
            failures++;
        CGColorSpaceRelease(pattern);
        CGColorSpaceRelease(srgb);
        CGColorSpaceRelease(p3);
        CGColorSpaceRelease(device);
        CGColorSpaceRelease(gray);
        CGColorSpaceRelease(cmyk);
    }
    printf("%s\n", failures ? "colour matching test FAILED" : "colour matching test passed");
    return failures ? 1 : 0;
}
