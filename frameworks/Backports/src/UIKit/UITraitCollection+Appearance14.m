#include "../setup.h"
#import "RevenantTraitStyle.h"

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

static NSString *const RevenantActiveAppearance = @"ActiveAppearance";

REVENANT_SETUP(load, revenant_trait_kinds14)
{
    revenant_register_trait_kind((RevenantTraitKind){RevenantActiveAppearance, 1, NO, @"Inactive", @"Active"});
}


@implementation UITraitCollection (RevenantAppearance14)

+ (UITraitCollection *)traitCollectionWithActiveAppearance:(UIUserInterfaceActiveAppearance)userInterfaceActiveAppearance
{
    UITraitCollection *collection = [UITraitCollection traitCollectionWithTraitsFromCollections:@[]];
    revenant_set_trait_extra(collection, RevenantActiveAppearance, userInterfaceActiveAppearance);
    return collection;
}

- (UIUserInterfaceActiveAppearance)activeAppearance
{
    return (UIUserInterfaceActiveAppearance)revenant_trait_extra(self, RevenantActiveAppearance);
}

@end
