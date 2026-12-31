#if defined(REVENANT_HOST_BUILD)
#define SKConstraint RevenantSKConstraint
#define SKRange RevenantSKRange
#endif

#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>
#import <Metal/Metal.h>

#if defined(REVENANT_HOST_BUILD)
@interface SKNode (RevenantConstraints)
- (void)revenant_applyConstraintsInTree;
@end
#endif

static void report(NSString *label, SKNode *node)
{
    printf("%s: position %.6f %.6f zRotation %.6f\n", label.UTF8String, node.position.x, node.position.y, node.zRotation);
}

static SKNode *self_target(SKScene *scene, CGPoint point)
{
    SKNode *target = [SKNode node];
    target.position = point;
    [scene addChild:target];
    return target;
}

static void frame(NSString *label, SKScene *scene, SKRenderer *renderer, NSTimeInterval time, SKNode *node)
{
#if defined(REVENANT_HOST_BUILD)
    (void)renderer;
    (void)time;
    [scene revenant_applyConstraintsInTree];
#else
    renderer.scene = scene;
    [renderer updateAtTime:time];
#endif
    report(label, node);
}

int main(void)
{
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
        NSTimeInterval time = 1.0;

        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"x-clamp scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"x-clamp parent-offset", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(20, 0);
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"x-clamp reference", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionY:[SKRange rangeWithLowerLimit:10 upperLimit:12]]];
            frame(@"y-clamp scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:-100 upperLimit:100] Y:[SKRange rangeWithLowerLimit:-100 upperLimit:-50]]];
            frame(@"xy-clamp scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *target = [SKNode node];
            target.position = CGPointMake(30, 0);
            [scene addChild:target];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:target]];
            frame(@"distance-node scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toPoint:CGPointMake(30, 0)]];
            frame(@"distance-point scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(30, 0);
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toPoint:CGPointMake(0, 0) inNode:reference]];
            frame(@"distance-point-in-node scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            child.zRotation = 2;
            [scene addChild:child];
            child.constraints = @[[SKConstraint zRotation:[SKRange rangeWithLowerLimit:0 upperLimit:1]]];
            frame(@"zrotation-clamp scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *target = [SKNode node];
            target.position = CGPointMake(30, 0);
            [scene addChild:target];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint orientToNode:target offset:[SKRange rangeWithConstantValue:0]]];
            frame(@"orient-node scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint orientToPoint:CGPointMake(30, 0) offset:[SKRange rangeWithConstantValue:0.5]]];
            frame(@"orient-point-offset scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(30, 0);
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint orientToPoint:CGPointMake(0, 0) inNode:reference offset:[SKRange rangeWithConstantValue:0]]];
            frame(@"orient-point-in-node scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]];
            constraint.enabled = NO;
            child.constraints = @[constraint];
            frame(@"disabled scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]],
                                  [SKConstraint positionY:[SKRange rangeWithLowerLimit:0 upperLimit:2]]];
            frame(@"two constraints scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.zRotation = M_PI_2;
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"x-clamp rotated-parent", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:self_target(scene, CGPointMake(30, 0))]];
            frame(@"distance-node parent-offset", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.zRotation = M_PI_2;
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint orientToNode:self_target(scene, CGPointMake(30, 0)) offset:[SKRange rangeWithConstantValue:0]]];
            frame(@"orient-node rotated-parent", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(10, 0);
            reference.zRotation = M_PI_2;
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint orientToNode:self_target(scene, CGPointMake(30, 0)) offset:[SKRange rangeWithConstantValue:0]];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"orient-node reference-rotated", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(10, 0);
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:self_target(scene, CGPointMake(30, 0))];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"distance-node reference", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.position = CGPointMake(10, 0);
            parent.xScale = 2;
            parent.yScale = 2;
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"x-clamp scaled-parent", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.zRotation = M_PI_2;
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            child.zRotation = 2;
            [parent addChild:child];
            child.constraints = @[[SKConstraint zRotation:[SKRange rangeWithLowerLimit:0 upperLimit:1]]];
            frame(@"zrotation-clamp rotated-parent", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(20, 0);
            reference.zRotation = M_PI_2;
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"x-clamp reference-rotated", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(20, 0);
            reference.xScale = 2;
            reference.yScale = 2;
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"x-clamp reference-scaled", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(10, 0);
            reference.zRotation = M_PI_2;
            [scene addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toNode:self_target(scene, CGPointMake(30, 0))];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"distance-node reference-rotated", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint orientToPoint:CGPointMake(30, 0) offset:[SKRange rangeWithLowerLimit:0 upperLimit:0.1]]];
            frame(@"orient-offset-range-small scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint orientToPoint:CGPointMake(30, 0) offset:[SKRange rangeWithLowerLimit:0.5 upperLimit:1]]];
            frame(@"orient-offset-range-high scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:30 upperLimit:40] toPoint:CGPointMake(30, 0)]];
            frame(@"distance-outward scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:20] toPoint:CGPointMake(30, 0)]];
            frame(@"distance-inside-range scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *outer = [SKNode node];
            outer.position = CGPointMake(50, 0);
            outer.zRotation = M_PI_2;
            [scene addChild:outer];
            SKNode *reference = [SKNode node];
            reference.position = CGPointMake(0, 20);
            [outer addChild:reference];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            SKConstraint *constraint = [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]];
            constraint.referenceNode = reference;
            child.constraints = @[constraint];
            frame(@"x-clamp nested-reference", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]],
                                  [SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:4] toPoint:CGPointMake(0, 0)]];
            frame(@"order-x-then-distance scene", scene, renderer, time += 1, child);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:4] toPoint:CGPointMake(0, 0)],
                                  [SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"order-distance-then-x scene", scene, renderer, time += 1, child);
        }
        {
            CGPoint targets[] = {{10, 30}, {-20, 0}, {30, 0}, {10, -30}};
            NSString *names[] = {@"wrap-target-up", @"wrap-target-left", @"wrap-target-right", @"wrap-target-down"};
            for (int index = 0; index < 4; index++) {
                SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
                SKNode *parent = [SKNode node];
                parent.zRotation = M_PI_2;
                parent.position = CGPointMake(10, 0);
                [scene addChild:parent];
                SKNode *child = [SKNode node];
                child.position = CGPointMake(5, 7);
                [parent addChild:child];
                child.constraints = @[[SKConstraint orientToPoint:targets[index] offset:[SKRange rangeWithConstantValue:0]]];
                frame(names[index], scene, renderer, time += 1, child);
            }
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *parent = [SKNode node];
            parent.position = CGPointMake(10, 0);
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [parent addChild:child];
            child.constraints = @[[SKConstraint distance:[SKRange rangeWithLowerLimit:0 upperLimit:10] toPoint:CGPointMake(30, 0)]];
            frame(@"distance-point parent-offset", scene, renderer, time += 1, child);
        }
        {
            CGPoint edges[] ={{-4.9, 8.41}, {5.0875, -2.96}, {4.71, -2.996}, {5 + 10 * cos(-M_PI_2 + 0.01), 7 + 10 * sin(-M_PI_2 + 0.01)}, {5 + 10 * cos(3 * M_PI_2 - 0.01), 7 + 10 * sin(3 * M_PI_2 - 0.01)}};
            for (int index = 0; index < 5; index++) {
                SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
                SKNode *child = [SKNode node];
                child.position = CGPointMake(5, 7);
                [scene addChild:child];
                child.constraints = @[[SKConstraint orientToPoint:edges[index] offset:[SKRange rangeWithConstantValue:0]]];
                frame([NSString stringWithFormat:@"edge %d", index], scene, renderer, time += 1, child);
            }
        }
        {
            CGFloat parents[] = {M_PI_2, M_PI, -M_PI_2, 3};
            CGFloat currents[] = {0, 3, -3};
            for (int p = 0; p < 4; p++) {
                for (int c = 0; c < 3; c++) {
                    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
                    SKNode *parent = [SKNode node];
                    parent.zRotation = parents[p];
                    parent.position = CGPointMake(10, 0);
                    [scene addChild:parent];
                    SKNode *child = [SKNode node];
                    child.position = CGPointMake(5, 7);
                    child.zRotation = currents[c];
                    [parent addChild:child];
                    child.constraints = @[[SKConstraint orientToPoint:CGPointMake(-20, 0) offset:[SKRange rangeWithConstantValue:0]]];
                    NSString *label = [NSString stringWithFormat:@"nearest parent=%.3f current=%.3f", parents[p], currents[c]];
                    frame(label, scene, renderer, time += 1, child);
                }
            }
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
            SKNode *child = [SKNode node];
            child.position = CGPointMake(5, 7);
            [scene addChild:child];
            child.constraints = @[[SKConstraint positionX:[SKRange rangeWithLowerLimit:0 upperLimit:3]]];
            frame(@"x-clamp frame1", scene, renderer, time += 1, child);
            frame(@"x-clamp frame2", scene, renderer, time += 1, child);
        }
    }
    return 0;
}
