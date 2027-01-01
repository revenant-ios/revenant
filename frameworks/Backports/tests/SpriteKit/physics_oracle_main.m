#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#define SKPhysicsBody RevenantSKPhysicsBody
#define SKPhysicsWorld RevenantSKPhysicsWorld
#define SKPhysicsContact RevenantSKPhysicsContact
#define SKPhysicsJointPin RevenantSKPhysicsJointPin
#define SKFieldNode RevenantSKFieldNode
#define SKPhysicsJointSpring RevenantSKPhysicsJointSpring
#define SKPhysicsJointFixed RevenantSKPhysicsJointFixed
#define SKPhysicsJointSliding RevenantSKPhysicsJointSliding
#define SKPhysicsJointLimit RevenantSKPhysicsJointLimit
#endif

#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <SpriteKit/SpriteKit.h>
#import <Metal/Metal.h>

#if defined(REVENANT_HOST_BUILD)
#import "../../src/SpriteKit/RevenantSKPhysics.h"
#import "../../src/SpriteKit/RevenantSKActions.h"
#endif

@interface RevenantPhysicsProbe : NSObject <SKPhysicsContactDelegate>
@property (nonatomic) NSUInteger beginCount;
@property (nonatomic) NSUInteger endCount;
@property (nonatomic) CGFloat lastImpulse;
@end

@implementation RevenantPhysicsProbe
- (void)didBeginContact:(SKPhysicsContact *)contact
{
    self.beginCount++;
    self.lastImpulse = contact.collisionImpulse;
}
- (void)didEndContact:(SKPhysicsContact *)contact
{
    self.endCount++;
}
@end

static CFTimeInterval clock_start;

static SKRenderer *rendererFor(SKScene *scene)
{
#if defined(REVENANT_HOST_BUILD)
    (void)scene;
    return nil;
#else
    SKRenderer *renderer = [SKRenderer rendererWithDevice:MTLCreateSystemDefaultDevice()];
    renderer.scene = scene;
    return renderer;
#endif
}

static void tick(SKScene *scene, SKRenderer *renderer, NSUInteger index)
{
#if defined(REVENANT_HOST_BUILD)
    (void)renderer;
    RevenantSKStepActions(scene, clock_start + index / 60.0);
    RevenantSKStepPhysics(scene);
#else
    (void)scene;
    [renderer updateAtTime:clock_start + index / 60.0];
#endif
}

static void runAction(SKNode *node, SKAction *action)
{
#if defined(REVENANT_HOST_BUILD)
    RevenantSKRunAction(node, action, nil, nil);
#else
    [node runAction:action];
#endif
}

static SKPhysicsWorld *worldOf(SKScene *scene)
{
#if defined(REVENANT_HOST_BUILD)
    return RevenantSKPhysicsWorldOf(scene);
#else
    return scene.physicsWorld;
#endif
}

static SKPhysicsBody *bodyOf(SKNode *node)
{
#if defined(REVENANT_HOST_BUILD)
    return RevenantSKPhysicsBodyOf(node);
#else
    return node.physicsBody;
#endif
}

static void setBody(SKNode *node, SKPhysicsBody *body)
{
#if defined(REVENANT_HOST_BUILD)
    RevenantSKSetPhysicsBody(node, body);
#else
    node.physicsBody = body;
#endif
}

static SKNode *nodeAt(SKScene *scene, CGPoint position, SKPhysicsBody *body)
{
    SKNode *node = [SKNode node];
    node.position = position;
    [scene addChild:node];
    setBody(node, body);
    return node;
}

static void massesAndMetrics(void)
{
    SKPhysicsBody *circle = [SKPhysicsBody bodyWithCircleOfRadius:10];
    printf("circle radius 10: mass %.6f area %.6f density %.4f\n", circle.mass, circle.area, circle.density);
    SKPhysicsBody *rectangle = [SKPhysicsBody bodyWithRectangleOfSize:CGSizeMake(20, 10)];
    printf("rectangle 20x10: mass %.6f area %.6f\n", rectangle.mass, rectangle.area);
    SKPhysicsBody *compound = [SKPhysicsBody bodyWithBodies:@[circle, rectangle]];
    printf("compound circle and rectangle: mass %.6f area %.6f\n", compound.mass, compound.area);
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    printf("gravity %.4f %.4f\n", worldOf(scene).gravity.dx, worldOf(scene).gravity.dy);
}

static void fall(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKNode *ball = nodeAt(scene, CGPointMake(100, 200), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
        if (index == 1 || index == 2 || index == 15 || index == 30 || index == 60) {
            printf("fall frame %lu: position %.4f %.4f velocity %.4f %.4f\n", (unsigned long)index, ball.position.x, ball.position.y, bodyOf(ball).velocity.dx, bodyOf(ball).velocity.dy);
        }
    }
}

static void speedTwo(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).speed = 2;
    SKNode *ball = nodeAt(scene, CGPointMake(100, 200), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 30; index++) {
        tick(scene, renderer, index);
    }
    printf("speed 2 at frame 30: position %.4f %.4f\n", ball.position.x, ball.position.y);
}

