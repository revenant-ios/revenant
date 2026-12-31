#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#define SKPhysicsBody RevenantSKPhysicsBody
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKPhysics.h"

static SKPhysicsBody *revenant_body_of(SKNode *node)
{
#if defined(REVENANT_HOST_BUILD)
    return RevenantSKPhysicsBodyOf(node);
#else
    return node.physicsBody;
#endif
}

static BOOL revenant_pushes(NSTimeInterval duration, CGFloat elapsed)
{
    return duration <= 0 || elapsed > 0;
}

@implementation SKAction (RevenantPhysicsActions)

+ (instancetype)applyForce:(CGVector)force duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        if (revenant_pushes(sec, elapsed)) {
            [revenant_body_of(node) applyForce:force];
        }
    }];
}

+ (instancetype)applyForce:(CGVector)force atPoint:(CGPoint)point duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        if (revenant_pushes(sec, elapsed)) {
            [revenant_body_of(node) applyForce:force atPoint:point];
        }
    }];
}

+ (instancetype)applyTorque:(CGFloat)torque duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        if (revenant_pushes(sec, elapsed)) {
            [revenant_body_of(node) applyTorque:torque];
        }
    }];
}

+ (instancetype)applyImpulse:(CGVector)impulse duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        SKPhysicsBody *body = revenant_body_of(node);
        if (sec <= 0) {
            [body applyImpulse:impulse];
        } else if (elapsed > 0) {
            [body applyForce:CGVectorMake(impulse.dx / sec, impulse.dy / sec)];
        }
    }];
}

+ (instancetype)applyImpulse:(CGVector)impulse atPoint:(CGPoint)point duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        SKPhysicsBody *body = revenant_body_of(node);
        if (sec <= 0) {
            [body applyImpulse:impulse atPoint:point];
        } else if (elapsed > 0) {
            [body applyForce:CGVectorMake(impulse.dx / sec, impulse.dy / sec) atPoint:point];
        }
    }];
}

+ (instancetype)applyAngularImpulse:(CGFloat)impulse duration:(NSTimeInterval)sec
{
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        SKPhysicsBody *body = revenant_body_of(node);
        if (sec <= 0) {
            [body applyAngularImpulse:impulse];
        } else if (elapsed > 0) {
            [body applyTorque:impulse / sec];
        }
    }];
}

+ (instancetype)changeMassTo:(float)mass duration:(NSTimeInterval)sec
{
    __block BOOL started = NO;
    __block CGFloat start = 0;
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        SKPhysicsBody *body = revenant_body_of(node);
        if (!started) {
            start = body.mass;
            started = YES;
        }
        CGFloat fraction = sec > 0 ? elapsed / sec : 1;
        body.mass = start + (mass - start) * fraction;
    }];
}

+ (instancetype)changeMassBy:(float)mass duration:(NSTimeInterval)sec
{
    __block BOOL started = NO;
    __block CGFloat start = 0;
    return [self customActionWithDuration:sec actionBlock:^(SKNode *node, CGFloat elapsed) {
        SKPhysicsBody *body = revenant_body_of(node);
        if (!started) {
            start = body.mass;
            started = YES;
        }
        CGFloat fraction = sec > 0 ? elapsed / sec : 1;
        body.mass = start + mass * fraction;
    }];
}

@end
