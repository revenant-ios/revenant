#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import "RevenantAssetColor.h"
#import "RevenantAssetLookup.h"
#import "RevenantColorSpace.h"

@implementation UIColor (RevenantDisplayP311)

+ (UIColor *)colorWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha
{
    double r = 0, g = 0, b = 0;
    RevenantDisplayP3ToSRGB(red, green, blue, &r, &g, &b);
    return [UIColor colorWithRed:r green:g blue:b alpha:alpha];
}

- (UIColor *)initWithDisplayP3Red:(CGFloat)red green:(CGFloat)green blue:(CGFloat)blue alpha:(CGFloat)alpha
{
    double r = 0, g = 0, b = 0;
    RevenantDisplayP3ToSRGB(red, green, blue, &r, &g, &b);
    return [self initWithRed:r green:g blue:b alpha:alpha];
}

+ (UIColor *)colorNamed:(NSString *)name
{
    if (![name isKindOfClass:[NSString class]] || !name.length)
        return nil;
    return [self colorNamed:name inBundle:[NSBundle mainBundle] compatibleWithTraitCollection:nil];
}

+ (UIColor *)colorNamed:(NSString *)name
               inBundle:(NSBundle *)bundle
compatibleWithTraitCollection:(UITraitCollection *)traitCollection
{
    if (![name isKindOfClass:[NSString class]] || !name.length || !bundle)
        return nil;
    RevenantColorValue value = {0, 0, 0, 0};
    NSString *unsupported = nil;
    RevenantAssetCatalog *catalog = RevenantAssetCatalogInBundle(bundle);
    if (RevenantAssetColorNamed(catalog, name, RevenantAssetVariantForTraits(traitCollection), &value, &unsupported))
        return [UIColor colorWithRed:value.red green:value.green blue:value.blue alpha:value.alpha];
    if (unsupported)
        RevenantAssetLogUnsupported(name, unsupported);
    UIImage *image = [UIImage imageNamed:name inBundle:bundle compatibleWithTraitCollection:traitCollection];
    if (!image)
        return nil;
    CGImageRef cgImage = image.CGImage;
    if (!cgImage)
        return nil;
    CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(cgImage));
    if (!data)
        return nil;
    const UInt8 *bytes = CFDataGetBytePtr(data);
    size_t length = CFDataGetLength(data);
    if (length < 4) {
        CFRelease(data);
        return nil;
    }
    CGFloat alpha = bytes[3] / 255.0f;
    CGFloat r = bytes[0] / 255.0f, g = bytes[1] / 255.0f, b = bytes[2] / 255.0f;
    CFRelease(data);
    return [UIColor colorWithRed:r green:g blue:b alpha:alpha];
}

@end
