#define SKAction RevenantSKAction
#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKActions.h"

int main(void)
{
    @autoreleasepool {
        SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
        SKNode *node = [SKNode node];
        [scene addChild:node];
        RevenantSKRunAction(node, [RevenantSKAction playSoundFileNamed:@"chime.caf" waitForCompletion:NO], nil, nil);
        RevenantSKRunAction(node, [RevenantSKAction playSoundFileNamed:@"chime.caf" waitForCompletion:NO], nil, nil);
        RevenantSKRunAction(node, [RevenantSKAction applyImpulse:CGVectorMake(1, 0) duration:1], nil, nil);
        for (double t = 1.0; t <= 2.01; t += 0.25) {
            RevenantSKStepActions(scene, t);
        }
        printf("unbuilt actions done\n");
    }
    return 0;
}
