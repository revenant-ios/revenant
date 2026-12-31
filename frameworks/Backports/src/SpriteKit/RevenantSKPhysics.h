#ifndef RevenantSKPhysics_h
#define RevenantSKPhysics_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

@class SKNode;
@class SKScene;
@class SKPhysicsBody;
@class SKPhysicsWorld;
@class SKTexture;
@class SKFieldNode;

#define REVENANT_SK_POINTS_PER_METRE 150.0
#define REVENANT_SK_DEFAULT_ALPHA_THRESHOLD 0.05f

#ifdef __cplusplus
extern "C" {
#endif

SKPhysicsWorld *RevenantSKPhysicsWorldOf(SKScene *scene);
void RevenantSKSetPhysicsBody(SKNode *node, SKPhysicsBody *body);
SKPhysicsBody *RevenantSKPhysicsBodyOf(SKNode *node);
void RevenantSKStepPhysics(SKScene *scene);
void RevenantSKPhysicsNodeLeft(SKNode *node);
SKScene *RevenantSKNodeScene(SKNode *node);
SKPhysicsBody *RevenantSKBodyWithCGImage(CGImageRef image, float alphaThreshold, CGSize size);
void RevenantSKRegisterField(SKFieldNode *field);
CGVector RevenantSKSampleFields(SKPhysicsWorld *world, CGPoint point);
CGAffineTransform RevenantSKLocalTransform(SKNode *node);
CGAffineTransform RevenantSKAbsoluteTransform(SKNode *node);
void RevenantSKFieldSnapshot(SKFieldNode *field);
CGVector RevenantSKFieldSample(SKFieldNode *field, CGPoint point);
CGVector RevenantSKFieldForce(SKFieldNode *field, CGPoint point, CGVector velocity, CGFloat mass, CGFloat charge, NSTimeInterval deltaTime);
CGVector RevenantSKFieldMagnetic(SKFieldNode *field, CGPoint point, CGVector velocity, CGFloat charge);
BOOL RevenantSKFieldReaches(SKFieldNode *field, CGPoint point);
BOOL RevenantSKFieldActsOn(SKFieldNode *field, CGPoint point, uint32_t bodyFieldBitMask);
BOOL RevenantSKFieldIsExclusive(SKFieldNode *field);
BOOL RevenantSKFieldIsVelocity(SKFieldNode *field);
CGVector RevenantSKFieldVelocity(SKFieldNode *field, CGPoint point);
CGImageRef RevenantSKTextureImage(SKTexture *texture);
double RevenantSKPhysicsBenchmark(NSUInteger bodies, NSUInteger frames);

#ifdef __cplusplus
}
#endif

#endif
