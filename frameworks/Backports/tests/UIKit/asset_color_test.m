#import <Foundation/Foundation.h>
#import <math.h>
#import "RevenantAssetColor.h"
#import "check.h"
#import "asset_catalog_support.h"

static const NSInteger AnyGamut = -1;

static RevenantAssetVariant variant(uint16_t idiom, uint16_t appearance, uint16_t gamut)
{
    return (RevenantAssetVariant){.idiom = idiom, .scale = 1, .appearance = appearance, .gamut = gamut, .horizontalSizeClass = 0, .verticalSizeClass = 0};
}

static double clamped(double component)
{
    return component < 0 ? 0 : (component > 1 ? 1 : component);
}

static BOOL coreui_colour(CUICatalog *catalog, NSString *name, NSInteger idiom, NSString *appearance, NSInteger gamut, RevenantColorValue *expected)
{
    for (id lookup in asset_catalog_lookups(catalog, name)) {
        if (![lookup isKindOfClass:NSClassFromString(@"CUINamedColor")])
            continue;
        if ([lookup idiom] != idiom || ![([lookup appearance] ?: @"UIAppearanceAny") isEqualToString:appearance])
            continue;
        if (gamut != AnyGamut && [lookup displayGamut] != gamut)
            continue;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGColorRef converted = CGColorCreateCopyByMatchingToColorSpace(space, kCGRenderingIntentDefault, [(CUINamedColor *)lookup cgColor], NULL);
        const CGFloat *components = CGColorGetComponents(converted);
        *expected = (RevenantColorValue){clamped(components[0]), clamped(components[1]), clamped(components[2]), clamped(components[3])};
        CGColorRelease(converted);
        CGColorSpaceRelease(space);
        return YES;
    }
    return NO;
}

static BOOL same_colour(RevenantColorValue actual, RevenantColorValue expected)
{
    double tolerance = 1.5 / 255.0;
    return fabs(actual.red - expected.red) <= tolerance && fabs(actual.green - expected.green) <= tolerance &&
           fabs(actual.blue - expected.blue) <= tolerance && fabs(actual.alpha - expected.alpha) <= tolerance;
}

static NSString *describe(RevenantColorValue color)
{
    return [NSString stringWithFormat:@"(%.4f, %.4f, %.4f, %.4f)", color.red, color.green, color.blue, color.alpha];
}

static NSData *colour_payload(uint32_t info, NSArray<NSNumber *> *components)
{
    NSMutableData *data = [NSMutableData dataWithBytes:"RLOC" length:4];
    uint32_t words[3] = {1, info, (uint32_t)components.count};
    [data appendBytes:words length:sizeof(words)];
    for (NSNumber *component in components) {
        double value = component.doubleValue;
        [data appendBytes:&value length:sizeof(value)];
    }
    return data;
}

static RevenantSpan span_of(NSData *data)
{
    return (RevenantSpan){data.bytes, data.length};
}

