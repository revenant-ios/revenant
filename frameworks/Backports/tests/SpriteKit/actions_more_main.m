#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>
#import <AppKit/AppKit.h>

#if defined(REVENANT_HOST_BUILD)
#import "RevenantSKActions.h"

static void RUN_ACTION(SKNode *node, SKAction *action)
{
    RevenantSKRunAction(node, action, nil, nil);
}
#else
static void RUN_ACTION(SKNode *node, SKAction *action)
{
    [node runAction:action];
}
#endif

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
        printf("%s t=%g: pos %.4f %.4f z %.4f alpha %.4f xs %.4f size %.4f %.4f\n", label.UTF8String, time.doubleValue, node.position.x, node.position.y, node.zRotation, node.alpha, node.xScale, [node isKindOfClass:[SKSpriteNode class]] ? ((SKSpriteNode *)node).size.width : 0.0, [node isKindOfClass:[SKSpriteNode class]] ? ((SKSpriteNode *)node).size.height : 0.0);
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
        printf("%s t=%g: pos %.4f %.4f z %.4f alpha %.4f xs %.4f size %.4f %.4f\n", label.UTF8String, time.doubleValue, node.position.x, node.position.y, node.zRotation, node.alpha, node.xScale, [node isKindOfClass:[SKSpriteNode class]] ? ((SKSpriteNode *)node).size.width : 0.0, [node isKindOfClass:[SKSpriteNode class]] ? ((SKSpriteNode *)node).size.height : 0.0);
    }
#endif
}

static void frame_steps(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times)
{
    NSTimeInterval clock_start = CACurrentMediaTime() - 1;
#if !defined(REVENANT_HOST_BUILD)
    SKRenderer *renderer = [SKRenderer rendererWithDevice:MTLCreateSystemDefaultDevice()];
    renderer.scene = scene;
#endif
    CGFloat first = 0;
    for (NSNumber *time in times) {
#if defined(REVENANT_HOST_BUILD)
        RevenantSKStepActions(scene, clock_start + time.doubleValue);
#else
        [renderer updateAtTime:clock_start + time.doubleValue];
#endif
        if (time == times.firstObject) {
            first = node.position.x;
        }
        printf("%s t=%g: moved %.4f since the first frame\n", label.UTF8String, time.doubleValue, node.position.x - first);
    }
}

static void frames(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times)
{
    frames_with_events(label, scene, node, times, @{});
}

static SKNode *fresh_node(SKScene **sceneOut)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
    SKNode *node = [SKNode node];
    [scene addChild:node];
    *sceneOut = scene;
    return node;
}

static CGPathRef straight_then_up(void)
{
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 0, 0);
    CGPathAddLineToPoint(path, NULL, 100, 0);
    CGPathAddLineToPoint(path, NULL, 100, 50);
    return path;
}

static SKTexture *texture_with_gray(CGFloat gray)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceGray();
    CGContextRef context = CGBitmapContextCreate(NULL, 2, 2, 8, 2, space, kCGImageAlphaNone);
    CGContextSetGrayFillColor(context, gray, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 2, 2));
    CGImageRef image = CGBitmapContextCreateImage(context);
    SKTexture *texture = [SKTexture textureWithCGImage:image];
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return texture;
}

