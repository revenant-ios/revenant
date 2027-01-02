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

REVENANT_CASE(colour_conversion)
{
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGColorSpaceRef adobe = CGColorSpaceCreateWithName(kCGColorSpaceAdobeRGB1998);
    CGColorSpaceRef romm = CGColorSpaceCreateWithName(kCGColorSpaceROMMRGB);
    CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
    CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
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

    const NSUInteger width = 1280, height = 720;
    const size_t rowBytes = width * 4;
    uint8_t *frame = malloc(rowBytes * height), *out = malloc(rowBytes * height);
    for (size_t i = 0; i < rowBytes * height; i++)
        frame[i] = (uint8_t)(i * 7 + (i >> 9));
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    BOOL frameOK = toP3 && CGColorConversionInfoConvertData(toP3, width, height, out, revenant_rgba8, frame, revenant_rgba8, NULL);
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
    CGColorSpaceRelease(device);
}
