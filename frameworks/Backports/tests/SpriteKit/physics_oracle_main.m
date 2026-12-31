#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>
#import <Metal/Metal.h>

@interface RevenantPhysicsProbe : NSObject <SKPhysicsContactDelegate>
@property (nonatomic) NSUInteger beginCount;
@property (nonatomic) NSUInteger endCount;
@end

@implementation RevenantPhysicsProbe
- (void)didBeginContact:(SKPhysicsContact *)contact
{
    self.beginCount++;
}
- (void)didEndContact:(SKPhysicsContact *)contact
{
    self.endCount++;
}
@end

static void step_frames(SKRenderer *renderer, double seconds, NSString *label, SKNode *node, NSUInteger frames)
{
    double time = 1.0;
    for (NSUInteger index = 0; index <= frames; index++) {
        [renderer updateAtTime:time];
        if (index % 15 == 0) {
            printf("%s frame %lu: position %.4f %.4f velocity %.4f %.4f\n", label.UTF8String, (unsigned long)index, node.position.x, node.position.y, node.physicsBody.velocity.dx, node.physicsBody.velocity.dy);
        }
        time += 1.0 / 60.0;
    }
    (void)seconds;
}

int main(void)
{
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();

        SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
        SKNode *ball = [SKNode node];
        ball.position = CGPointMake(100, 200);
        ball.physicsBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
        [scene addChild:ball];
        printf("circle radius 10: mass %.4f area %.4f density %.4f dynamic %d\n", ball.physicsBody.mass, ball.physicsBody.area, ball.physicsBody.density, ball.physicsBody.dynamic);
        printf("gravity %.4f %.4f\n", scene.physicsWorld.gravity.dx, scene.physicsWorld.gravity.dy);
        SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
        renderer.scene = scene;
        step_frames(renderer, 1.0, @"fall", ball, 60);

        SKScene *impulseScene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
        impulseScene.physicsWorld.gravity = CGVectorMake(0, 0);
        SKNode *pushed = [SKNode node];
        pushed.position = CGPointMake(100, 100);
        pushed.physicsBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
        [impulseScene addChild:pushed];
        [pushed.physicsBody applyImpulse:CGVectorMake(10, 0)];
        SKRenderer *impulseRenderer = [SKRenderer rendererWithDevice:device];
        impulseRenderer.scene = impulseScene;
        [impulseRenderer updateAtTime:1.0];
        [impulseRenderer updateAtTime:1.0 + 1.0 / 60.0];
        printf("impulse 10 on mass %.4f: velocity after one frame %.4f %.4f position %.4f\n", pushed.physicsBody.mass, pushed.physicsBody.velocity.dx, pushed.physicsBody.velocity.dy, pushed.position.x);

        SKScene *floorScene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
        RevenantPhysicsProbe *probe = [[RevenantPhysicsProbe alloc] init];
        floorScene.physicsWorld.contactDelegate = probe;
        SKNode *floor = [SKNode node];
        floor.physicsBody = [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 400, 400)];
        [floorScene addChild:floor];
        SKNode *drop = [SKNode node];
        drop.position = CGPointMake(200, 200);
        drop.physicsBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
        drop.physicsBody.restitution = 0;
        drop.physicsBody.contactTestBitMask = 0xFFFFFFFF;
        [floorScene addChild:drop];
        SKRenderer *floorRenderer = [SKRenderer rendererWithDevice:device];
        floorRenderer.scene = floorScene;
        for (NSUInteger index = 0; index < 300; index++) {
            [floorRenderer updateAtTime:1.0 + index / 60.0];
        }
        printf("drop on floor after 5 s: position %.4f %.4f resting %d contacts begin %lu end %lu\n", drop.position.x, drop.position.y, drop.physicsBody.resting, (unsigned long)probe.beginCount, (unsigned long)probe.endCount);
    }
    return 0;
}
