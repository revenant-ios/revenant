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

@interface RevenantVariantTarget : NSObject
@property (nonatomic) NSUInteger bumps;
- (void)bump;
@end

@implementation RevenantVariantTarget
- (void)bump
{
    self.bumps++;
}
@end

static void frames(NSString *label, SKScene *scene, SKNode *node, NSArray<NSNumber *> *times)
{
    NSTimeInterval clock_start = CACurrentMediaTime() - 1;
#if defined(REVENANT_HOST_BUILD)
    for (NSNumber *time in times) {
        RevenantSKStepActions(scene, clock_start + time.doubleValue);
        printf("%s t=%g: pos %.4f %.4f z %.4f alpha %.4f xs %.4f ys %.4f speed %.4f\n", label.UTF8String, time.doubleValue, node.position.x, node.position.y, node.zRotation, node.alpha, node.xScale, node.yScale, node.speed);
    }
#else
    SKRenderer *renderer = [SKRenderer rendererWithDevice:MTLCreateSystemDefaultDevice()];
    renderer.scene = scene;
    for (NSNumber *time in times) {
        [renderer updateAtTime:clock_start + time.doubleValue];
        printf("%s t=%g: pos %.4f %.4f z %.4f alpha %.4f xs %.4f ys %.4f speed %.4f\n", label.UTF8String, time.doubleValue, node.position.x, node.position.y, node.zRotation, node.alpha, node.xScale, node.yScale, node.speed);
    }
#endif
}

static SKNode *fresh_node(SKScene **sceneOut)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
    SKNode *node = [SKNode node];
    [scene addChild:node];
    *sceneOut = scene;
    return node;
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
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathMoveToPoint(path, NULL, 0, 0);
        CGPathAddLineToPoint(path, NULL, 100, 0);
        CGPathAddLineToPoint(path, NULL, 100, 50);

        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleXBy:2 y:3 duration:1]);
            frames(@"scaleXBy-y", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleXTo:2 y:3 duration:1]);
            frames(@"scaleXTo-y", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleXTo:2 duration:1]);
            frames(@"scaleXTo", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleYTo:3 duration:1]);
            frames(@"scaleYTo", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleTo:2 duration:1]);
            frames(@"scaleTo", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction scaleBy:2 duration:1]);
            frames(@"scaleBy", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction moveToY:10 duration:1]);
            frames(@"moveToY", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.alpha = 0;
            RUN_ACTION(node, [SKAction fadeInWithDuration:1]);
            frames(@"fadeIn", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            node.alpha = 0.5;
            RUN_ACTION(node, [SKAction fadeAlphaBy:-0.25 duration:1]);
            frames(@"fadeAlphaBy", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction speedBy:1 duration:1]);
            frames(@"speedBy", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction speedTo:3 duration:1]);
            frames(@"speedTo", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RevenantVariantTarget *target = [[RevenantVariantTarget alloc] init];
            RUN_ACTION(node, [SKAction performSelector:@selector(bump) onTarget:target]);
            frames(@"performSelector", scene, node, @[@1.0, @1.5, @2.0]);
            printf("performSelector bumps: %lu\n", (unsigned long)target.bumps);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithTexture:texture_with_gray(0.2) size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            SKTexture *a = texture_with_gray(0.1);
            SKTexture *b = texture_with_gray(0.5);
            SKTexture *c = texture_with_gray(0.9);
            SKTexture *initial = sprite.texture;
            RUN_ACTION(sprite, [SKAction animateWithTextures:@[a, b, c] timePerFrame:0.5 resize:NO restore:YES]);
            frames(@"animate-restore", scene, sprite, @[@1.0, @1.5, @2.0, @2.5, @3.0]);
            printf("animate-restore is initial: %d\n", sprite.texture == initial);
        }
        {
            SKScene *scene; SKNode *node = fresh_node(&scene);
            RUN_ACTION(node, [SKAction followPath:path duration:1]);
            frames(@"followPath-duration", scene, node, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
            SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(10, 10)];
            [scene addChild:sprite];
            RUN_ACTION(sprite, [SKAction scaleToSize:CGSizeMake(20, 40) duration:1]);
            frames(@"scaleToSize", scene, sprite, @[@1.0, @1.5, @2.0]);
        }
        {
            SKScene *scene; SKNode *parent = fresh_node(&scene);
            SKNode *child = [SKNode node];
            child.name = @"child";
            [parent addChild:child];
            RUN_ACTION(parent, [SKAction runAction:[SKAction moveByX:10 y:0 duration:1] onChildWithName:@"child"]);
            frames(@"run-on-child", scene, child, @[@1.0, @1.5, @2.0]);
        }
        CGPathRelease(path);
    }
    return 0;
}