static void impulse(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKNode *pushed = nodeAt(scene, CGPointMake(100, 100), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    [bodyOf(pushed) applyImpulse:CGVectorMake(10, 0)];
    tick(scene, renderer, 1);
    printf("impulse 10 on mass %.6f: velocity after one frame %.4f %.4f position after one frame %.4f\n", bodyOf(pushed).mass, bodyOf(pushed).velocity.dx, bodyOf(pushed).velocity.dy, pushed.position.x);
    tick(scene, renderer, 2);
    printf("impulse position after two frames %.4f\n", pushed.position.x);
}

static void drop(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    RevenantPhysicsProbe *probe = [[RevenantPhysicsProbe alloc] init];
    worldOf(scene).contactDelegate = probe;
    nodeAt(scene, CGPointZero, [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 400, 400)]);
    SKPhysicsBody *dropBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    dropBody.restitution = 0;
    dropBody.contactTestBitMask = 0xFFFFFFFF;
    SKNode *drop = nodeAt(scene, CGPointMake(200, 200), dropBody);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 300; index++) {
        tick(scene, renderer, index);
        if (index == 60 || index == 120 || index == 180 || index == 300) {
            printf("drop frame %lu: position %.4f %.4f velocity %.4f %.4f resting %d begin %lu end %lu impulse %.4f\n", (unsigned long)index, drop.position.x, drop.position.y, bodyOf(drop).velocity.dx, bodyOf(drop).velocity.dy, bodyOf(drop).resting, (unsigned long)probe.beginCount, (unsigned long)probe.endCount, probe.lastImpulse);
        }
    }
}

static void masks(BOOL ballCollides, BOOL floorCollides, const char *label)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *floorBody = [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 400, 400)];
    floorBody.categoryBitMask = 2;
    floorBody.collisionBitMask = floorCollides ? 0xFFFFFFFF : 0;
    nodeAt(scene, CGPointZero, floorBody);
    SKPhysicsBody *ballBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    ballBody.categoryBitMask = 1;
    ballBody.collisionBitMask = ballCollides ? 0xFFFFFFFF : 0;
    SKNode *ball = nodeAt(scene, CGPointMake(200, 200), ballBody);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 120; index++) {
        tick(scene, renderer, index);
    }
    printf("masks %s: ball y at frame 120 %.4f\n", label, ball.position.y);
}

static void defaults(void)
{
    SKPhysicsBody *circle = [SKPhysicsBody bodyWithCircleOfRadius:10];
    printf("default circle: restitution %.4f friction %.4f linearDamping %.4f angularDamping %.4f density %.4f dynamic %d allowsRotation %d affectedByGravity %d pinned %d\n", circle.restitution, circle.friction, circle.linearDamping, circle.angularDamping, circle.density, circle.dynamic, circle.allowsRotation, circle.affectedByGravity, circle.pinned);
    SKPhysicsBody *edge = [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 400, 400)];
    printf("default edge loop: restitution %.4f friction %.4f dynamic %d mass %.4f\n", edge.restitution, edge.friction, edge.dynamic, edge.mass);
}

static void idle(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *body = [SKPhysicsBody bodyWithCircleOfRadius:10];
    body.affectedByGravity = NO;
    nodeAt(scene, CGPointMake(100, 100), body);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 120; index++) {
        tick(scene, renderer, index);
        if (index == 29 || index == 30 || index == 31 || index == 60 || index == 120) {
            printf("idle body frame %lu: resting %d velocity %.4f %.4f\n", (unsigned long)index, body.resting, body.velocity.dx, body.velocity.dy);
        }
    }
}

