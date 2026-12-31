#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>
#import <Metal/Metal.h>

static id<MTLDevice> device;

static SKNode *fresh(SKScene **sceneOut)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    SKNode *node = [SKNode node];
    [scene addChild:node];
    *sceneOut = scene;
    return node;
}

static void run_times(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times)
{
    SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
    renderer.scene = scene;
    for (NSNumber *time in times) {
        [renderer updateAtTime:time.doubleValue];
        printf("%s t=%g: position %.6f %.6f\n", label.UTF8String, time.doubleValue, node.position.x, node.position.y);
    }
}

int main(void)
{
    @autoreleasepool {
        device = MTLCreateSystemDefaultDevice();

        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]];
            run_times(@"jump-leftover", scene, node, @[@1.0, @1.7, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]];
            run_times(@"jump-past-both", scene, node, @[@1.0, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction sequence:@[[SKAction waitForDuration:0.5], [SKAction moveByX:10 y:0 duration:0.5]]]];
            run_times(@"jump-wait", scene, node, @[@1.0, @1.8]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            node.paused = YES;
            [node runAction:[SKAction moveByX:10 y:0 duration:1]];
            run_times(@"paused-from-start", scene, node, @[@1.0, @1.5, @2.0, @3.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction moveByX:10 y:0 duration:1]];
            SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
            renderer.scene = scene;
            [renderer updateAtTime:1.0];
            [renderer updateAtTime:1.25];
            node.paused = YES;
            [renderer updateAtTime:1.5];
            [renderer updateAtTime:2.0];
            node.paused = NO;
            [renderer updateAtTime:2.25];
            printf("paused-mid t=2.25: position %.6f\n", node.position.x);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction runBlock:^{
                [node runAction:[SKAction moveByX:10 y:0 duration:1] withKey:@"added"];
            }]];
            run_times(@"added-in-block", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction moveByX:10 y:0 duration:1] withKey:@"victim"];
            [node runAction:[SKAction runBlock:^{
                [node removeActionForKey:@"victim"];
            }]];
            run_times(@"removed-in-block", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction group:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:4 duration:1]]]];
            run_times(@"group-lengths", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh(&scene);
            [node runAction:[SKAction sequence:@[[SKAction waitForDuration:0], [SKAction moveByX:10 y:0 duration:1]]]];
            run_times(@"zero-wait", scene, node, @[@1.0, @1.5]);
        }
    }
    return 0;
}
