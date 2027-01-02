#import "../app/revenant_check.h"
#import <CoreGraphics/CoreGraphics.h>
#import "colour_conversion_srgb.h"
#import "colour_conversion_generic.h"

static CGColorSpaceRef revenant_profile_space(const unsigned char *bytes, unsigned long length)
{
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, length, NULL);
    const CGFloat range[6] = {0, 1, 0, 1, 0, 1};
    CGColorSpaceRef space = CGColorSpaceCreateICCBased(3, range, provider, NULL);
    CGDataProviderRelease(provider);
    return space;
}

static void revenant_check(NSString *check, BOOL ok, int negative, NSString *detail)
{
    revenant_expect_true(check, ok != (BOOL)negative, detail);
}

REVENANT_CASE(colour_conversion)
{
    CGColorSpaceRef srgb = revenant_profile_space(revenant_srgb_profile, revenant_srgb_profile_length);
    CGColorSpaceRef generic = revenant_profile_space(revenant_generic_profile, revenant_generic_profile_length);
    CGColorSpaceRef device = CGColorSpaceCreateDeviceRGB();
    CGColorSpaceRef named = CGColorSpaceCreateWithName(kCGColorSpaceGenericRGB);
    revenant_check(@"the sRGB profile makes a colour space on this release", srgb != NULL, negative, @"NULL");
    revenant_check(@"the generic RGB profile makes a colour space on this release", generic != NULL, negative, @"NULL");
    revenant_check(@"the type the GetTypeID function names is registered", CGColorConversionInfoGetTypeID() != 0, negative, @"0");

    revenant_check(@"the same space converts to nothing", CGColorConversionInfoCreate(generic, generic) == NULL, negative, @"not NULL");
    revenant_check(@"an uncalibrated space converts to nothing", CGColorConversionInfoCreate(device, generic) == NULL, negative, @"not NULL");
    revenant_check(@"no source converts to nothing", CGColorConversionInfoCreate(NULL, generic) == NULL, negative, @"not NULL");
    revenant_check(@"the named generic RGB space, the device space on this release, converts to nothing",
                   CGColorConversionInfoCreate(named, srgb) == NULL, negative, @"not NULL");
    revenant_check(@"a conversion between two calibrated spaces is not created, as the colour engine of this release cannot convert between them",
                   CGColorConversionInfoCreate(srgb, generic) == NULL, negative, @"not NULL");

    CGColorConversionInfoRef listed = CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformFromSpace,
                                                                         kCGRenderingIntentDefault, generic,
                                                                         kCGColorConversionTransformToSpace, kCGRenderingIntentDefault, NULL);
    revenant_check(@"a from-space and a to-space list is not created on this release", listed == NULL, negative, @"not NULL");
    CGColorConversionInfoRef implicit = CGColorConversionInfoCreateFromList(NULL, srgb, kCGColorConversionTransformApplySpace,
                                                                           kCGRenderingIntentDefault, NULL);
    revenant_check(@"a list with an implicit device end is not created on this release", implicit == NULL, negative, @"not NULL");

    CFErrorRef error = NULL;
    CGColorConversionInfoRef toneMapped = CGColorConversionInfoCreateForToneMapping(srgb, 1.0f, generic, 1.0f, kCGToneMappingITURecommended, NULL, &error);
    revenant_check(@"tone mapping is not created on this release", toneMapped == NULL, negative, @"not NULL");
    revenant_check(@"tone mapping reports an error", error != NULL, negative, @"no error");
    if (error)
        CFRelease(error);

    uint8_t in[4] = {255, 0, 0, 255};
    uint8_t out[4] = {0, 0, 0, 0};
    CGColorBufferFormat format = {0, kCGImageAlphaNoneSkipLast, 8, 32, 4};
    revenant_check(@"a conversion with no info converts nothing", !CGColorConversionInfoConvertData(NULL, 1, 1, out, format, in, format, NULL), negative,
                   @"converted");

    CGColorSpaceRelease(srgb);
    CGColorSpaceRelease(generic);
    CGColorSpaceRelease(device);
    CGColorSpaceRelease(named);
}