static void forcePersistence(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKNode *node = nodeAt(scene, CGPointMake(100, 100), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    [bodyOf(node) applyForce:CGVectorMake(100, 0)];
    for (NSUInteger index = 1; index <= 3; index++) {
        tick(scene, renderer, index);
        printf("force 100 frame %lu: velocity %.4f\n", (unsigned long)index, bodyOf(node).velocity.dx);
    }
}

static void rotation(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKNode *torqued = nodeAt(scene, CGPointMake(100, 100), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKNode *pushed = nodeAt(scene, CGPointMake(200, 200), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    [bodyOf(torqued) applyTorque:0.001];
    [bodyOf(pushed) applyAngularImpulse:0.001];
    tick(scene, renderer, 1);
    printf("torque 0.001 angular velocity after one frame %.6f\n", bodyOf(torqued).angularVelocity);
    printf("angular impulse 0.001 angular velocity after one frame %.6f\n", bodyOf(pushed).angularVelocity);
}

static void reboundRatio(CGFloat ballRestitution, CGFloat floorRestitution, BOOL useDefaults)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *floorBody = [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 400, 400)];
    SKPhysicsBody *ballBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    if (!useDefaults) {
        floorBody.restitution = floorRestitution;
        ballBody.restitution = ballRestitution;
    }
    nodeAt(scene, CGPointZero, floorBody);
    SKNode *ball = nodeAt(scene, CGPointMake(200, 200), ballBody);
    SKRenderer *renderer = rendererFor(scene);
    CGFloat lowest = 0, highest = 0;
    for (NSUInteger index = 0; index <= 240; index++) {
        tick(scene, renderer, index);
        CGFloat vy = bodyOf(ball).velocity.dy;
        if (vy < lowest) lowest = vy;
        if (index > 1 && vy > highest) highest = vy;
    }
    printf("rebound ball %.2f floor %.2f defaults %d: lowest velocity %.4f highest velocity %.4f\n", ballRestitution, floorRestitution, useDefaults, lowest, highest);
}

static void queries(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKPhysicsBody *body = [SKPhysicsBody bodyWithCircleOfRadius:10];
    nodeAt(scene, CGPointMake(100, 100), body);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    SKPhysicsWorld *world = worldOf(scene);
    printf("query at point (100,105): %d, at (200,200): %d\n", [world bodyAtPoint:CGPointMake(100, 105)] != nil, [world bodyAtPoint:CGPointMake(200, 200)] != nil);
    printf("query in rect (90,90,20,20): %d, in rect (200,200,10,10): %d\n", [world bodyInRect:CGRectMake(90, 90, 20, 20)] != nil, [world bodyInRect:CGRectMake(200, 200, 10, 10)] != nil);
    printf("query ray (0,100) to (400,100): %d, ray (0,300) to (400,300): %d\n", [world bodyAlongRayStart:CGPointMake(0, 100) end:CGPointMake(400, 100)] != nil, [world bodyAlongRayStart:CGPointMake(0, 300) end:CGPointMake(400, 300)] != nil);
    __block NSUInteger count = 0;
    __block CGPoint firstPoint = CGPointZero;
    __block CGVector firstNormal = CGVectorMake(0, 0);
    [world enumerateBodiesAlongRayStart:CGPointMake(0, 100) end:CGPointMake(400, 100) usingBlock:^(SKPhysicsBody *found, CGPoint point, CGVector normal, BOOL *stop) {
        if (count == 0) {
            firstPoint = point;
            firstNormal = normal;
        }
        count++;
    }];
    printf("enumerate along ray: %lu bodies, first point %.4f %.4f normal %.4f %.4f\n", (unsigned long)count, firstPoint.x, firstPoint.y, firstNormal.dx, firstNormal.dy);
}

static void pinJoint(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *anchorBody = [SKPhysicsBody bodyWithCircleOfRadius:1];
    anchorBody.dynamic = NO;
    SKNode *anchor = nodeAt(scene, CGPointMake(100, 300), anchorBody);
    SKNode *swinger = nodeAt(scene, CGPointMake(150, 300), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKPhysicsJointPin *joint = [SKPhysicsJointPin jointWithBodyA:anchorBody bodyB:bodyOf(swinger) anchor:CGPointMake(100, 300)];
    [worldOf(scene) addJoint:joint];
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
        if (index == 30 || index == 60) {
            printf("pin joint frame %lu: swinger %.4f %.4f anchor %.4f %.4f\n", (unsigned long)index, swinger.position.x, swinger.position.y, anchor.position.x, anchor.position.y);
        }
    }
}

static void fixedJoint(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *anchorBody = [SKPhysicsBody bodyWithCircleOfRadius:1];
    anchorBody.dynamic = NO;
    nodeAt(scene, CGPointMake(100, 300), anchorBody);
    SKNode *welded = nodeAt(scene, CGPointMake(150, 300), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKPhysicsJointFixed *joint = [SKPhysicsJointFixed jointWithBodyA:anchorBody bodyB:bodyOf(welded) anchor:CGPointMake(100, 300)];
    [worldOf(scene) addJoint:joint];
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
        if (index == 1 || index == 60) {
            printf("fixed joint frame %lu: body %.4f %.4f angle %.6f reaction %.4f %.4f torque %.4f\n", (unsigned long)index, welded.position.x, welded.position.y, welded.zRotation, joint.reactionForce.dx, joint.reactionForce.dy, joint.reactionTorque);
        }
    }
}

static void springJoint(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKPhysicsBody *firstBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    SKNode *first = nodeAt(scene, CGPointMake(100, 300), firstBody);
    SKPhysicsBody *secondBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    SKNode *second = nodeAt(scene, CGPointMake(200, 300), secondBody);
    SKPhysicsJointSpring *joint = [SKPhysicsJointSpring jointWithBodyA:firstBody bodyB:secondBody anchorA:CGPointMake(100, 300) anchorB:CGPointMake(200, 300)];
    joint.frequency = 1;
    joint.damping = 0.5;
    [worldOf(scene) addJoint:joint];
    secondBody.velocity = CGVectorMake(0, 50);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 120; index++) {
        tick(scene, renderer, index);
        if (index == 30 || index == 120) {
            printf("spring joint frame %lu: first %.4f %.4f second %.4f %.4f\n", (unsigned long)index, first.position.x, first.position.y, second.position.x, second.position.y);
        }
    }
}

static void slidingJoint(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(-9.8, 0);
    SKPhysicsBody *anchorBody = [SKPhysicsBody bodyWithCircleOfRadius:1];
    anchorBody.dynamic = NO;
    nodeAt(scene, CGPointMake(100, 300), anchorBody);
    SKNode *slider = nodeAt(scene, CGPointMake(150, 300), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKPhysicsJointSliding *joint = [SKPhysicsJointSliding jointWithBodyA:anchorBody bodyB:bodyOf(slider) anchor:CGPointMake(100, 300) axis:CGVectorMake(1, 0)];
    joint.shouldEnableLimits = NO;
    [worldOf(scene) addJoint:joint];
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
        if (index == 30 || index == 60) {
            printf("sliding joint frame %lu: slider %.4f %.4f\n", (unsigned long)index, slider.position.x, slider.position.y);
        }
    }
}

static void slidingLimit(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(-9.8, 0);
    SKPhysicsBody *anchorBody = [SKPhysicsBody bodyWithCircleOfRadius:1];
    anchorBody.dynamic = NO;
    nodeAt(scene, CGPointMake(100, 300), anchorBody);
    SKNode *slider = nodeAt(scene, CGPointMake(150, 300), [SKPhysicsBody bodyWithCircleOfRadius:10]);
    SKPhysicsJointSliding *joint = [SKPhysicsJointSliding jointWithBodyA:anchorBody bodyB:bodyOf(slider) anchor:CGPointMake(100, 300) axis:CGVectorMake(1, 0)];
    joint.shouldEnableLimits = YES;
    joint.lowerDistanceLimit = -20;
    joint.upperDistanceLimit = 30;
    [worldOf(scene) addJoint:joint];
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
        if (index == 30 || index == 60) {
            printf("sliding limit frame %lu: slider %.4f %.4f\n", (unsigned long)index, slider.position.x, slider.position.y);
        }
    }
}

