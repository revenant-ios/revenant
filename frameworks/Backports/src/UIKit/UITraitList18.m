#include "../setup.h"
#import "RevenantTraits17.h"

REVENANT_TRAIT(17, UITraitListEnvironment, @"ListEnvironment", RevenantTraitValueNSInteger, RevenantTraitHomeExtras, @(0), YES)

REVENANT_SETUP(load, revenant_trait_list18)
{
    revenant_define_UITraitListEnvironment();
}


@implementation UITraitListEnvironment

+ (NSString *)identifier { return revenant_identifier_of(self); }
+ (NSString *)name { return revenant_trait_name_of(self); }
+ (BOOL)affectsColorAppearance { return revenant_appearance_of(self); }
+ (NSInteger)defaultValue { return revenant_integer_default_of(self); }

@end