static void check_variant(CUICatalog *catalog, RevenantAssetCatalog *reader, NSString *name, RevenantAssetVariant wanted, NSInteger idiom, NSString *appearance, NSInteger gamut, const char *check)
{
    RevenantColorValue expected = {0, 0, 0, 0}, actual = {0, 0, 0, 0};
    BOOL oracle = coreui_colour(catalog, name, idiom, appearance, gamut, &expected);
    BOOL found = RevenantAssetColorNamed(reader, name, wanted, &actual, NULL);
    revenant_check(oracle && found && same_colour(actual, expected), check,
                   [NSString stringWithFormat:@"the reader gives %@ and CoreUI gives %@", found ? describe(actual) : @"nothing", oracle ? describe(expected) : @"nothing"]);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) {
            fprintf(stderr, "usage: asset_color_test WORK FIXTURE\n");
            return 2;
        }
        NSString *work = @(argv[1]);
        NSString *source = @(argv[2]);
        NSString *output = [work stringByAppendingPathComponent:@"ios6"];
        BOOL compiled = asset_catalog_compile(source, output, @"6.0");
        revenant_check(compiled, "the colour fixture compiles for iOS 6 with actool", @"actool failed or wrote no Assets.car; DEVELOPER_DIR must name an Xcode");
        if (!compiled)
            return revenant_finish();
        NSString *car = [output stringByAppendingPathComponent:@"Assets.car"];
        RevenantAssetCatalog *reader = [RevenantAssetCatalog catalogAtPath:car];
        CUICatalog *catalog = asset_catalog_coreui(car);
        revenant_check(reader != nil && catalog != nil, "the reader and CoreUI open the iOS 6 catalog", @"one of them refuses the catalog");

        check_variant(catalog, reader, @"Brand", variant(1, 0, 0), 0, @"UIAppearanceAny", AnyGamut, "a light sRGB colour is read as CoreUI reads it");
        check_variant(catalog, reader, @"Brand", variant(1, 1, 0), 0, @"UIAppearanceDark", AnyGamut, "a dark colour is read as CoreUI reads it");
        check_variant(catalog, reader, @"Wide", variant(1, 0, 0), 0, @"UIAppearanceAny", AnyGamut, "a display P3 colour is converted to sRGB as CoreUI converts it");
        check_variant(catalog, reader, @"Grey", variant(1, 0, 0), 0, @"UIAppearanceAny", AnyGamut, "a gray gamma 2.2 colour is converted to sRGB as CoreUI converts it");
        check_variant(catalog, reader, @"Extended", variant(1, 0, 0), 0, @"UIAppearanceAny", AnyGamut, "an extended sRGB colour is clamped as CoreUI clamps it");
        check_variant(catalog, reader, @"Idiomatic", variant(1, 0, 0), 1, @"UIAppearanceAny", AnyGamut, "an iPhone colour is read for an iPhone");
        check_variant(catalog, reader, @"Idiomatic", variant(2, 0, 0), 2, @"UIAppearanceAny", AnyGamut, "an iPad colour is read for an iPad");

        RevenantColorValue colour = {0, 0, 0, 0};
        NSString *reason = nil;
        revenant_check(!RevenantAssetColorNamed(reader, @"Wide", variant(1, 1, 0), &colour, &reason), "a colour with no dark variant is not used in the dark appearance", @"the dark appearance finds a colour");
        revenant_check(!RevenantAssetColorNamed(reader, @"Missing", variant(1, 0, 0), &colour, &reason) && reason == nil, "an unknown colour name is not found", @"Missing is found");
        revenant_check(!RevenantAssetColorNamed(reader, @"", variant(1, 0, 0), &colour, &reason), "an empty colour name is not found", @"the empty name is found");

        NSData *light = colour_payload(1, @[@0.2, @0.4, @0.6, @1.0]);
        revenant_check(RevenantAssetColorDecode(span_of(light), &colour, &reason) && same_colour(colour, (RevenantColorValue){0.2, 0.4, 0.6, 1.0}),
                       "an sRGB payload is decoded without conversion", @"the decoded colour is not the stored one");
        NSData *truncated = [light subdataWithRange:NSMakeRange(0, light.length - 3)];
        revenant_check(!RevenantAssetColorDecode(span_of(truncated), &colour, &reason), "a truncated colour payload is refused", @"a truncated payload is decoded");
        revenant_check(!RevenantAssetColorDecode((RevenantSpan){NULL, 0}, &colour, &reason), "an empty colour payload is refused", @"an empty payload is decoded");
        NSData *nan = colour_payload(1, @[@0.2, [NSNumber numberWithDouble:NAN], @0.6, @1.0]);
        revenant_check(!RevenantAssetColorDecode(span_of(nan), &colour, &reason), "a colour with a NaN component is refused", @"a NaN component is decoded");
        NSData *system = colour_payload(1 | 1 << 8, @[@0.2, @0.4, @0.6, @1.0]);
        reason = nil;
        revenant_check(!RevenantAssetColorDecode(span_of(system), &colour, &reason) && reason.length > 0, "a system colour is refused with a reason", @"a system colour is decoded or has no reason");
        NSData *generic = colour_payload(0, @[@0.2, @0.4, @0.6, @1.0]);
        reason = nil;
        revenant_check(!RevenantAssetColorDecode(span_of(generic), &colour, &reason) && reason.length > 0, "a generic colour space is refused with a reason", @"a generic colour is decoded or has no reason");
        NSData *wrongCount = colour_payload(1, @[@0.2, @0.4, @0.6]);
        revenant_check(!RevenantAssetColorDecode(span_of(wrongCount), &colour, &reason), "an sRGB colour with three components is refused", @"three components are decoded");
    }
    return revenant_finish();
}