static void limitJoint(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    SKPhysicsBody *anchorBody = [SKPhysicsBody bodyWithCircleOfRadius:1];
    anchorBody.dynamic = NO;
    nodeAt(scene, CGPointMake(100, 300), anchorBody);
    SKPhysicsBody *hangingBody = [SKPhysicsBody bodyWithCircleOfRadius:10];
    SKNode *hanging = nodeAt(scene, CGPointMake(100, 200), hangingBody);
    SKPhysicsJointLimit *joint = [SKPhysicsJointLimit jointWithBodyA:anchorBody bodyB:hangingBody anchorA:CGPointMake(100, 300) anchorB:CGPointMake(100, 200)];
    joint.maxLength = 80;
    [worldOf(scene) addJoint:joint];
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 120; index++) {
        tick(scene, renderer, index);
        if (index == 30 || index == 120) {
            printf("limit joint frame %lu: hanging %.4f %.4f\n", (unsigned long)index, hanging.position.x, hanging.position.y);
        }
    }
}

static void bodyAction(const char *label, SKAction *action, BOOL zeroGravity, CGFloat radius)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    if (zeroGravity) {
        worldOf(scene).gravity = CGVectorMake(0, 0);
    }
    SKNode *node = nodeAt(scene, CGPointMake(100, 100), [SKPhysicsBody bodyWithCircleOfRadius:radius]);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    runAction(node, action);
    for (NSUInteger index = 1; index <= 40; index++) {
        tick(scene, renderer, index);
        if (index == 10 || index == 30 || index == 31 || index == 40) {
            printf("%s frame %lu: velocity %.4f %.4f angular %.6f mass %.6f\n", label, (unsigned long)index, bodyOf(node).velocity.dx, bodyOf(node).velocity.dy, bodyOf(node).angularVelocity, bodyOf(node).mass);
        }
    }
}

static void bodyActions(void)
{
    bodyAction("action force 100 duration 0.5", [SKAction applyForce:CGVectorMake(100, 0) duration:0.5], YES, 10);
    bodyAction("action impulse 10 duration 0.5", [SKAction applyImpulse:CGVectorMake(10, 0) duration:0.5], YES, 10);
    bodyAction("action torque 0.001 duration 0.5", [SKAction applyTorque:0.001 duration:0.5], YES, 10);
    bodyAction("action angular impulse 0.001 duration 0.5", [SKAction applyAngularImpulse:0.001 duration:0.5], YES, 10);
    bodyAction("action change mass to 0.02 duration 0.5", [SKAction changeMassTo:0.02 duration:0.5], YES, 10);
    bodyAction("action change mass by 0.01 duration 0.5", [SKAction changeMassBy:0.01 duration:0.5], YES, 10);
}

static void twoDynamicBodies(uint32_t catA, uint32_t colA, uint32_t catB, uint32_t colB, CGFloat radiusB, const char *label)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(800, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKPhysicsBody *bodyA = [SKPhysicsBody bodyWithCircleOfRadius:10];
    bodyA.categoryBitMask = catA;
    bodyA.collisionBitMask = colA;
    bodyA.linearDamping = 0;
    bodyA.velocity = CGVectorMake(100, 0);
    SKNode *a = nodeAt(scene, CGPointMake(100, 200), bodyA);
    SKPhysicsBody *bodyB = [SKPhysicsBody bodyWithCircleOfRadius:radiusB];
    bodyB.categoryBitMask = catB;
    bodyB.collisionBitMask = colB;
    bodyB.linearDamping = 0;
    SKNode *b = nodeAt(scene, CGPointMake(130, 200), bodyB);
    SKRenderer *renderer = rendererFor(scene);
    for (NSUInteger index = 0; index <= 60; index++) {
        tick(scene, renderer, index);
    }
    printf("two dynamic %s: a %.4f velocity %.4f b %.4f velocity %.4f\n", label, a.position.x, bodyOf(a).velocity.dx, b.position.x, bodyOf(b).velocity.dx);
}

static void twoDynamicMasks(void)
{
    twoDynamicBodies(1, 0, 2, 0xFFFFFFFF, 10, "equal masses, A none, B all");
    twoDynamicBodies(1, 0xFFFFFFFF, 2, 0, 10, "equal masses, A all, B none");
    twoDynamicBodies(1, 0xFFFFFFFF, 2, 0xFFFFFFFF, 10, "equal masses, both all");
    twoDynamicBodies(1, 0, 2, 0, 10, "equal masses, both none");
    twoDynamicBodies(1, 0, 2, 0xFFFFFFFF, 20, "B heavier, A none, B all");
    twoDynamicBodies(1, 0xFFFFFFFF, 2, 0, 20, "B heavier, A all, B none");
    twoDynamicBodies(1, 0xFFFFFFFF, 2, 0xFFFFFFFF, 20, "B heavier, both all");
    twoDynamicBodies(1, 0, 2, 0, 20, "B heavier, both none");
}

