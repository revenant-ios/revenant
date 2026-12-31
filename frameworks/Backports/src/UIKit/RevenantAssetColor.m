#import "RevenantAssetColor.h"
#import "RevenantColorSpace.h"
#import <math.h>
#import <string.h>

static const uint32_t RevenantColorTypeShift = 8;
static const uint32_t RevenantColorTypeMask = 7;
static const uint32_t RevenantColorTypeFollowsSystem = 1;
static const uint32_t RevenantColorSpaceMask = 0xFF;
static const uint32_t RevenantColorSpaceSRGB = 1;
static const uint32_t RevenantColorSpaceGrayGamma22 = 2;
static const uint32_t RevenantColorSpaceDisplayP3 = 3;
static const uint32_t RevenantColorSpaceExtendedSRGB = 4;
static const uint32_t RevenantColorSpaceExtendedLinear = 5;
static const size_t RevenantColorHeaderLength = 16;
static const char RevenantColorSignature[] = "RLOC";

static BOOL RevenantReadLE32(RevenantSpan span, size_t offset, uint32_t *value)
{
    if (offset > span.length || span.length - offset < 4)
        return NO;
    const uint8_t *p = span.bytes + offset;
    *value = (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
    return YES;
}

static BOOL RevenantReadDouble(RevenantSpan span, size_t offset, double *value)
{
    if (offset > span.length || span.length - offset < 8)
        return NO;
    const uint8_t *p = span.bytes + offset;
    uint64_t bits = 0;
    for (int index = 7; index >= 0; index--)
        bits = bits << 8 | p[index];
    memcpy(value, &bits, sizeof(double));
    return !isnan(*value);
}

static double RevenantClamp(double component)
{
    if (component < 0)
        return 0;
    return component > 1 ? 1 : component;
}

BOOL RevenantAssetColorDecode(RevenantSpan payload, RevenantColorValue *color, NSString *_Nullable *_Nullable unsupported)
{
    uint32_t info = 0, count = 0;
    if (payload.length < RevenantColorHeaderLength || memcmp(payload.bytes, RevenantColorSignature, 4) || !RevenantReadLE32(payload, 8, &info) || !RevenantReadLE32(payload, 12, &count))
        return NO;
    if (((info >> RevenantColorTypeShift) & RevenantColorTypeMask) == RevenantColorTypeFollowsSystem) {
        if (unsupported)
            *unsupported = @"a colour that follows a system colour";
        return NO;
    }
    uint32_t space = info & RevenantColorSpaceMask;
    if ((count != 2 && count != 4) || (payload.length - RevenantColorHeaderLength) / 8 < count)
        return NO;
    double components[4] = {0, 0, 0, 1};
    for (uint32_t index = 0; index < count; index++)
        if (!RevenantReadDouble(payload, RevenantColorHeaderLength + 8 * (size_t)index, &components[index]))
            return NO;
    double red = 0, green = 0, blue = 0, alpha = count == 4 ? components[3] : components[1];
    if (space == RevenantColorSpaceGrayGamma22 && count == 2) {
        red = green = blue = RevenantSRGBEncode(pow(RevenantClamp(components[0]), 2.2));
    } else if (space == RevenantColorSpaceSRGB && count == 4) {
        red = components[0];
        green = components[1];
        blue = components[2];
    } else if (space == RevenantColorSpaceExtendedSRGB && count == 4) {
        red = components[0];
        green = components[1];
        blue = components[2];
    } else if (space == RevenantColorSpaceDisplayP3 && count == 4) {
        RevenantDisplayP3ToSRGB(components[0], components[1], components[2], &red, &green, &blue);
    } else if (space == RevenantColorSpaceExtendedLinear && count == 4) {
        red = RevenantSRGBEncode(components[0]);
        green = RevenantSRGBEncode(components[1]);
        blue = RevenantSRGBEncode(components[2]);
    } else {
        if (unsupported)
            *unsupported = [NSString stringWithFormat:@"a colour in colour space %u with %u components", space, count];
        return NO;
    }
    *color = (RevenantColorValue){RevenantClamp(red), RevenantClamp(green), RevenantClamp(blue), RevenantClamp(alpha)};
    return YES;
}

BOOL RevenantAssetColorNamed(RevenantAssetCatalog *catalog, NSString *name, RevenantAssetVariant variant, RevenantColorValue *color, NSString *_Nullable *_Nullable unsupported)
{
    RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant layout:RevenantAssetLayoutColor];
    return rendition && RevenantAssetColorDecode([rendition payload], color, unsupported);
}
