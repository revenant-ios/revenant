#if defined(REVENANT_HOST_BUILD)
#define SKFieldNode RevenantSKFieldNode
#define SKPhysicsWorld RevenantSKPhysicsWorld
#define SKPhysicsBody RevenantSKPhysicsBody
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <simd/simd.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKPhysics.h"
#import "../RevenantSayOnce.h"

typedef NS_ENUM(NSInteger, RevenantFieldKind) {
    RevenantFieldKindRadial,
    RevenantFieldKindLinear,
    RevenantFieldKindSpring,
    RevenantFieldKindElectric,
    RevenantFieldKindMagnetic,
    RevenantFieldKindDrag,
    RevenantFieldKindVortex,
    RevenantFieldKindVelocity,
    RevenantFieldKindNoise,
    RevenantFieldKindTurbulence,
    RevenantFieldKindCustom,
};

static CGFloat revenant_field_default_falloff(RevenantFieldKind kind)
{
    switch (kind) {
        case RevenantFieldKindRadial:
            return 2;
        case RevenantFieldKindSpring:
            return -1;
        case RevenantFieldKindElectric:
        case RevenantFieldKindMagnetic:
            return 1;
        default:
            return 0;
    }
}

static void revenant_field_unbuilt(NSString *name)
{
    revenant_say_once_for([@"field " stringByAppendingString:name], [NSString stringWithFormat:@"%@: this field kind is not built in the backport, so it has no effect", name]);
}

@interface SKFieldNode ()
- (RevenantFieldKind)revenantKind;
- (SKFieldForceEvaluator)revenantEvaluator;
@end

@implementation SKFieldNode {
    RevenantFieldKind _kind;
    SKFieldForceEvaluator _evaluator;
    SKRegion *_region;
    float _strength;
    float _falloff;
    float _minimumRadius;
    BOOL _enabled;
    BOOL _exclusive;
    uint32_t _categoryBitMask;
    vector_float3 _direction;
    float _smoothness;
    float _animationSpeed;
    SKTexture *_texture;
}

- (instancetype)initWithRevenantKind:(RevenantFieldKind)kind
{
    if ((self = [super init])) {
        _kind = kind;
        _strength = 1;
        _falloff = (float)revenant_field_default_falloff(kind);
        _minimumRadius = 0.005f;
        _enabled = YES;
        _exclusive = NO;
        _categoryBitMask = 0xFFFFFFFF;
    }
    return self;
}

- (RevenantFieldKind)revenantKind { return _kind; }
- (SKFieldForceEvaluator)revenantEvaluator { return _evaluator; }

+ (instancetype)dragField
{
    revenant_field_unbuilt(@"dragField");
    return [[self alloc] initWithRevenantKind:RevenantFieldKindDrag];
}

+ (instancetype)vortexField
{
    return [[self alloc] initWithRevenantKind:RevenantFieldKindVortex];
}

+ (instancetype)radialGravityField
{
    return [[self alloc] initWithRevenantKind:RevenantFieldKindRadial];
}

+ (instancetype)linearGravityFieldWithVector:(vector_float3)direction
{
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindLinear];
    field.direction = direction;
    return field;
}

+ (instancetype)velocityFieldWithVector:(vector_float3)direction
{
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindVelocity];
    field.direction = direction;
    return field;
}

+ (instancetype)velocityFieldWithTexture:(SKTexture *)velocityTexture
{
    revenant_field_unbuilt(@"velocityFieldWithTexture:");
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindVelocity];
    field.texture = velocityTexture;
    return field;
}

+ (instancetype)noiseFieldWithSmoothness:(CGFloat)smoothness animationSpeed:(CGFloat)speed
{
    revenant_field_unbuilt(@"noiseFieldWithSmoothness:animationSpeed:");
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindNoise];
    field.smoothness = (float)smoothness;
    field.animationSpeed = (float)speed;
    return field;
}

+ (instancetype)turbulenceFieldWithSmoothness:(CGFloat)smoothness animationSpeed:(CGFloat)speed
{
    revenant_field_unbuilt(@"turbulenceFieldWithSmoothness:animationSpeed:");
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindTurbulence];
    field.smoothness = (float)smoothness;
    field.animationSpeed = (float)speed;
    return field;
}

+ (instancetype)springField
{
    return [[self alloc] initWithRevenantKind:RevenantFieldKindSpring];
}

+ (instancetype)electricField
{
    return [[self alloc] initWithRevenantKind:RevenantFieldKindElectric];
}

+ (instancetype)magneticField
{
    revenant_field_unbuilt(@"magneticField");
    return [[self alloc] initWithRevenantKind:RevenantFieldKindMagnetic];
}

+ (instancetype)customFieldWithEvaluationBlock:(SKFieldForceEvaluator)block
{
    SKFieldNode *field = [[self alloc] initWithRevenantKind:RevenantFieldKindCustom];
    field->_evaluator = [block copy];
    return field;
}