static CGImageRef textureImage(int kind)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 64, 64, 8, 64 * 4, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    CGContextClearRect(context, CGRectMake(0, 0, 64, 64));
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    if (kind == 0) {
        CGContextFillEllipseInRect(context, CGRectMake(8, 8, 48, 48));
    } else {
        CGContextFillRect(context, CGRectMake(8, 8, 16, 48));
        CGContextFillRect(context, CGRectMake(8, 8, 48, 16));
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

static SKPhysicsBody *textureBody(CGImageRef image, float threshold, BOOL useDefault)
{
#if defined(REVENANT_HOST_BUILD)
    return RevenantSKBodyWithCGImage(image, useDefault ? REVENANT_SK_DEFAULT_ALPHA_THRESHOLD : threshold, CGSizeMake(64, 64));
#else
    SKTexture *texture = [SKTexture textureWithCGImage:image];
    if (useDefault) {
        return [SKPhysicsBody bodyWithTexture:texture size:CGSizeMake(64, 64)];
    }
    return [SKPhysicsBody bodyWithTexture:texture alphaThreshold:threshold size:CGSizeMake(64, 64)];
#endif
}

static void textureBodies(void)
{
    const char *names[] = {"disk", "L shape"};
    for (int kind = 0; kind < 2; kind++) {
        CGImageRef image = textureImage(kind);
        float thresholds[] = {0.01f, 0.25f, 0.5f, 0.75f, 0.99f};
        for (int index = 0; index < 5; index++) {
            SKPhysicsBody *body = textureBody(image, thresholds[index], NO);
            printf("texture %s threshold %.2f: area %.4f mass %.6f\n", names[kind], thresholds[index], body.area, body.mass);
        }
        SKPhysicsBody *defaultBody = textureBody(image, 0, YES);
        printf("texture %s default: area %.4f mass %.6f\n", names[kind], defaultBody.area, defaultBody.mass);
        SKScene *scene = [SKScene sceneWithSize:CGSizeMake(200, 200)];
        nodeAt(scene, CGPointZero, [SKPhysicsBody bodyWithEdgeLoopFromRect:CGRectMake(0, 0, 200, 200)]);
        SKNode *shape = nodeAt(scene, CGPointMake(100, 150), textureBody(image, 0, YES));
        SKRenderer *renderer = rendererFor(scene);
        for (NSUInteger index = 0; index <= 120; index++) {
            tick(scene, renderer, index);
        }
        printf("texture %s dropped: position %.4f %.4f\n", names[kind], shape.position.x, shape.position.y);
        CGImageRelease(image);
    }
}

static void addField(SKScene *scene, SKFieldNode *field)
{
    [scene addChild:field];
#if defined(REVENANT_HOST_BUILD)
    RevenantSKRegisterField(field);
#endif
}

static void sampleField(const char *label, SKFieldNode *field)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    addField(scene, field);
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    printf("%s:", label);
    CGPoint points[] = {CGPointMake(250, 200), CGPointMake(200, 300), CGPointMake(50, 50)};
    for (int index = 0; index < 3; index++) {
        vector_float3 sample = [worldOf(scene) sampleFieldsAt:(vector_float3){(float)points[index].x, (float)points[index].y, 0}];
        printf(" %.4f %.4f", sample.x + 0, sample.y + 0);
    }
    printf("\n");
}

static void fieldSamples(void)
{
    sampleField("field sample radial default", [SKFieldNode radialGravityField]);
    SKFieldNode *radialZero = [SKFieldNode radialGravityField];
    radialZero.falloff = 0;
    radialZero.strength = 2;
    sampleField("field sample radial falloff 0 strength 2", radialZero);
    SKFieldNode *linear = [SKFieldNode linearGravityFieldWithVector:(vector_float3){0, -2, 0}];
    linear.strength = 3;
    linear.falloff = 2;
    sampleField("field sample linear (0,-2) s3 falloff 2", linear);
    sampleField("field sample spring default", [SKFieldNode springField]);
    SKFieldNode *spring2 = [SKFieldNode springField];
    spring2.falloff = 2;
    sampleField("field sample spring falloff 2", spring2);
    sampleField("field sample electric default", [SKFieldNode electricField]);
    SKFieldNode *vortex = [SKFieldNode vortexField];
    vortex.falloff = 1;
    sampleField("field sample vortex falloff 1", vortex);
    SKFieldNode *minimum = [SKFieldNode radialGravityField];
    minimum.minimumRadius = 100;
    sampleField("field sample radial minimumRadius 100", minimum);
    SKFieldNode *disabled = [SKFieldNode radialGravityField];
    disabled.enabled = NO;
    sampleField("field sample disabled", disabled);
    SKFieldNode *custom = [SKFieldNode customFieldWithEvaluationBlock:^vector_float3(vector_float3 p, vector_float3 v, float m, float c, NSTimeInterval dt) {
        return (vector_float3){1, 2, 0};
    }];
    sampleField("field sample custom (1,2)", custom);
}

static void fieldBodyRun(const char *label, SKScene *scene, SKPhysicsBody *body, CGPoint at, int ticks)
{
    SKNode *node = nodeAt(scene, at, body);
    SKRenderer *renderer = rendererFor(scene);
    for (int index = 0; index <= ticks; index++) {
        tick(scene, renderer, index);
    }
    printf("%s: position %.4f %.4f velocity %.4f %.4f\n", label, node.position.x, node.position.y, bodyOf(node).velocity.dx, bodyOf(node).velocity.dy);
}

