#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKPhysics.h"

SKScene *RevenantSKNodeScene(SKNode *node)
{
    return node.scene;
}

#if !defined(REVENANT_HOST_BUILD)
@implementation SKScene (RevenantPhysics)

- (SKPhysicsWorld *)physicsWorld
{
    return RevenantSKPhysicsWorldOf(self);
}

@end

double RevenantSKPhysicsBenchmark(NSUInteger bodies, NSUInteger frames)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(320, 480)];
    SKNode *floor = [SKNode node];
    floor.physicsBody = [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 320, 480)];
    [scene addChild:floor];
    for (NSUInteger index = 0; index < bodies; index++) {
        SKNode *node = [SKNode node];
        node.position = CGPointMake(20 + (CGFloat)(index % 10) * 28, 100 + (CGFloat)(index / 10) * 28);
        node.physicsBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
        [scene addChild:node];
    }
    RevenantSKStepPhysics(scene);
    CFTimeInterval start = CACurrentMediaTime();
    for (NSUInteger frame = 0; frame < frames; frame++) {
        RevenantSKStepPhysics(scene);
    }
    return CACurrentMediaTime() - start;
}
#endif