- (SKRegion *)region { return _region; }
- (void)setRegion:(SKRegion *)region { _region = region; }
- (float)strength { return _strength; }
- (void)setStrength:(float)strength { _strength = strength; }
- (float)falloff { return _falloff; }
- (void)setFalloff:(float)falloff { _falloff = falloff; }
- (float)minimumRadius { return _minimumRadius; }
- (void)setMinimumRadius:(float)radius { _minimumRadius = radius; }
- (BOOL)isEnabled { return _enabled; }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled; }
- (BOOL)isExclusive { return _exclusive; }
- (void)setExclusive:(BOOL)exclusive { _exclusive = exclusive; }
- (uint32_t)categoryBitMask { return _categoryBitMask; }
- (void)setCategoryBitMask:(uint32_t)mask { _categoryBitMask = mask; }
- (vector_float3)direction { return _direction; }
- (void)setDirection:(vector_float3)direction { _direction = direction; }
- (float)smoothness { return _smoothness; }
- (void)setSmoothness:(float)smoothness { _smoothness = smoothness; }
- (float)animationSpeed { return _animationSpeed; }
- (void)setAnimationSpeed:(float)speed { _animationSpeed = speed; }
- (SKTexture *)texture { return _texture; }
- (void)setTexture:(SKTexture *)texture { _texture = texture; }

@end

static CGFloat revenant_field_scale(SKFieldNode *field, CGFloat distance)
{
    CGFloat effective = MAX(distance, field.minimumRadius);
    return pow(REVENANT_SK_POINTS_PER_METRE / effective, field.falloff) * field.strength;
}

BOOL RevenantSKFieldReaches(SKFieldNode *field, CGPoint point)
{
    if (!field.enabled) {
        return NO;
    }
    return field.region == nil || [field.region containsPoint:point];
}

BOOL RevenantSKFieldActsOn(SKFieldNode *field, CGPoint point, uint32_t bodyFieldBitMask)
{
    return RevenantSKFieldReaches(field, point) && (field.categoryBitMask & bodyFieldBitMask) != 0;
}

BOOL RevenantSKFieldIsExclusive(SKFieldNode *field)
{
    return field.exclusive;
}

BOOL RevenantSKFieldIsVelocity(SKFieldNode *field)
{
    return [field revenantKind] == RevenantFieldKindVelocity && field.texture == nil;
}

CGVector RevenantSKFieldVelocity(SKFieldNode *field, CGPoint point)
{
    if (!RevenantSKFieldIsVelocity(field) || !RevenantSKFieldReaches(field, point)) {
        return CGVectorMake(0, 0);
    }
    return CGVectorMake(REVENANT_SK_POINTS_PER_METRE * field.direction.x, REVENANT_SK_POINTS_PER_METRE * field.direction.y);
}

CGVector RevenantSKFieldSample(SKFieldNode *field, CGPoint point)
{
    CGVector none = CGVectorMake(0, 0);
    if (!RevenantSKFieldReaches(field, point)) {
        return none;
    }
    RevenantFieldKind kind = [field revenantKind];
    if (kind == RevenantFieldKindCustom) {
        vector_float3 value = [field revenantEvaluator]((vector_float3){(float)point.x, (float)point.y, 0}, (vector_float3){0, 0, 0}, 0, 0, 0);
        return CGVectorMake(value.x, value.y);
    }
    CGFloat distance = hypot(point.x, point.y);
    CGFloat scale = revenant_field_scale(field, distance);
    CGFloat unitX = distance > 0 ? point.x / distance : 0;
    CGFloat unitY = distance > 0 ? point.y / distance : 0;
    switch (kind) {
        case RevenantFieldKindRadial:
        case RevenantFieldKindSpring:
            return CGVectorMake(-scale * unitX, -scale * unitY);
        case RevenantFieldKindLinear:
            return CGVectorMake(scale * field.direction.x, scale * field.direction.y);
        case RevenantFieldKindVortex:
            return CGVectorMake(-scale * unitY, scale * unitX);
        case RevenantFieldKindElectric:
            return CGVectorMake(scale * unitX, scale * unitY);
        default:
            return none;
    }
}

CGVector RevenantSKFieldForce(SKFieldNode *field, CGPoint point, CGVector velocity, CGFloat mass, CGFloat charge, NSTimeInterval deltaTime)
{
    CGVector none = CGVectorMake(0, 0);
    if (!RevenantSKFieldReaches(field, point)) {
        return none;
    }
    RevenantFieldKind kind = [field revenantKind];
    if (kind == RevenantFieldKindCustom) {
        vector_float3 value = [field revenantEvaluator]((vector_float3){(float)point.x, (float)point.y, 0}, (vector_float3){(float)velocity.dx, (float)velocity.dy, 0}, (float)mass, (float)charge, deltaTime);
        return CGVectorMake(REVENANT_SK_POINTS_PER_METRE * value.x, REVENANT_SK_POINTS_PER_METRE * value.y);
    }
    CGVector sample = RevenantSKFieldSample(field, point);
    switch (kind) {
        case RevenantFieldKindRadial:
        case RevenantFieldKindLinear:
        case RevenantFieldKindSpring:
        case RevenantFieldKindVortex:
            return CGVectorMake(REVENANT_SK_POINTS_PER_METRE * mass * sample.dx, REVENANT_SK_POINTS_PER_METRE * mass * sample.dy);
        case RevenantFieldKindElectric:
            return CGVectorMake(REVENANT_SK_POINTS_PER_METRE * charge * sample.dx, REVENANT_SK_POINTS_PER_METRE * charge * sample.dy);
        default:
            return none;
    }
}

@implementation SKPhysicsWorld (RevenantFields)

- (vector_float3)sampleFieldsAt:(vector_float3)position
{
    CGVector sum = RevenantSKSampleFields(self, CGPointMake(position.x, position.y));
    return (vector_float3){(float)sum.dx, (float)sum.dy, 0};
}

@end
