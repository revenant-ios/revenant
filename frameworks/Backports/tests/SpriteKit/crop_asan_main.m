#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKDraw.h"

CGImageRef RevenantSKTextureImage(SKTexture *texture)
{
    return NULL;
}

static SKSpriteNode *mask(CGFloat size)
{
    return [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(size, size)];
}

int main(void)
{
    @autoreleasepool {
        SKScene *scene = [SKScene sceneWithSize:CGSizeMake(600, 600)];
        for (int i = 0; i < 40; i++) {
            SKCropNode *outer = [SKCropNode node];
            outer.maskNode = mask(400);
            SKCropNode *middle = [SKCropNode node];
            middle.maskNode = mask(300);
            SKCropNode *inner = [SKCropNode node];
            inner.maskNode = mask(200);
            [inner addChild:[SKSpriteNode spriteNodeWithColor:[NSColor redColor] size:CGSizeMake(50, 50)]];
            [middle addChild:inner];
            [outer addChild:middle];
            outer.position = CGPointMake(i * 8, i * 8);
            [scene addChild:outer];
        }
        RevenantSKDrawList list = {0};
        for (int pass = 0; pass < 2; pass++) {
            RevenantSKDrawListBuild(&list, scene, CGSizeMake(600, 600), NSUIntegerMax);
            printf("CROPASAN pass %d groups %lu runs %lu\n", pass, (unsigned long)list.groupCount, (unsigned long)list.runCount);
        }
        RevenantSKDrawListFree(&list);
    }
    return 0;
}
