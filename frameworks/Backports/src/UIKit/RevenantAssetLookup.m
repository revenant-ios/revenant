#import "RevenantAssetLookup.h"

RevenantAssetCatalog *RevenantAssetCatalogInBundle(NSBundle *bundle)
{
    NSBundle *owner = bundle ?: [NSBundle mainBundle];
    NSString *path = [owner pathForResource:@"Assets" ofType:@"car"];
    return path ? [RevenantAssetCatalog catalogAtPath:path] : nil;
}

RevenantAssetVariant RevenantAssetVariantForTraits(UITraitCollection *traits)
{
    UIUserInterfaceIdiom idiom = UI_USER_INTERFACE_IDIOM();
    CGFloat scale = [UIScreen mainScreen].scale;
    if (traits) {
        if (traits.userInterfaceIdiom == UIUserInterfaceIdiomPad || traits.userInterfaceIdiom == UIUserInterfaceIdiomPhone)
            idiom = traits.userInterfaceIdiom;
        if (traits.displayScale > 0)
            scale = traits.displayScale;
    }
    return (RevenantAssetVariant){
        .idiom = idiom == UIUserInterfaceIdiomPad ? 2 : 1,
        .scale = scale >= 2.5 ? 3 : (scale >= 1.5 ? 2 : 1),
    };
}
