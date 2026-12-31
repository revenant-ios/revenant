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

UIImage *RevenantAssetUIImageNamed(NSString *name, NSBundle *bundle, UITraitCollection *traits)
{
    if (![name isKindOfClass:[NSString class]] || !name.length)
        return nil;
    RevenantAssetCatalog *catalog = RevenantAssetCatalogInBundle(bundle);
    RevenantAssetVariant variant = RevenantAssetVariantForTraits(traits);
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

@implementation UIImage (RevenantAssetCatalog)

+ (void)load
{
    Method original = class_getClassMethod([UIImage class], @selector(imageNamed:));
    Method replacement = class_getClassMethod([UIImage class], @selector(revenant_imageNamed:));
    if (original && replacement)
        method_exchangeImplementations(original, replacement);
}

+ (UIImage *)revenant_imageNamed:(NSString *)name
{
    UIImage *image = [self revenant_imageNamed:name];
    return image ?: RevenantAssetUIImageNamed(name, [NSBundle mainBundle], nil);
}

@end
