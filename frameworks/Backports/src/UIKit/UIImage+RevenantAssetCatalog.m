#include "../setup.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "RevenantAssetImage.h"
#import "RevenantAssetLookup.h"

static UIImageOrientation RevenantImageOrientation(NSInteger exif)
{
    switch (exif) {
        case 2: return UIImageOrientationUpMirrored;
        case 3: return UIImageOrientationDown;
        case 4: return UIImageOrientationDownMirrored;
        case 5: return UIImageOrientationLeftMirrored;
        case 6: return UIImageOrientationRight;
        case 7: return UIImageOrientationRightMirrored;
        case 8: return UIImageOrientationLeft;
        default: return UIImageOrientationUp;
    }
}

static UIImage *RevenantAssetVectorUIImage(RevenantAssetCatalog *catalog, NSString *name, RevenantAssetVariant variant)
{
    RevenantAssetRendition *vector = [catalog renditionNamed:name variant:variant layout:RevenantAssetLayoutVector];
    if (!vector)
        return nil;
    NSString *reason = nil;
    CGFloat scale = variant.scale;
    CGImageRef pixels = RevenantAssetCreateVectorImage(vector, scale, &reason);
    if (!pixels) {
        if (reason)
            RevenantAssetLogUnsupported(name, reason);
        return nil;
    }
    UIImage *image = [UIImage imageWithCGImage:pixels scale:scale orientation:UIImageOrientationUp];
    CGImageRelease(pixels);
    if (vector.flags & RevenantAssetFlagTemplate)
        image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    return image;
}

static UIImage *RevenantAssetDecodedImage(RevenantAssetCatalog *catalog, NSString *name, RevenantAssetVariant variant)
{
    UIImage *vector = RevenantAssetVectorUIImage(catalog, name, variant);
    if (vector)
        return vector;
    RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant layout:RevenantAssetLayoutAny];
    if (!rendition && name.pathExtension.length)
        rendition = [catalog renditionNamed:name.stringByDeletingPathExtension variant:variant layout:RevenantAssetLayoutAny];
    if (!rendition && [catalog containsName:name])
        RevenantAssetLogUnsupported(name, @"an icon or multi-size set, which this reader does not choose by size");
    if (!rendition || rendition.layout == RevenantAssetLayoutColor)
        return nil;
    NSString *reason = nil;
    CGImageRef pixels = RevenantAssetCreateImage(catalog, rendition, &reason);
    if (!pixels) {
        if (reason)
            RevenantAssetLogUnsupported(name, reason);
        return nil;
    }
    CGFloat scale = rendition.scale ? rendition.scale / 100.0 : 1;
    UIImage *image = [UIImage imageWithCGImage:pixels scale:scale orientation:RevenantImageOrientation(RevenantAssetEXIFOrientation(rendition))];
    CGImageRelease(pixels);
    if (rendition.flags & RevenantAssetFlagTemplate)
        image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    RevenantAssetResizing resizing;
    NSString *resizingReason = nil;
    if (!RevenantAssetResizingOf(rendition, &resizing, &resizingReason)) {
        RevenantAssetLogUnsupported(name, resizingReason ?: @"a resizing description this reader cannot read");
        return image;
    }
    if (resizing.sliced) {
        RevenantAssetInsets caps = resizing.capInsets;
        UIImageResizingMode mode = resizing.mode == RevenantAssetResizingModeTile ? UIImageResizingModeTile : UIImageResizingModeStretch;
        image = [image resizableImageWithCapInsets:UIEdgeInsetsMake(caps.top, caps.left, caps.bottom, caps.right) resizingMode:mode];
    }
    if (resizing.aligned) {
        RevenantAssetInsets align = resizing.alignmentInsets;
        image = [image imageWithAlignmentRectInsets:UIEdgeInsetsMake(align.top, align.left, align.bottom, align.right)];
    }
    return image;
}

static NSCache *RevenantAssetImages(void)
{
    static NSCache *images;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        images = [[NSCache alloc] init];
    });
    return images;
}

static NSString *RevenantAssetImageKey(NSString *name, NSBundle *owner, RevenantAssetVariant variant)
{
    return [NSString stringWithFormat:@"%u.%u.%u.%u.%u.%u|%@|%@", variant.idiom, variant.scale, variant.appearance, variant.gamut,
                                      variant.horizontalSizeClass, variant.verticalSizeClass, name, owner.bundlePath];
}

UIImage *RevenantAssetUIImageNamed(NSString *name, NSBundle *bundle, UITraitCollection *traits)
{
    if (![name isKindOfClass:[NSString class]] || !name.length)
        return nil;
    NSBundle *owner = bundle ?: [NSBundle mainBundle];
    RevenantAssetVariant variant = RevenantAssetVariantForTraits(traits);
    NSString *key = RevenantAssetImageKey(name, owner, variant);
    UIImage *image = [RevenantAssetImages() objectForKey:key];
    if (image)
        return image;
    RevenantAssetCatalog *catalog = RevenantAssetCatalogInBundle(owner);
    image = catalog ? RevenantAssetDecodedImage(catalog, name, variant) : nil;
    if (image)
        [RevenantAssetImages() setObject:image forKey:key cost:CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage)];
    return image;
}

@implementation UIImage (RevenantAssetCatalog)

+ (UIImage *)revenant_imageNamed:(NSString *)name
{
    NSBundle *owner = [NSBundle mainBundle];
    if (![name isKindOfClass:[NSString class]] || !name.length)
        return [self revenant_imageNamed:name];
    UIImage *image = [RevenantAssetImages() objectForKey:RevenantAssetImageKey(name, owner, RevenantAssetVariantForTraits(nil))];
    if (!image)
        image = [self revenant_imageNamed:name];
    return image ?: RevenantAssetUIImageNamed(name, owner, nil);
}

@end

REVENANT_SETUP(load, revenant_asset_catalog_images)
{
    Method original = class_getClassMethod([UIImage class], @selector(imageNamed:));
    Method replacement = class_getClassMethod([UIImage class], @selector(revenant_imageNamed:));
    if (original && replacement)
        method_exchangeImplementations(original, replacement);
}
