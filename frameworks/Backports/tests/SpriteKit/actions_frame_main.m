#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <SpriteKit/SpriteKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>

#if defined(REVENANT_HOST_BUILD)
#import "RevenantSKActions.h"

static void RUN_ACTION(SKNode *node, SKAction *action)
{
    RevenantSKRunAction(node, action, nil, nil);
}

static void RUN_KEYED(SKNode *node, SKAction *action, NSString *key)
{
    RevenantSKRunAction(node, action, key, nil);
}

static void RUN_COMPLETION(SKNode *node, SKAction *action, void (^block)(void))
{
    RevenantSKRunAction(node, action, nil, block);
}

static SKAction *ACTION_FOR_KEY(SKNode *node, NSString *key)
{
    return RevenantSKActionForKey(node, key);
}

static BOOL HAS_ACTIONS(SKNode *node)
{
    return RevenantSKHasActions(node);
}

static void REMOVE_KEY(SKNode *node, NSString *key)
{
    RevenantSKRemoveActionForKey(node, key);
}

static void REMOVE_ALL(SKNode *node)
{
    RevenantSKRemoveAllActions(node);
}
#else
static void RUN_ACTION(SKNode *node, SKAction *action)
{
    [node runAction:action];
}

static void RUN_KEYED(SKNode *node, SKAction *action, NSString *key)
{
    [node runAction:action withKey:key];
}

static void RUN_COMPLETION(SKNode *node, SKAction *action, void (^block)(void))
{
    [node runAction:action completion:block];
}

static SKAction *ACTION_FOR_KEY(SKNode *node, NSString *key)
{
    return [node actionForKey:key];
}

static BOOL HAS_ACTIONS(SKNode *node)
{
    return [node hasActions];
}

static void REMOVE_KEY(SKNode *node, NSString *key)
{
    [node removeActionForKey:key];
}

static void REMOVE_ALL(SKNode *node)
{
    [node removeAllActions];
}
#endif

static void report(NSString *label, SKNode *node)
{
    printf("%s: position %.6f %.6f zRotation %.6f alpha %.6f xScale %.6f yScale %.6f hidden %d\n", label.UTF8String, node.position.x, node.position.y, node.zRotation, node.alpha, node.xScale, node.yScale, node.hidden);
}

static SKNode *fresh_node(SKScene **sceneOut)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    SKNode *node = [SKNode node];
    [scene addChild:node];
    *sceneOut = scene;
    return node;
}

static void frames_with_events(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times, NSDictionary<NSNumber *, void (^)(void)> *events)
{
    NSTimeInterval clock_start = CACurrentMediaTime() - 1;
#if defined(REVENANT_HOST_BUILD)
    for (NSNumber *time in times) {
        void (^event)(void) = events[time];
        if (event) {
            event();
        }
        RevenantSKStepActions(scene, clock_start + time.doubleValue);
        report([NSString stringWithFormat:@"%@ t=%@", label, time], node);
    }
#else
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
    renderer.scene = scene;
    for (NSNumber *time in times) {
        void (^event)(void) = events[time];
        if (event) {
            event();
        }
        [renderer updateAtTime:clock_start + time.doubleValue];
        report([NSString stringWithFormat:@"%@ t=%@", label, time], node);
    }
#endif
}

static void frames(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times)
{
    frames_with_events(label, scene, node, times, @{});
}