static void fieldBodies(void)
{
    SKScene *radial = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(radial).gravity = CGVectorMake(0, 0);
    addField(radial, [SKFieldNode radialGravityField]);
    SKPhysicsBody *plain = [SKPhysicsBody bodyWithCircleOfRadius:10];
    plain.linearDamping = 0;
    fieldBodyRun("field body radial, default mass", radial, plain, CGPointMake(250, 200), 3);

    SKScene *electric = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(electric).gravity = CGVectorMake(0, 0);
    addField(electric, [SKFieldNode electricField]);
    SKPhysicsBody *charged = [SKPhysicsBody bodyWithCircleOfRadius:10];
    charged.linearDamping = 0;
    charged.charge = 1;
    fieldBodyRun("field body electric charge 1", electric, charged, CGPointMake(250, 200), 3);

    SKScene *uncharged = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(uncharged).gravity = CGVectorMake(0, 0);
    addField(uncharged, [SKFieldNode electricField]);
    SKPhysicsBody *neutral = [SKPhysicsBody bodyWithCircleOfRadius:10];
    neutral.linearDamping = 0;
    fieldBodyRun("field body electric charge 0", uncharged, neutral, CGPointMake(250, 200), 3);

    SKScene *masked = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(masked).gravity = CGVectorMake(0, 0);
    SKFieldNode *maskField = [SKFieldNode radialGravityField];
    maskField.categoryBitMask = 4;
    addField(masked, maskField);
    SKPhysicsBody *matching = [SKPhysicsBody bodyWithCircleOfRadius:10];
    matching.linearDamping = 0;
    matching.fieldBitMask = 4;
    fieldBodyRun("field body mask matching", masked, matching, CGPointMake(250, 200), 3);
    SKPhysicsBody *other = [SKPhysicsBody bodyWithCircleOfRadius:10];
    other.linearDamping = 0;
    other.fieldBitMask = 2;
    fieldBodyRun("field body mask other", masked, other, CGPointMake(250, 100), 3);

    SKScene *regional = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(regional).gravity = CGVectorMake(0, 0);
    SKFieldNode *region = [SKFieldNode radialGravityField];
    region.region = [[SKRegion alloc] initWithRadius:100];
    addField(regional, region);
    SKPhysicsBody *inside = [SKPhysicsBody bodyWithCircleOfRadius:10];
    inside.linearDamping = 0;
    fieldBodyRun("field body in region", regional, inside, CGPointMake(50, 50), 3);
    SKPhysicsBody *outside = [SKPhysicsBody bodyWithCircleOfRadius:10];
    outside.linearDamping = 0;
    fieldBodyRun("field body outside region", regional, outside, CGPointMake(250, 200), 3);

    SKScene *custom = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(custom).gravity = CGVectorMake(0, 0);
    addField(custom, [SKFieldNode customFieldWithEvaluationBlock:^vector_float3(vector_float3 p, vector_float3 v, float m, float c, NSTimeInterval dt) {
        return (vector_float3){1, 0, 0};
    }]);
    SKPhysicsBody *pushed = [SKPhysicsBody bodyWithCircleOfRadius:10];
    pushed.linearDamping = 0;
    fieldBodyRun("field body custom (1,0)", custom, pushed, CGPointMake(200, 200), 3);
}

static void velocityFields(void)
{
    SKScene *inside = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(inside).gravity = CGVectorMake(0, 0);
    SKFieldNode *velocity = [SKFieldNode velocityFieldWithVector:(vector_float3){50, 0, 0}];
    velocity.strength = 0.5;
    velocity.falloff = 2;
    velocity.region = [[SKRegion alloc] initWithRadius:100];
    addField(inside, velocity);
    SKPhysicsBody *carried = [SKPhysicsBody bodyWithCircleOfRadius:10];
    carried.linearDamping = 0.1;
    fieldBodyRun("field body velocity (50,0) inside region", inside, carried, CGPointMake(50, 50), 3);
    SKPhysicsBody *outside = [SKPhysicsBody bodyWithCircleOfRadius:10];
    outside.linearDamping = 0.1;
    fieldBodyRun("field body velocity (50,0) outside region", inside, outside, CGPointMake(250, 200), 3);

    SKScene *heavy = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(heavy).gravity = CGVectorMake(0, 0);
    SKFieldNode *massive = [SKFieldNode velocityFieldWithVector:(vector_float3){0, 2, 0}];
    addField(heavy, massive);
    SKPhysicsBody *slow = [SKPhysicsBody bodyWithCircleOfRadius:20];
    slow.linearDamping = 0;
    slow.mass = 4;
    fieldBodyRun("field body velocity (0,2) mass 4", heavy, slow, CGPointMake(200, 200), 3);
}

static void addFieldTo(SKNode *parent, SKFieldNode *field)
{
    [parent addChild:field];
#if defined(REVENANT_HOST_BUILD)
    RevenantSKRegisterField(field);
#endif
}

static SKScene *centredScene(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(400, 400)];
    worldOf(scene).gravity = CGVectorMake(0, 0);
    SKNode *anchor = [SKNode node];
    anchor.position = CGPointMake(20, 380);
    [scene addChild:anchor];
    setBody(anchor, [SKPhysicsBody bodyWithCircleOfRadius:5]);
    return scene;
}

static SKNode *transformedParent(SKScene *scene, CGPoint position, CGFloat scale, CGFloat rotation)
{
    SKNode *parent = [SKNode node];
    parent.position = position;
    parent.xScale = scale;
    parent.yScale = scale;
    parent.zRotation = rotation;
    [scene addChild:parent];
    return parent;
}

static void worldSamples(const char *label, SKScene *scene)
{
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    tick(scene, renderer, 1);
    printf("%s:", label);
    CGPoint points[] = {CGPointMake(310, 200), CGPointMake(200, 300), CGPointMake(250, 50), CGPointMake(100, 200), CGPointMake(280, 50)};
    for (int index = 0; index < 5; index++) {
        vector_float3 sample = [worldOf(scene) sampleFieldsAt:(vector_float3){(float)points[index].x, (float)points[index].y, 0}];
        printf(" %.4f %.4f", sample.x + 0, sample.y + 0);
    }
    printf("\n");
}

