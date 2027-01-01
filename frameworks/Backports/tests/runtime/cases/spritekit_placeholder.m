#import "../app/revenant_check.h"
#import <SpriteKit/SpriteKit.h>

REVENANT_CASE(spritekit_placeholder)
{
    BOOL flip = (BOOL)negative;
    SKTexture *texture = [SKTexture textureWithImageNamed:@"RevenantNoSuchImage"];
    BOOL present = texture != nil && texture.size.width == 128 && texture.size.height == 128;
    revenant_expect_true(@"a missing image name gives a 128 by 128 placeholder, not nil", present != flip,
                         texture == nil ? @"nil" : [NSString stringWithFormat:@"%g by %g", texture.size.width, texture.size.height]);
    SKSpriteNode *sprite = texture != nil ? [SKSpriteNode spriteNodeWithTexture:texture] : nil;
    revenant_expect_true(@"a sprite takes the placeholder", (sprite != nil) != flip, @"no sprite");
}