int main(void)
{
    @autoreleasepool {
        CGPathRef path = straight_then_up();

        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(5, 5);
            RUN_ACTION(node, [SKAction followPath:path asOffset:NO orientToPath:NO duration:1]);
            frames(@"follow-absolute", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(5, 5);
            RUN_ACTION(node, [SKAction followPath:path asOffset:YES orientToPath:YES duration:1]);
            frames(@"follow-offset-oriented", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(5, 5);
            RUN_ACTION(node, [SKAction followPath:path speed:50]);
            frames(@"follow-speed-default", scene, node, @[@1.0, @1.5, @2.0, @2.5, @3.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(5, 5);
            RUN_ACTION(node, [SKAction followPath:path asOffset:NO orientToPath:YES speed:50]);
            frames(@"follow-speed-absolute-oriented", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.zRotation = 3.0;
            RUN_ACTION(node, [SKAction rotateToAngle:-3.0 duration:1 shortestUnitArc:YES]);
            frames(@"rotate-shortest", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.zRotation = 3.0;
            RUN_ACTION(node, [SKAction rotateToAngle:-3.0 duration:1 shortestUnitArc:NO]);
            frames(@"rotate-long", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKNode *parent = [SKNode node];
            parent.paused = YES;
            [scene addChild:parent];
            SKNode *child = [SKNode node];
            [parent addChild:child];
            RUN_ACTION(child, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"child-of-paused", scene, child, @[@1.0, @1.25, @1.5, @2.0, @2.5]);
        }
        for (NSNumber *speed in @[@2, @0.5, @3]) {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKNode *parent = [SKNode node];
            parent.speed = speed.doubleValue;
            [scene addChild:parent];
            SKNode *middle = [SKNode node];
            [parent addChild:middle];
            SKNode *child = [SKNode node];
            [middle addChild:child];
            child.speed = 2;
            RUN_ACTION(child, [SKAction moveByX:100 y:0 duration:10]);
            frame_steps([NSString stringWithFormat:@"child-of-speed-%@", speed], scene, child, @[@1.0, @1.25, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.speed = 2;
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"node-own-speed-2", scene, node, @[@1.0, @1.25, @1.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(20, 0);
            RUN_ACTION(node, [[SKAction moveToX:10 duration:1] reversedAction]);
            frames(@"reversed-single-moveTo", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(20, 0);
            RUN_ACTION(node, [[SKAction sequence:@[[SKAction moveToX:10 duration:1], [SKAction moveToX:30 duration:1]]] reversedAction]);
            frames(@"reversed-absolute-sequence", scene, node, @[@1.0, @1.5, @2.0, @2.5, @3.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.position = CGPointMake(20, 0);
            RUN_ACTION(node, [SKAction sequence:@[[[SKAction moveToX:10 duration:1] reversedAction], [SKAction runBlock:^{ printf("reversed-then-block ran\n"); }]]]);
            frames(@"reversed-then-block", scene, node, @[@1.0, @1.5, @2.0, @2.25, @2.5]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.xScale = 2;
            RUN_ACTION(node, [SKAction scaleBy:2 duration:1]);
            frames(@"scaleBy-from-2", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.paused = YES;
            RUN_ACTION(node, [SKAction moveByX:10 y:0 duration:1]);
            frames(@"paused-before-first-frame", scene, node, @[@1.0, @1.25, @1.5, @1.75, @2.0, @2.25, @3.0]);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithColor:[NSColor colorWithRed:1 green:0 blue:0 alpha:1] size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            sprite.colorBlendFactor = 0;
            RUN_ACTION(sprite, [SKAction colorizeWithColor:[NSColor colorWithRed:0 green:0 blue:1 alpha:1] colorBlendFactor:1 duration:1]);
            frames(@"colorize", scene, sprite, @[@1.0, @1.5, @2.0]);
            printf("colorize color: %.4f %.4f %.4f blend %.4f\n", sprite.color.redComponent, sprite.color.greenComponent, sprite.color.blueComponent, sprite.colorBlendFactor);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            RUN_ACTION(sprite, [SKAction resizeToWidth:20 height:40 duration:1]);
            frames(@"resize-to", scene, sprite, @[@1.0, @1.25, @1.5, @2.0, @2.25]);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            RUN_ACTION(sprite, [SKAction resizeByWidth:10 height:30 duration:1]);
            frames(@"resize-by", scene, sprite, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithTexture:texture_with_gray(0.2) size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            SKTexture *other = texture_with_gray(0.8);
            RUN_ACTION(sprite, [SKAction setTexture:other resize:YES]);
            frames(@"set-texture", scene, sprite, @[@1.0, @1.5]);
            printf("set-texture is other: %d\n", sprite.texture == other);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            SKTexture *a = texture_with_gray(0.1);
            SKTexture *b = texture_with_gray(0.5);
            SKTexture *c = texture_with_gray(0.9);
            RUN_ACTION(sprite, [SKAction animateWithTextures:@[a, b, c] timePerFrame:0.5]);
            frames_with_events(@"animate-textures", scene, sprite, @[@1.0, @1.25, @1.5, @2.0, @2.25, @2.5, @2.75], @{});
            printf("animate-textures final is c: %d\n", sprite.texture == c);
        }
        {
            BOOL within = YES;
            for (int sample = 0; sample < 12; sample++) {
                SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
                SKNode *node = [SKNode node];
                [scene addChild:node];
                __block double finishedAt = -1;
                RUN_ACTION(node, [SKAction sequence:@[[SKAction waitForDuration:1 withRange:1], [SKAction runBlock:^{ if (finishedAt < 0) finishedAt = 0; }]]]);
                NSTimeInterval seen = -1;
#if defined(REVENANT_HOST_BUILD)
                NSTimeInterval clock_start = CACurrentMediaTime() - 1;
                for (double t = 1.0; t <= 3.0001; t += 0.01) {
                    RevenantSKStepActions(scene, clock_start + t);
                    if (finishedAt >= 0 && seen < 0) {
                        seen = t;
                    }
                }
#else
                SKRenderer *renderer = [SKRenderer rendererWithDevice:MTLCreateSystemDefaultDevice()];
                renderer.scene = scene;
                NSTimeInterval clock_start = CACurrentMediaTime() - 1;
                for (double t = 1.0; t <= 3.0001; t += 0.01) {
                    [renderer updateAtTime:clock_start + t];
                    if (finishedAt >= 0 && seen < 0) {
                        seen = t;
                    }
                }
#endif
                if (seen < 1.5 - 0.02 || seen > 2.5 + 0.02) {
                    within = NO;
                }
            }
            printf("wait-range samples within 0.5 to 1.5 seconds: %s\n", within ? "yes" : "no");
        }
        CGPathRelease(path);
    }
    return 0;
}
