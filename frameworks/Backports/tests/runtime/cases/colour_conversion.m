#import "../app/revenant_check.h"
#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

static void revenant_check(NSString *check, BOOL ok, int negative, NSString *detail)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

static BOOL revenant_near(int value, int expected)
{
    return abs(value - expected) <= 1;
}

static const CGColorBufferFormat revenant_rgba8 = {0, (CGBitmapInfo)kCGImageAlphaLast, 8, 32, 4};

static BOOL revenant_convert_pixel(CGColorConversionInfoRef info, const uint8_t in[4], uint8_t out[4])
{
    return CGColorConversionInfoConvertData(info, 1, 1, out, revenant_rgba8, in, revenant_rgba8, NULL);
}

static BOOL revenant_components_near(CGColorRef colour, const CGFloat *expected, size_t count, CGFloat tolerance)
{
    if (!colour || CGColorGetNumberOfComponents(colour) != count)
        return NO;
    const CGFloat *components = CGColorGetComponents(colour);
    for (size_t i = 0; i < count; i++)
        if (fabs(components[i] - expected[i]) > tolerance)
            return NO;
    return YES;
}

REVENANT_CASE(colour_conversion)
{
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGColorSpaceRef adobe = CGColorSpaceCreateWithName(kCGColorSpaceAdobeRGB1998);
    CGColorSpaceRef romm = CGColorSpaceCreateWithName(kCGColorSpaceROMMRGB);
    CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
    CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
    CGColorSpaceRef linear = CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB);
    CGColorSpaceRef linearGray = CGColorSpaceCreateWithName(kCGColorSpaceLinearGray);
    CGColorSpaceRef itu709 = CGColorSpaceCreateWithName(kCGColorSpaceITUR_709);
    CGColorSpaceRef itu2020 = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2020);
    revenant_check(@"the linear sRGB name makes a colour space", linear != NULL, negative, @"NULL");
    revenant_check(@"the linear gray name makes a colour space", linearGray != NULL, negative, @"NULL");
    revenant_check(@"the ITU-R 709 name makes a colour space", itu709 != NULL, negative, @"NULL");
    revenant_check(@"the ITU-R 2020 name makes a colour space", itu2020 != NULL, negative, @"NULL");
    CGColorConversionInfoRef toITU709 = CGColorConversionInfoCreate(srgb, itu709);
    revenant_check(@"sRGB to ITU-R 709 is created", toITU709 != NULL, negative, @"NULL");
    if (toITU709)
        CFRelease(toITU709);
    revenant_check(@"the sRGB name makes a colour space", srgb != NULL, negative, @"NULL");
    revenant_check(@"the Display P3 name makes a colour space", p3 != NULL, negative, @"NULL");
    revenant_check(@"the Adobe RGB name makes a colour space", adobe != NULL, negative, @"NULL");
    revenant_check(@"the ROMM RGB name makes a colour space", romm != NULL, negative, @"NULL");
    revenant_check(@"the generic gray 2.2 name makes a colour space", gray != NULL, negative, @"NULL");

    CGColorConversionInfoRef toP3 = CGColorConversionInfoCreate(srgb, p3);
    revenant_check(@"sRGB to Display P3 is created", toP3 != NULL, negative, @"NULL");
    uint8_t red[4] = {255, 0, 0, 255}, converted[4] = {0, 0, 0, 0};
    revenant_check(@"the conversion of a pixel runs", revenant_convert_pixel(toP3, red, converted), negative, @"refused");
    revenant_check(@"sRGB red becomes the Apple value in Display P3",
                   revenant_near(converted[0], 234) && revenant_near(converted[1], 51) && revenant_near(converted[2], 35), negative,
                   [NSString stringWithFormat:@"%d %d %d", converted[0], converted[1], converted[2]]);
    revenant_check(@"alpha passes through unchanged", converted[3] == 255, negative, [NSString stringWithFormat:@"%d", converted[3]]);

    CGColorConversionInfoRef same = CGColorConversionInfoCreate(srgb, srgb);
    revenant_check(@"the same space converts to nothing", same == NULL, negative, @"not NULL");
    revenant_check(@"a device space converts to nothing", CGColorConversionInfoCreate(device, p3) == NULL, negative, @"not NULL");
    revenant_check(@"no source converts to nothing", CGColorConversionInfoCreate(NULL, p3) == NULL, negative, @"not NULL");

    CGColorConversionInfoRef toRomm = CGColorConversionInfoCreate(p3, romm);
    CGColorConversionInfoRef chain = CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformFromSpace,
                                                                        kCGRenderingIntentDefault, p3, kCGColorConversionTransformToSpace,
                                                                        kCGRenderingIntentDefault, p3, kCGColorConversionTransformFromSpace,
                                                                        kCGRenderingIntentDefault, romm, kCGColorConversionTransformToSpace,
                                                                        kCGRenderingIntentDefault, NULL);
    revenant_check(@"a four-entry list makes a chained conversion", chain != NULL, negative, @"NULL");
    uint8_t pixel[4] = {200, 120, 40, 255}, between[4] = {0, 0, 0, 0}, sequential[4] = {0, 0, 0, 0}, chained[4] = {0, 0, 0, 0};
    BOOL stepped = revenant_convert_pixel(toP3, pixel, between) && revenant_convert_pixel(toRomm, between, sequential);
    BOOL chainedOK = chain && revenant_convert_pixel(chain, pixel, chained);
    revenant_check(@"the chain equals the two conversions in sequence",
                   stepped && chainedOK && revenant_near(chained[0], sequential[0]) && revenant_near(chained[1], sequential[1])
                   && revenant_near(chained[2], sequential[2]), negative,
                   [NSString stringWithFormat:@"chain %d %d %d, sequence %d %d %d", chained[0], chained[1], chained[2], sequential[0], sequential[1], sequential[2]]);

    CGColorRef red8 = CGColorCreate(srgb, (CGFloat[]){1, 0, 0, 1});
    CGColorRef matched = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, red8, NULL);
    const CGFloat *components = matched ? CGColorGetComponents(matched) : NULL;
    revenant_check(@"matching sRGB red to Display P3 gives the Apple components",
                   components != NULL && fabs(components[0] * 255 - 234) <= 1 && fabs(components[1] * 255 - 51) <= 1
                   && fabs(components[2] * 255 - 35) <= 1, negative, @"components differ");
    CGColorRef matchedGray = CGColorCreateCopyByMatchingToColorSpace(gray, kCGRenderingIntentDefault, red8, NULL);
    revenant_check(@"matching to generic gray 2.2 gives a gray colour", matchedGray != NULL && CGColorGetNumberOfComponents(matchedGray) == 2,
                   negative, @"NULL or not gray");

    CGColorSpaceRef deviceRGB = CGColorSpaceCreateDeviceRGB();
    CGColorSpaceRef deviceGray = CGColorSpaceCreateDeviceGray();
    CGColorSpaceRef deviceCMYK = CGColorSpaceCreateDeviceCMYK();
    const CGFloat deviceColour[4] = {1, .5, 0, 1}, deviceToP3[4] = {.9359, .5273, .1983, 1}, grey[2] = {.5, 1}, cmyk[5] = {1, .5, 0, 0, 1};
    const CGFloat cmykToSRGB[4] = {0, .0098, .0726, 1}, srgbToCMYK[6] = {.0007, .5450, .8715, .0021, 1};
    CGColorRef deviceColourRef = CGColorCreate(deviceRGB, deviceColour);
    CGColorRef matchedSame = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, deviceColourRef, NULL);
    CGColorRef matchedP3 = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, deviceColourRef, NULL);
    revenant_check(@"a device RGB colour matches to sRGB as the same colour", revenant_components_near(matchedSame, deviceColour, 4, .002), negative,
                   @"differs");
    revenant_check(@"a device RGB colour matches to Display P3 as the Apple value", revenant_components_near(matchedP3, deviceToP3, 4, .002), negative,
                   @"differs");
    CGColorRef greyColour = CGColorCreate(deviceGray, grey);
    CGColorRef matchedGrey = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, greyColour, NULL);
    const CGFloat greyToSRGB[2] = {.5, 1};
    revenant_check(@"a device grey .5 matches to sRGB as .5", revenant_components_near(matchedGrey, greyToSRGB, 2, .002), negative, @"differs");
    CGColorRef cmykColour = CGColorCreate(deviceCMYK, cmyk);
    CGColorRef matchedCMYK = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, cmykColour, NULL);
    revenant_check(@"a device CMYK colour matches to sRGB as the Apple value", revenant_components_near(matchedCMYK, cmykToSRGB, 4, .002), negative,
                   @"differs");
    CGColorRef srgbColour = CGColorCreate(srgb, deviceColour);
    CGColorRef matchedToCMYK = CGColorCreateCopyByMatchingToColorSpace(deviceCMYK, kCGRenderingIntentDefault, srgbColour, NULL);
    revenant_check(@"an sRGB colour matches to device CMYK as the Apple value", revenant_components_near(matchedToCMYK, srgbToCMYK, 5, .002), negative,
                   @"differs");
    CGColorRef matchedToDevice = CGColorCreateCopyByMatchingToColorSpace(deviceRGB, kCGRenderingIntentDefault, srgbColour, NULL);
    revenant_check(@"an sRGB colour matches to device RGB as the same colour", revenant_components_near(matchedToDevice, deviceColour, 4, .002), negative,
                   @"differs");
    CGColorSpaceRef pattern = CGColorSpaceCreatePattern(NULL);
    CGColorRef matchedPattern = CGColorCreateCopyByMatchingToColorSpace(pattern, kCGRenderingIntentDefault, deviceColourRef, NULL);
    revenant_check(@"a pattern destination matches to nothing", matchedPattern == NULL, negative, @"not NULL");
    CGColorSpaceRelease(pattern);
    CGColorRelease(deviceColourRef);
    CGColorRelease(matchedSame);
    CGColorRelease(matchedP3);
    CGColorRelease(greyColour);
    CGColorRelease(matchedGrey);
    CGColorRelease(cmykColour);
    CGColorRelease(matchedCMYK);
    CGColorRelease(srgbColour);
    CGColorRelease(matchedToCMYK);
    CGColorRelease(matchedToDevice);
    CGColorSpaceRelease(deviceRGB);
    CGColorSpaceRelease(deviceGray);
    CGColorSpaceRelease(deviceCMYK);

    const NSUInteger width = 1280, height = 720;
    const size_t rowBytes = width * 4;
    uint8_t *frame = malloc(rowBytes * height), *out = malloc(rowBytes * height);
    for (size_t i = 0; i < rowBytes * height; i++)
        frame[i] = (uint8_t)(i * 7 + (i >> 9));
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    CGColorBufferFormat frameFormat = {0, kCGImageAlphaLast, 8, 32, (uint32_t)rowBytes};
    BOOL frameOK = toP3 && CGColorConversionInfoConvertData(toP3, width, height, out, frameFormat, frame, frameFormat, NULL);
    NSLog(@"revenant colour: ConvertData of a 1280x720 RGBA frame took %.3f s", CFAbsoluteTimeGetCurrent() - started);
    revenant_check(@"a 1280x720 frame converts", frameOK, negative, @"refused");
    uint8_t first[4] = {0, 0, 0, 0};
    revenant_check(@"the frame's first pixel matches the pixel conversion",
                   frameOK && revenant_convert_pixel(toP3, frame, first) && memcmp(first, out, 4) == 0, negative, @"differs");
    free(frame);
    free(out);

    CGColorConversionInfoRef none = NULL;
    revenant_check(@"a conversion with no info converts nothing", !CGColorConversionInfoConvertData(none, 1, 1, converted, revenant_rgba8, red, revenant_rgba8, NULL),
                   negative, @"converted");

    CGColorRelease(red8);
    CGColorRelease(matched);
    CGColorRelease(matchedGray);
    CFRelease(toP3);
    CFRelease(toRomm);
    CFRelease(chain);
    CGColorSpaceRelease(srgb);
    CGColorSpaceRelease(p3);
    CGColorSpaceRelease(adobe);
    CGColorSpaceRelease(romm);
    CGColorSpaceRelease(gray);
    CGColorSpaceRelease(linear);
    CGColorSpaceRelease(linearGray);
    CGColorSpaceRelease(itu709);
    CGColorSpaceRelease(itu2020);
    CGColorSpaceRelease(device);
}