static SKFieldNode *echoField(void)
{
    return [SKFieldNode customFieldWithEvaluationBlock:^vector_float3(vector_float3 p, vector_float3 v, float m, float c, NSTimeInterval dt) {
        return (vector_float3){p.x, p.y, 0};
    }];
}

static void centredFields(void)
{
    SKScene *scene = centredScene();
    SKFieldNode *radial = [SKFieldNode radialGravityField];
    radial.position = CGPointMake(300, 200);
    addFieldTo(scene, radial);
    worldSamples("centre radial in scene at (300,200)", scene);

    scene = centredScene();
    SKNode *parent = transformedParent(scene, CGPointMake(100, 50), 2, M_PI / 2);
    SKFieldNode *linear = [SKFieldNode linearGravityFieldWithVector:(vector_float3){0, -2, 0}];
    linear.position = CGPointMake(50, 0);
    addFieldTo(parent, linear);
    worldSamples("centre linear (0,-2) under scale 2, rotation pi/2", scene);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 2, M_PI / 2);
    SKFieldNode *electric = [SKFieldNode electricField];
    electric.position = CGPointMake(50, 0);
    addFieldTo(parent, electric);
    worldSamples("centre electric under scale 2, rotation pi/2", scene);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 2, M_PI / 2);
    SKFieldNode *vortex = [SKFieldNode vortexField];
    vortex.position = CGPointMake(50, 0);
    addFieldTo(parent, vortex);
    worldSamples("centre vortex under scale 2, rotation pi/2", scene);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 1, M_PI / 2);
    SKFieldNode *spring = [SKFieldNode springField];
    spring.position = CGPointMake(50, 0);
    addFieldTo(parent, spring);
    worldSamples("centre spring under rotation pi/2", scene);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 2, 0);
    SKFieldNode *regional = [SKFieldNode radialGravityField];
    regional.position = CGPointMake(50, 0);
    regional.region = [[SKRegion alloc] initWithRadius:50];
    addFieldTo(parent, regional);
    worldSamples("centre radial region r50 under scale 2", scene);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 2, M_PI / 2);
    SKFieldNode *custom = echoField();
    custom.position = CGPointMake(50, 0);
    addFieldTo(parent, custom);
    worldSamples("centre custom under scale 2, rotation pi/2", scene);

    scene = centredScene();
    SKFieldNode *magnetic = [SKFieldNode magneticField];
    magnetic.position = CGPointMake(300, 200);
    addFieldTo(scene, magnetic);
    worldSamples("centre magnetic in scene at (300,200)", scene);
}

static void centredRuns(void)
{
    SKScene *scene = centredScene();
    SKFieldNode *radial = [SKFieldNode radialGravityField];
    radial.position = CGPointMake(300, 200);
    addFieldTo(scene, radial);
    SKPhysicsBody *plain = [SKPhysicsBody bodyWithCircleOfRadius:10];
    plain.linearDamping = 0;
    fieldBodyRun("centre body radial (300,200) at (250,200)", scene, plain, CGPointMake(250, 200), 3);

    scene = centredScene();
    SKNode *parent = transformedParent(scene, CGPointMake(100, 0), 2, 0);
    SKFieldNode *pulled = [SKFieldNode radialGravityField];
    pulled.position = CGPointMake(50, 200);
    addFieldTo(parent, pulled);
    SKPhysicsBody *scaled = [SKPhysicsBody bodyWithCircleOfRadius:10];
    scaled.linearDamping = 0;
    fieldBodyRun("centre body radial under scale 2 at (250,200)", scene, scaled, CGPointMake(250, 200), 3);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 50), 2, 0);
    SKFieldNode *pushed = [SKFieldNode velocityFieldWithVector:(vector_float3){1, 0, 0}];
    pushed.position = CGPointMake(50, 0);
    addFieldTo(parent, pushed);
    SKPhysicsBody *carried = [SKPhysicsBody bodyWithCircleOfRadius:10];
    carried.linearDamping = 0;
    fieldBodyRun("centre velocity (1,0) under scale 2 rotation 0", scene, carried, CGPointMake(200, 200), 2);

    scene = centredScene();
    SKFieldNode *magnetic = [SKFieldNode magneticField];
    magnetic.position = CGPointMake(300, 200);
    addFieldTo(scene, magnetic);
    SKPhysicsBody *charged = [SKPhysicsBody bodyWithCircleOfRadius:10];
    charged.linearDamping = 0;
    charged.charge = 1;
    charged.velocity = CGVectorMake(100, 0);
    fieldBodyRun("centre magnetic charge 1 (200,200) v100", scene, charged, CGPointMake(200, 200), 3);

    scene = centredScene();
    magnetic = [SKFieldNode magneticField];
    magnetic.position = CGPointMake(300, 200);
    addFieldTo(scene, magnetic);
    SKPhysicsBody *neutral = [SKPhysicsBody bodyWithCircleOfRadius:10];
    neutral.linearDamping = 0;
    neutral.velocity = CGVectorMake(100, 0);
    fieldBodyRun("centre magnetic charge 0 (200,200) v100", scene, neutral, CGPointMake(200, 200), 3);

    scene = centredScene();
    parent = transformedParent(scene, CGPointMake(100, 100), 2, 0);
    magnetic = [SKFieldNode magneticField];
    magnetic.position = CGPointMake(100, 50);
    addFieldTo(parent, magnetic);
    SKPhysicsBody *scaledCharge = [SKPhysicsBody bodyWithCircleOfRadius:10];
    scaledCharge.linearDamping = 0;
    scaledCharge.charge = 1;
    scaledCharge.velocity = CGVectorMake(100, 0);
    fieldBodyRun("centre magnetic under scale 2 (200,200) v100", scene, scaledCharge, CGPointMake(200, 200), 3);
}

