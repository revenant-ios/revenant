#ifndef RevenantSKPhysics_h
#define RevenantSKPhysics_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class SKNode;
@class SKScene;
@class SKPhysicsBody;
@class SKPhysicsWorld;

#define REVENANT_SK_POINTS_PER_METRE 150.0

#ifdef __cplusplus
extern "C" {
#endif

SKPhysicsWorld *RevenantSKPhysicsWorldOf(SKScene *scene);
void RevenantSKSetPhysicsBody(SKNode *node, SKPhysicsBody *body);
SKPhysicsBody *RevenantSKPhysicsBodyOf(SKNode *node);
void RevenantSKStepPhysics(SKScene *scene);
void RevenantSKPhysicsNodeLeft(SKNode *node);
SKScene *RevenantSKNodeScene(SKNode *node);
double RevenantSKPhysicsBenchmark(NSUInteger bodies, NSUInteger frames);

#ifdef __cplusplus
}
#endif

#endif
