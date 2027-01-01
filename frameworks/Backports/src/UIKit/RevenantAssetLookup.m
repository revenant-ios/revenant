#import "RevenantAssetLookup.h"

static dispatch_once_t RevenantAssetLogOnce;
static NSObject *RevenantAssetLogLock;
static NSMutableSet<NSString *> *RevenantAssetLogged;

RevenantAssetCatalog *RevenantAssetCatalogInBundle(NSBundle *bundle)
{
    NSBundle *owner = bundle ?: [NSBundle mainBundle];
    NSString *path = [owner pathForResource:@"Assets" ofType:@"car"];
    return path ? [RevenantAssetCatalog catalogAtPath:path] : nil;
}

void RevenantAssetLogUnsupported(NSString *name, NSString *reason)
{
    dispatch_once(&RevenantAssetLogOnce, ^{
        RevenantAssetLogLock = [[NSObject alloc] init];
        RevenantAssetLogged = [NSMutableSet set];
    });
    NSString *key = [NSString stringWithFormat:@"%@: %@", name, reason];
    @synchronized (RevenantAssetLogLock) {
        if ([RevenantAssetLogged containsObject:key])
            return;
        [RevenantAssetLogged addObject:key];
    }
    NSLog(@"revenant: Assets.car entry %@ is not drawn: %@ is not supported", name, reason);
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