int main(void)
{
    @autoreleasepool {
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"move", scene, node, @[@1.0, @1.25, @1.5, @2.0, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]);
            frames(@"sequence", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0, @2.25]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            SKAction *move = [SKAction moveByX:10 y:0 duration:1];
            move.timingMode = SKActionTimingEaseIn;
            RUN_ACTION(node, move);
            frames(@"easein", scene, node, @[@1.0, @1.1, @1.2, @1.3, @1.4, @1.5, @1.6, @1.7, @1.8, @1.9, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            SKAction *move = [SKAction moveByX:10 y:0 duration:1];
            move.timingMode = SKActionTimingEaseOut;
            RUN_ACTION(node, move);
            frames(@"easeout", scene, node, @[@1.0, @1.1, @1.2, @1.3, @1.4, @1.5, @1.6, @1.7, @1.8, @1.9, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            SKAction *move = [SKAction moveByX:10 y:0 duration:1];
            move.timingMode = SKActionTimingEaseInEaseOut;
            RUN_ACTION(node, move);
            frames(@"easeinout", scene, node, @[@1.0, @1.1, @1.2, @1.3, @1.4, @1.5, @1.6, @1.7, @1.8, @1.9, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction group:@[[SKAction moveByX:10 y:0 duration:1], [SKAction rotateByAngle:M_PI duration:1]]]);
            frames(@"group", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction repeatAction:[SKAction moveByX:5 y:0 duration:0.5] count:3]);
            frames(@"repeat", scene, node, @[@1.0, @1.5, @2.0, @2.5, @3.0, @3.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction repeatActionForever:[SKAction moveByX:5 y:0 duration:0.5]]);
            frames(@"forever", scene, node, @[@1.0, @1.5, @2.0, @2.25]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:1], [SKAction waitForDuration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]);
            frames(@"wait", scene, node, @[@1.0, @1.5, @2.0, @2.5, @2.75, @3.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_KEYED(node, [[SKAction moveByX:10 y:0 duration:1] reversedAction], @"rev");
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"reversed", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:1], [SKAction moveByX:-10 y:0 duration:1]]]);
            frames(@"reversed-sequence", scene, node, @[@1.0, @1.5, @2.0, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction runBlock:^{ printf("block at x %.6f\n", node.position.x); }], [SKAction moveByX:10 y:0 duration:1]]]);
            frames(@"runblock", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.speed = 2;
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"node-speed", scene, node, @[@1.0, @1.25, @1.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            SKAction *slow = [SKAction moveByX:10 y:0 duration:1];
            slow.speed = 0.5;
            RUN_ACTION(node, slow);
            frames(@"action-speed", scene, node, @[@1.0, @1.5, @2.0, @2.5, @3.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_KEYED(node, [SKAction moveByX:10 y:0 duration:1], @"move");
            RUN_KEYED(node, [SKAction moveByX:0 y:5 duration:1], @"move");
            printf("key present: %d\n", ACTION_FOR_KEY(node, @"move") != nil);
            frames(@"keyed-replace", scene, node, @[@1.0, @1.5, @2.0]);
            printf("after frames key present: %d hasActions %d\n", ACTION_FOR_KEY(node, @"move") != nil, HAS_ACTIONS(node));
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            REMOVE_ALL(node);
            frames(@"removed-all", scene, node, @[@1.0, @1.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_COMPLETION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction fadeOutWithDuration:0.5]]], ^{ printf("completion ran\n"); });
            frames(@"completion", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction customActionWithDuration:1 actionBlock:^(SKNode *target, CGFloat elapsed) { target.position = CGPointMake(elapsed * 100, 0); }]);
            frames(@"custom", scene, node, @[@1.0, @1.25, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction hide], [SKAction waitForDuration:0.5], [SKAction unhide]]]);
            frames(@"hide", scene, node, @[@1.0, @1.5, @2.0, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction removeFromParent]]]);
            frames(@"remove", scene, node, @[@1.0, @1.5, @2.0]);
            printf("parent after remove: %s\n", node.parent ? "set" : "nil");
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleTo:2 duration:1]);
            frames(@"scale-to", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction fadeAlphaTo:0.25 duration:1]);
            frames(@"fade-to", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction rotateToAngle:M_PI_2 duration:1]);
            frames(@"rotate-to", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveToX:20 duration:1]);
            frames(@"move-to-x", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:1], [SKAction waitForDuration:0]]]);
            frames(@"wait-zero-tail", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames_with_events(@"paused-mid", scene, node, @[@1.0, @1.25, @1.5, @2.0, @2.25], @{
                @1.5: ^{ node.paused = YES; },
                @2.25: ^{ node.paused = NO; },
            });
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction runBlock:^{ RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]); }]);
            frames(@"added-in-block", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:0.5], [SKAction runBlock:^{ RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]); }]]]);
            frames(@"added-with-dt", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_KEYED(node, [SKAction moveByX:10 y:0 duration:1], @"victim");
            RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:0.5], [SKAction runBlock:^{ REMOVE_KEY(node, @"victim"); }]]]);
            frames(@"removed-later-in-list", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:0.5], [SKAction runBlock:^{ REMOVE_KEY(node, @"victim"); }]]]);
            RUN_KEYED(node, [SKAction moveByX:10 y:0 duration:1], @"victim");
            frames(@"removed-earlier-in-list", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction group:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:4 duration:1]]]);
            frames(@"group-lengths", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:0], [SKAction moveByX:10 y:0 duration:1]]]);
            frames(@"zero-wait", scene, node, @[@1.0, @1.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction runBlock:^{ printf("  block after move ran\n"); }]]]);
            frames(@"block-after-move", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]);
            frames(@"jump-leftover", scene, node, @[@1.0, @1.7, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction moveByX:10 y:0 duration:0.5], [SKAction moveByX:0 y:10 duration:0.5]]]);
            frames(@"jump-past-both", scene, node, @[@1.0, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:0.5], [SKAction moveByX:10 y:0 duration:0.5]]]);
            frames(@"jump-wait", scene, node, @[@1.0, @1.8]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames_with_events(@"scene-paused", scene, node, @[@1.0, @1.25, @1.5, @2.0, @2.25], @{
                @1.5: ^{ scene.paused = YES; },
                @2.25: ^{ scene.paused = NO; },
            });
        }
    }
    return 0;
}