static void movedFields(void)
{
    SKScene *scene = centredScene();
    SKFieldNode *radial = [SKFieldNode radialGravityField];
    radial.position = CGPointMake(300, 200);
    addFieldTo(scene, radial);
    SKNode *node = [SKNode node];
    node.position = CGPointMake(250, 200);
    setBody(node, [SKPhysicsBody bodyWithCircleOfRadius:10]);
    [scene addChild:node];
    SKRenderer *renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    tick(scene, renderer, 1);
    radial.position = CGPointMake(100, 100);
    vector_float3 before = [worldOf(scene) sampleFieldsAt:(vector_float3){310, 200, 0}];
    tick(scene, renderer, 2);
    tick(scene, renderer, 3);
    vector_float3 after = [worldOf(scene) sampleFieldsAt:(vector_float3){310, 200, 0}];
    printf("field moved to (100,100): sample (310,200) before the step %.4f %.4f, after %.4f %.4f, body velocity %.4f %.4f\n", before.x + 0, before.y + 0, after.x + 0, after.y + 0, bodyOf(node).velocity.dx, bodyOf(node).velocity.dy);

    scene = centredScene();
    SKFieldNode *walker = [SKFieldNode radialGravityField];
    walker.position = CGPointMake(300, 200);
    addFieldTo(scene, walker);
    renderer = rendererFor(scene);
    tick(scene, renderer, 0);
    runAction(walker, [SKAction moveTo:CGPointMake(100, 100) duration:1.0]);
    for (NSUInteger index = 1; index <= 61; index++) {
        tick(scene, renderer, index);
    }
    vector_float3 walked = [worldOf(scene) sampleFieldsAt:(vector_float3){310, 200, 0}];
    printf("field moved by action to (100,100): sample (310,200) %.4f %.4f\n", walked.x + 0, walked.y + 0);
}

static void coding(void)
{
    SKPhysicsBody *body = [SKPhysicsBody bodyWithCircleOfRadius:10];
    body.friction = 0.7;
    body.restitution = 0.3;
    body.density = 2;
    body.categoryBitMask = 3;
    body.collisionBitMask = 5;
    body.contactTestBitMask = 7;
    body.allowsRotation = NO;
    body.linearDamping = 0.4;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:body requiringSecureCoding:YES error:NULL];
    SKPhysicsBody *decoded = [NSKeyedUnarchiver unarchivedObjectOfClass:[SKPhysicsBody class] fromData:data error:NULL];
    SKPhysicsBody *copy = [body copy];
    printf("coded body: friction %.4f restitution %.4f density %.4f mass %.6f categories %u %u %u allowsRotation %d linearDamping %.4f\n", decoded.friction, decoded.restitution, decoded.density, decoded.mass, decoded.categoryBitMask, decoded.collisionBitMask, decoded.contactTestBitMask, decoded.allowsRotation, decoded.linearDamping);
    printf("copied body: friction %.4f restitution %.4f density %.4f mass %.6f categories %u %u %u allowsRotation %d linearDamping %.4f\n", copy.friction, copy.restitution, copy.density, copy.mass, copy.categoryBitMask, copy.collisionBitMask, copy.contactTestBitMask, copy.allowsRotation, copy.linearDamping);
    SKPhysicsBody *anchor = [SKPhysicsBody bodyWithCircleOfRadius:1];
    SKPhysicsJointPin *pin = [SKPhysicsJointPin jointWithBodyA:anchor bodyB:body anchor:CGPointMake(3, 4)];
    pin.lowerAngleLimit = -1;
    pin.upperAngleLimit = 2;
    pin.rotationSpeed = 0.5;
    NSData *jointData = [NSKeyedArchiver archivedDataWithRootObject:pin requiringSecureCoding:YES error:NULL];
    SKPhysicsJointPin *decodedPin = [NSKeyedUnarchiver unarchivedObjectOfClass:[SKPhysicsJointPin class] fromData:jointData error:NULL];
    printf("coded pin joint: lower %.4f upper %.4f rotationSpeed %.4f bodyA mass %.6f bodyB mass %.6f\n", decodedPin.lowerAngleLimit, decodedPin.upperAngleLimit, decodedPin.rotationSpeed, decodedPin.bodyA.mass, decodedPin.bodyB.mass);
}

int main(void)
{
    @autoreleasepool {
        clock_start = CACurrentMediaTime() - 1;
        massesAndMetrics();
        defaults();
        fall();
        speedTwo();
        impulse();
        forcePersistence();
        rotation();
        drop();
        reboundRatio(0.6, 0.2, NO);
        reboundRatio(0.2, 0.6, NO);
        reboundRatio(0, 0, YES);
        masks(NO, YES, "ball collision none, floor all");
        masks(YES, NO, "ball collision all, floor none");
        idle();
        queries();
        pinJoint();
        fixedJoint();
        springJoint();
        slidingJoint();
        slidingLimit();
        limitJoint();
        bodyActions();
        coding();
        twoDynamicMasks();
        textureBodies();
        fieldSamples();
        fieldBodies();
        velocityFields();
        centredFields();
        centredRuns();
        movedFields();
    }
    return 0;
}
