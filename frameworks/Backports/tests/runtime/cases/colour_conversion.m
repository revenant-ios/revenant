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

static NSString *revenant_describe(CGColorRef colour)
{
    if (!colour)
        return @"NULL";
    NSMutableString *text = [NSMutableString stringWithFormat:@"%zu components:", CGColorGetNumberOfComponents(colour)];
    const CGFloat *components = CGColorGetComponents(colour);
    for (size_t i = 0; i < CGColorGetNumberOfComponents(colour); i++)
        [text appendFormat:@" %.5f", components[i]];
    return text;
}

static NSString *revenant_describe_expected(const CGFloat *expected, size_t count)
{
    NSMutableString *text = [NSMutableString stringWithString:@"expected"];
    for (size_t i = 0; i < count; i++)
        [text appendFormat:@" %.5f", expected[i]];
    return text;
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

static void revenant_release_colour(CGColorRef colour)
{
    if (colour)
        CGColorRelease(colour);
}

static void revenant_release_space(CGColorSpaceRef space)
{
    if (space)
        CGColorSpaceRelease(space);
}

static void revenant_release_info(CGColorConversionInfoRef info)
{
    if (info)
        CFRelease(info);
}

static BOOL revenant_drawn_cmyk(CGColorSpaceRef cmykSpace, CGColorSpaceRef rgbSpace, const CGFloat cmyk[4], CGFloat rgb[4])
{
    uint8_t pixels[4 * 4 * 4];
    memset(pixels, 0, sizeof pixels);
    CGContextRef context = CGBitmapContextCreate(pixels, 4, 4, 8, 16, rgbSpace, (CGBitmapInfo)kCGImageAlphaNoneSkipLast);
    if (!context)
        return NO;
    CGFloat components[5] = {cmyk[0], cmyk[1], cmyk[2], cmyk[3], 1};
    CGColorRef colour = CGColorCreate(cmykSpace, components);
    CGContextSetFillColorWithColor(context, colour);
    CGContextFillRect(context, CGRectMake(0, 0, 4, 4));
    for (int i = 0; i < 3; i++)
        rgb[i] = pixels[i] / 255.0;
    rgb[3] = 1;
    CGColorRelease(colour);
    CGContextRelease(context);
    return YES;
}

REVENANT_CASE(colour_conversion)
{
    CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGColorSpaceRef p3 = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    CGColorSpaceRef adobe = CGColorSpaceCreateWithName(kCGColorSpaceAdobeRGB1998);
    CGColorSpaceRef romm = CGColorSpaceCreateWithName(kCGColorSpaceROMMRGB);
    CGColorSpaceRef gray = CGColorSpaceCreateWithName(kCGColorSpaceGenericGrayGamma2_2);
    CGColorSpaceRef linear = CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB);
    CGColorSpaceRef linearGray = CGColorSpaceCreateWithName(kCGColorSpaceLinearGray);
    CGColorSpaceRef itu709 = CGColorSpaceCreateWithName(kCGColorSpaceITUR_709);
    CGColorSpaceRef itu2020 = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2020);
    CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
    CGColorSpaceRef deviceGray = CGColorSpaceCreateDeviceGray();
    CGColorSpaceRef deviceCMYK = CGColorSpaceCreateDeviceCMYK();

    revenant_check(@"the sRGB name makes a colour space", srgb != NULL, negative, @"NULL");
    revenant_check(@"the Display P3 name makes a colour space", p3 != NULL, negative, @"NULL");
    revenant_check(@"the Adobe RGB name makes a colour space", adobe != NULL, negative, @"NULL");
    revenant_check(@"the ROMM RGB name makes a colour space", romm != NULL, negative, @"NULL");
    revenant_check(@"the generic gray 2.2 name makes a colour space", gray != NULL, negative, @"NULL");
    revenant_check(@"the linear sRGB name makes a colour space", linear != NULL, negative, @"NULL");
    revenant_check(@"the linear gray name makes a colour space", linearGray != NULL, negative, @"NULL");
    revenant_check(@"the ITU-R 709 name makes a colour space", itu709 != NULL, negative, @"NULL");
    revenant_check(@"the ITU-R 2020 name makes a colour space", itu2020 != NULL, negative, @"NULL");
    if (linearGray)
        revenant_check(@"the linear gray space has one colour component", CGColorSpaceGetNumberOfComponents(linearGray) == 1, negative,
                       [NSString stringWithFormat:@"%zu", CGColorSpaceGetNumberOfComponents(linearGray)]);

    CGColorConversionInfoRef toP3 = CGColorConversionInfoCreate(srgb, p3);
    revenant_check(@"sRGB to Display P3 is created", toP3 != NULL, negative, @"NULL");
    uint8_t red[4] = {255, 0, 0, 255}, converted[4] = {0, 0, 0, 0};
    BOOL ran = toP3 && revenant_convert_pixel(toP3, red, converted);
    revenant_check(@"the conversion of a pixel runs", ran, negative, @"refused");
    revenant_check(@"sRGB red becomes the Apple value in Display P3",
                   ran && revenant_near(converted[0], 234) && revenant_near(converted[1], 51) && revenant_near(converted[2], 35), negative,
                   [NSString stringWithFormat:@"%d %d %d, expected 234 51 35", converted[0], converted[1], converted[2]]);
    revenant_check(@"alpha passes through unchanged", ran && converted[3] == 255, negative, [NSString stringWithFormat:@"%d", converted[3]]);

    CGColorConversionInfoRef same = CGColorConversionInfoCreate(srgb, srgb);
    revenant_check(@"the same space converts to nothing", same == NULL, negative, @"not NULL");
    revenant_check(@"a device space converts to nothing", CGColorConversionInfoCreate(device, p3) == NULL, negative, @"not NULL");
    revenant_check(@"no source converts to nothing", CGColorConversionInfoCreate(NULL, p3) == NULL, negative, @"not NULL");
    revenant_release_info(same);

    CGColorConversionInfoRef toRomm = CGColorConversionInfoCreate(p3, romm);
    CGColorConversionInfoRef chain = CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformFromSpace,
                                                                        kCGRenderingIntentDefault, p3, kCGColorConversionTransformToSpace,
                                                                        kCGRenderingIntentDefault, p3, kCGColorConversionTransformFromSpace,
                                                                        kCGRenderingIntentDefault, romm, kCGColorConversionTransformToSpace,
                                                                        kCGRenderingIntentDefault, NULL);
    revenant_check(@"a four-entry list makes a chained conversion", chain != NULL, negative, @"NULL");
    uint8_t pixel[4] = {200, 120, 40, 255}, between[4] = {0, 0, 0, 0}, sequential[4] = {0, 0, 0, 0}, chained[4] = {0, 0, 0, 0};
    BOOL stepped = toP3 && toRomm && revenant_convert_pixel(toP3, pixel, between) && revenant_convert_pixel(toRomm, between, sequential);
    BOOL chainedOK = chain && revenant_convert_pixel(chain, pixel, chained);
    revenant_check(@"the chain equals the two conversions in sequence",
                   stepped && chainedOK && revenant_near(chained[0], sequential[0]) && revenant_near(chained[1], sequential[1])
                   && revenant_near(chained[2], sequential[2]), negative,
                   [NSString stringWithFormat:@"chain %d %d %d, sequence %d %d %d", chained[0], chained[1], chained[2], sequential[0], sequential[1], sequential[2]]);

    CGFloat srgbRed[4] = {1, 0, 0, 1};
    CGColorRef red8 = CGColorCreate(srgb, srgbRed);
    CGColorRef matched = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, red8, NULL);
    const CGFloat p3Red[4] = {234.0 / 255, 51.0 / 255, 35.0 / 255, 1};
    revenant_check(@"matching sRGB red to Display P3 gives the Apple components",
                   revenant_components_near(matched, p3Red, 4, 1.0 / 255), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matched), revenant_describe_expected(p3Red, 4)]);
    CGColorRef matchedGray = CGColorCreateCopyByMatchingToColorSpace(gray, kCGRenderingIntentDefault, red8, NULL);
    revenant_check(@"matching sRGB red to generic gray 2.2 gives a gray colour", matchedGray != NULL && CGColorGetNumberOfComponents(matchedGray) == 2,
                   negative, revenant_describe(matchedGray));

    CGFloat deviceColour[4] = {1, .5, 0, 1}, deviceToP3[4] = {.9359, .5273, .1983, 1}, grey[2] = {.5, 1};
    CGFloat deviceGreyToSRGB[4] = {.5, .5, .5, 1}, srgbToCMYK[5] = {0, .5, 1, 0, 1};
    CGColorRef deviceRGBColour = CGColorCreate(device, deviceColour);
    CGColorRef sameSRGB = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, deviceRGBColour, NULL);
    revenant_check(@"a device RGB colour matches to sRGB as the same colour", revenant_components_near(sameSRGB, deviceColour, 4, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(sameSRGB), revenant_describe_expected(deviceColour, 4)]);
    CGColorRef matchedP3 = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, deviceRGBColour, NULL);
    revenant_check(@"a device RGB colour matches to Display P3 as the Apple value", revenant_components_near(matchedP3, deviceToP3, 4, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matchedP3), revenant_describe_expected(deviceToP3, 4)]);
    CGColorRef deviceGreyColour = CGColorCreate(deviceGray, grey);
    CGColorRef matchedGrey = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, deviceGreyColour, NULL);
    revenant_check(@"a device grey .5 matches to sRGB as .5", revenant_components_near(matchedGrey, deviceGreyToSRGB, 4, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matchedGrey), revenant_describe_expected(deviceGreyToSRGB, 4)]);
    CGFloat cmykGrid[][4] = {{0, 0, 0, 0}, {1, 0, 0, 0}, {0, 1, 0, 0}, {0, 0, 1, 0}, {0, 0, 0, 1}, {1, 1, 0, 0}, {.5, 0, 0, 0}, {0, .5, 0, .25}, {.2, .4, .6, .1}, {1, .5, 0, 0}, {1, 1, 1, 0}, {0, 0, 0, .5}};
    NSMutableString *cmykMismatches = [NSMutableString string];
    for (size_t point = 0; point < sizeof cmykGrid / sizeof cmykGrid[0]; point++) {
        for (int alphaStep = 0; alphaStep < 2; alphaStep++) {
            CGFloat alpha = alphaStep ? .5 : 1;
            CGFloat drawn[4] = {0, 0, 0, 1};
            BOOL drawable = revenant_drawn_cmyk(deviceCMYK, device, cmykGrid[point], drawn);
            drawn[3] = alpha;
            CGFloat components[5] = {cmykGrid[point][0], cmykGrid[point][1], cmykGrid[point][2], cmykGrid[point][3], alpha};
            CGColorRef colour = CGColorCreate(deviceCMYK, components);
            CGColorRef matched = CGColorCreateCopyByMatchingToColorSpace(srgb, kCGRenderingIntentDefault, colour, NULL);
            if (!drawable || !revenant_components_near(matched, drawn, 4, 1.5 / 255))
                [cmykMismatches appendFormat:@"cmyk %g %g %g %g alpha %g: %@, drawn %@; ", cmykGrid[point][0], cmykGrid[point][1], cmykGrid[point][2], cmykGrid[point][3], alpha,
                                             revenant_describe(matched), revenant_describe_expected(drawn, 4)];
            revenant_release_colour(matched);
            revenant_release_colour(colour);
        }
    }
    revenant_check(@"device CMYK colours match to sRGB as the system draws them in a device RGB bitmap, within one 8-bit step, at alpha 1 and .5", cmykMismatches.length == 0, negative,
                   cmykMismatches.length ? cmykMismatches : @"all 24 colours of the grid agree, the alpha .5 ones with half the alpha");
    CGColorRef srgbColour = CGColorCreate(srgb, deviceColour);
    CGColorRef matchedToCMYK = CGColorCreateCopyByMatchingToColorSpace(deviceCMYK, kCGRenderingIntentDefault, srgbColour, NULL);
    revenant_check(@"an sRGB colour matches to device CMYK by the plain formula, which the system cannot draw into a CMYK bitmap", revenant_components_near(matchedToCMYK, srgbToCMYK, 5, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matchedToCMYK), revenant_describe_expected(srgbToCMYK, 5)]);
    CGFloat srgbHalf[4] = {1, .5, 0, .5}, srgbToCMYKHalf[5] = {0, .5, 1, 0, .5};
    CGColorRef matchedToCMYKHalf = CGColorCreateCopyByMatchingToColorSpace(deviceCMYK, kCGRenderingIntentDefault, CGColorCreate(srgb, srgbHalf), NULL);
    revenant_check(@"an sRGB colour at alpha .5 matches to device CMYK by the formula with alpha .5", revenant_components_near(matchedToCMYKHalf, srgbToCMYKHalf, 5, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matchedToCMYKHalf), revenant_describe_expected(srgbToCMYKHalf, 5)]);
    revenant_release_colour(matchedToCMYKHalf);
    CGColorRef matchedToDevice = CGColorCreateCopyByMatchingToColorSpace(device, kCGRenderingIntentDefault, srgbColour, NULL);
    revenant_check(@"an sRGB colour matches to device RGB as the same colour", revenant_components_near(matchedToDevice, deviceColour, 4, .002), negative,
                   [NSString stringWithFormat:@"%@, %@", revenant_describe(matchedToDevice), revenant_describe_expected(deviceColour, 4)]);
    CGColorSpaceRef pattern = CGColorSpaceCreatePattern(NULL);
    CGColorRef matchedPattern = pattern ? CGColorCreateCopyByMatchingToColorSpace(pattern, kCGRenderingIntentDefault, deviceRGBColour, NULL) : NULL;
    revenant_check(@"a pattern destination matches to nothing", matchedPattern == NULL, negative, @"not NULL");
    revenant_release_space(pattern);

    const NSUInteger width = 1280, height = 720;
    const size_t rowBytes = width * 4;
    uint8_t *frame = malloc(rowBytes * height), *out = malloc(rowBytes * height);
    for (size_t i = 0; i < rowBytes * height; i++)
        frame[i] = (uint8_t)(i * 7 + (i >> 9));
    CGColorBufferFormat frameFormat = {0, (CGBitmapInfo)kCGImageAlphaLast, 8, 32, (uint32_t)rowBytes};
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    BOOL frameOK = toP3 && CGColorConversionInfoConvertData(toP3, width, height, out, frameFormat, frame, frameFormat, NULL);
    CFAbsoluteTime firstFrame = CFAbsoluteTimeGetCurrent() - started;
    double laterFrame = 0;
    for (int run = 0; run < 5 && frameOK; run++) {
        started = CFAbsoluteTimeGetCurrent();
        frameOK = CGColorConversionInfoConvertData(toP3, width, height, out, frameFormat, frame, frameFormat, NULL);
        laterFrame += CFAbsoluteTimeGetCurrent() - started;
    }
    NSLog(@"revenant colour timing: ConvertData of a 1280x720 RGBA8 frame, sRGB to Display P3: first %.4f s, later mean %.4f s over 5 runs", firstFrame, laterFrame / 5);
    revenant_check(@"a 1280x720 frame converts", frameOK, negative, @"refused");
    uint8_t first[4] = {0, 0, 0, 0};
    revenant_check(@"the frame's first pixel matches the pixel conversion",
                   frameOK && revenant_convert_pixel(toP3, frame, first) && memcmp(first, out, 4) == 0, negative,
                   [NSString stringWithFormat:@"frame %d %d %d %d, pixel %d %d %d %d", out[0], out[1], out[2], out[3], first[0], first[1], first[2], first[3]]);
    free(frame);
    free(out);

    CGColorRef firstMatch = NULL, laterMatch = NULL;
    CFAbsoluteTime matchStart = CFAbsoluteTimeGetCurrent();
    firstMatch = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, red8, NULL);
    CFAbsoluteTime firstMatchTime = CFAbsoluteTimeGetCurrent() - matchStart;
    double laterMatchTime = 0;
    for (int run = 0; run < 100; run++) {
        matchStart = CFAbsoluteTimeGetCurrent();
        laterMatch = CGColorCreateCopyByMatchingToColorSpace(p3, kCGRenderingIntentDefault, red8, NULL);
        laterMatchTime += CFAbsoluteTimeGetCurrent() - matchStart;
        revenant_release_colour(laterMatch);
    }
    NSLog(@"revenant colour timing: one colour match, sRGB red to Display P3: first %.6f s, later mean %.6f s over 100 runs", firstMatchTime, laterMatchTime / 100);
    revenant_release_colour(firstMatch);

    CGColorConversionInfoRef none = NULL;
    {
        static const int levelsOfGrid[17] = {0, 16, 32, 48, 64, 80, 96, 112, 128, 143, 159, 175, 191, 207, 223, 239, 255};
        NSUInteger grid = 17 * 17 * 17, count = grid + 4000, bad = 0;
        uint8_t *input = malloc(count * 4), *eight = malloc(count * 4), *wide = malloc(count * 8);
        NSUInteger n = 0;
        for (int r = 0; r < 17; r++)
            for (int g = 0; g < 17; g++)
                for (int b = 0; b < 17; b++, n++) {
                    input[n * 4] = (uint8_t)levelsOfGrid[r];
                    input[n * 4 + 1] = (uint8_t)levelsOfGrid[g];
                    input[n * 4 + 2] = (uint8_t)levelsOfGrid[b];
                    input[n * 4 + 3] = (uint8_t)levelsOfGrid[(r + g + b) % 17];
                }
        srand(20260102);
        for (NSUInteger i = grid * 4; i < count * 4; i++)
            input[i] = (uint8_t)(rand() & 255);
        CGColorBufferFormat out8 = {0, (CGBitmapInfo)kCGImageAlphaLast, 8, 32, count * 4};
        CGColorBufferFormat out16 = {0, (CGBitmapInfo)(kCGImageAlphaLast | kCGBitmapByteOrder16Big), 16, 64, count * 8};
        for (int premultiplied = 0; premultiplied < 2; premultiplied++) {
            CGBitmapInfo alphaInfo = premultiplied ? (CGBitmapInfo)kCGImageAlphaPremultipliedLast : (CGBitmapInfo)kCGImageAlphaLast;
            CGColorBufferFormat in8 = {0, alphaInfo, 8, 32, count * 4};
            BOOL converted = toP3 && CGColorConversionInfoConvertData(toP3, count, 1, eight, out8, input, in8, NULL)
                             && CGColorConversionInfoConvertData(toP3, count, 1, wide, out16, input, in8, NULL);
            int worst = 0;
            NSUInteger outOfTolerance = 0;
            for (NSUInteger p = 0; p < count; p++)
                for (int k = 0; k < 4; k++) {
                    int eightValue = eight[p * 4 + k];
                    int wideValue = (wide[p * 8 + 2 * k] << 8) | wide[p * 8 + 2 * k + 1];
                    int diff = abs(eightValue - (wideValue + 128) / 257);
                    if (diff > worst)
                        worst = diff;
                    if (diff > (k == 3 ? 0 : 1))
                        outOfTolerance++;
                }
            bad += outOfTolerance;
            revenant_check(premultiplied ? @"the 8-bit conversion of premultiplied input is within one step of the 16-bit conversion on a grid and random pixels"
                                         : @"the 8-bit conversion is within one step of the 16-bit conversion on a grid and random pixels",
                           converted && outOfTolerance == 0, negative,
                           [NSString stringWithFormat:@"converted %d, largest difference %d step, pixels out of tolerance %lu", converted, worst, (unsigned long)outOfTolerance]);
        }
        free(input);
        free(eight);
        free(wide);
    }
    revenant_check(@"a conversion with no info converts nothing", !CGColorConversionInfoConvertData(none, 1, 1, converted, revenant_rgba8, red, revenant_rgba8, NULL),
                   negative, @"converted");

    revenant_release_colour(deviceRGBColour);
    revenant_release_colour(sameSRGB);
    revenant_release_colour(matchedP3);
    revenant_release_colour(deviceGreyColour);
    revenant_release_colour(matchedGrey);
    revenant_release_colour(srgbColour);
    revenant_release_colour(matchedToCMYK);
    revenant_release_colour(matchedToDevice);
    revenant_release_colour(red8);
    revenant_release_colour(matched);
    revenant_release_colour(matchedGray);
    revenant_release_info(toP3);
    revenant_release_info(toRomm);
    revenant_release_info(chain);
    revenant_release_space(srgb);
    revenant_release_space(p3);
    revenant_release_space(adobe);
    revenant_release_space(romm);
    revenant_release_space(gray);
    revenant_release_space(linear);
    revenant_release_space(linearGray);
    revenant_release_space(itu709);
    revenant_release_space(itu2020);
    revenant_release_space(device);
    revenant_release_space(deviceGray);
    revenant_release_space(deviceCMYK);
}
