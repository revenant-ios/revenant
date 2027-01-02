#import "RevenantGK.h"
#import <math.h>
#import <stdlib.h>
#import <string.h>

@interface GKAgent (RevenantGKSteering)
- (NSInteger)revenant_dimension;
- (void)revenant_readPosition:(float *)p velocity:(float *)v;
- (void)revenant_writePosition:(const float *)p velocity:(const float *)v;
- (void)revenant_heading:(float *)heading;
- (void)revenant_pathPoint:(GKPath *)path index:(NSUInteger)index into:(float *)out;
- (void)revenant_alignTo:(const float *)v;
@end

static float RGKDot(const float *a, const float *b, NSInteger d)
{
    float sum = 0.0f;
    for (NSInteger i = 0; i < d; i++) {
        sum += a[i] * b[i];
    }
    return sum;
}

static float RGKLength(const float *a, NSInteger d)
{
    return sqrtf(RGKDot(a, a, d));
}

static void RGKSub(float *out, const float *a, const float *b, NSInteger d)
{
    for (NSInteger i = 0; i < d; i++) {
        out[i] = a[i] - b[i];
    }
}

static void RGKAddScaled(float *out, const float *a, float k, const float *b, NSInteger d)
{
    for (NSInteger i = 0; i < d; i++) {
        out[i] = a[i] + k * b[i];
    }
}

static BOOL RGKNormalize(float *out, const float *a, NSInteger d)
{
    float length = RGKLength(a, d);
    if (!(length > 0.0f)) {
        for (NSInteger i = 0; i < d; i++) {
            out[i] = 0.0f;
        }
        return NO;
    }
    for (NSInteger i = 0; i < d; i++) {
        out[i] = a[i] / length;
    }
    return YES;
}

static void RGKCross3(float *out, const float *a, const float *b)
{
    float x = a[1] * b[2] - a[2] * b[1];
    float y = a[2] * b[0] - a[0] * b[2];
    float z = a[0] * b[1] - a[1] * b[0];
    out[0] = x;
    out[1] = y;
    out[2] = z;
}

static BOOL RGKNeighbour(GKAgent *agent, NSInteger d, float *p, float *v)
{
    if (!agent || [agent revenant_dimension] != d) {
        return NO;
    }
    [agent revenant_readPosition:p velocity:v];
    return YES;
}

static BOOL RGKWithin(const float *p, const float *q, float maxDistance, const float *heading, float maxAngle, NSInteger d)
{
    float offset[3];
    RGKSub(offset, q, p, d);
    float distance = RGKLength(offset, d);
    if (!(distance > 0.0f) || distance > maxDistance) {
        return NO;
    }
    if (!heading || maxAngle >= (float)M_PI) {
        return YES;
    }
    float unit[3];
    if (!RGKNormalize(unit, offset, d)) {
        return NO;
    }
    float cosine = RGKDot(unit, heading, d);
    if (cosine > 1.0f) {
        cosine = 1.0f;
    }
    if (cosine < -1.0f) {
        cosine = -1.0f;
    }
    return acosf(cosine) <= maxAngle;
}

static void RGKNearestOnSegment(const float *p, const float *a, const float *b, NSInteger d, float *out)
{
    float ab[3], ap[3];
    RGKSub(ab, b, a, d);
    RGKSub(ap, p, a, d);
    float denominator = RGKDot(ab, ab, d);
    float t = denominator > 0.0f ? RGKDot(ap, ab, d) / denominator : 0.0f;
    if (t < 0.0f) {
        t = 0.0f;
    }
    if (t > 1.0f) {
        t = 1.0f;
    }
    RGKAddScaled(out, a, t, ab, d);
}

static void RGKSeekPoint(float *force, const float *p, const float *target, const float *v, float maxSpeed, NSInteger d)
{
    float offset[3], desired[3];
    RGKSub(offset, target, p, d);
    if (RGKNormalize(desired, offset, d)) {
        for (NSInteger i = 0; i < d; i++) {
            desired[i] *= maxSpeed;
        }
        RGKSub(force, desired, v, d);
    } else {
        for (NSInteger i = 0; i < d; i++) {
            force[i] = 0.0f;
        }
    }
}

static void RGKVelocityChange(float *force, const float *desiredVelocity, const float *v, NSInteger d)
{
    RGKSub(force, desiredVelocity, v, d);
}

static void RGKGoalForce(GKGoal *goal, GKAgent *agent, NSInteger d, const float *p, const float *v, float maxSpeed, float *force)
{
    for (NSInteger i = 0; i < d; i++) {
        force[i] = 0.0f;
    }
    float tp[3], tv[3], offset[3], desired[3];
    NSTimeInterval horizon = [goal revenant_maxPredictionTime];
    switch ([goal revenant_kind]) {
        case RevenantGKGoalSeek: {
            if (RGKNeighbour([goal revenant_agent], d, tp, tv)) {
                RGKSeekPoint(force, p, tp, v, maxSpeed, d);
            }
            break;
        }
        case RevenantGKGoalFlee: {
            if (RGKNeighbour([goal revenant_agent], d, tp, tv)) {
                RGKSub(offset, p, tp, d);
                if (RGKNormalize(desired, offset, d)) {
                    for (NSInteger i = 0; i < d; i++) {
                        desired[i] *= maxSpeed;
                    }
                    RGKVelocityChange(force, desired, v, d);
                }
            }
            break;
        }
        case RevenantGKGoalIntercept: {
            if (RGKNeighbour([goal revenant_agent], d, tp, tv)) {
                RGKSub(offset, tp, p, d);
                float time = maxSpeed > 0.0f ? RGKLength(offset, d) / maxSpeed : 0.0f;
                if (horizon >= 0.0 && time > horizon) {
                    time = (float)horizon;
                }
                float predicted[3];
                RGKAddScaled(predicted, tp, time, tv, d);
                RGKSeekPoint(force, p, predicted, v, maxSpeed, d);
            }
            break;
        }
        case RevenantGKGoalReachTargetSpeed: {
            if (RGKNormalize(desired, v, d)) {
                for (NSInteger i = 0; i < d; i++) {
                    desired[i] *= [goal revenant_value];
                }
                RGKVelocityChange(force, desired, v, d);
            }
            break;
        }
        case RevenantGKGoalWander: {
            float heading[3] = {0.0f, 0.0f, 0.0f};
            [agent revenant_heading:heading];
            float jitter = ((float)arc4random_uniform(2001) / 1000.0f - 1.0f) * 0.5f;
            float turned[3];
            if (d == 2) {
                float c = cosf(jitter), s = sinf(jitter);
                turned[0] = heading[0] * c - heading[1] * s;
                turned[1] = heading[0] * s + heading[1] * c;
                turned[2] = 0.0f;
            } else {
                float up[3] = {0.0f, 1.0f, 0.0f};
                float side[3];
                RGKCross3(side, heading, up);
                if (!RGKNormalize(side, side, 3)) {
                    side[0] = 1.0f; side[1] = 0.0f; side[2] = 0.0f;
                }
                float lift[3];
                RGKCross3(lift, side, heading);
                float c = cosf(jitter), s = sinf(jitter);
                for (NSInteger i = 0; i < 3; i++) {
                    turned[i] = heading[i] * c + lift[i] * s;
                }
            }
            for (NSInteger i = 0; i < d; i++) {
                desired[i] = turned[i] * [goal revenant_value];
            }
            RGKVelocityChange(force, desired, v, d);
            break;
        }
        case RevenantGKGoalAlign: {
            NSArray<GKAgent *> *agents = [goal revenant_agents];
            float sum[3] = {0.0f, 0.0f, 0.0f};
            NSInteger count = 0;
            float heading[3];
            [agent revenant_heading:heading];
            for (GKAgent *other in agents) {
                float op[3], ov[3];
                if (other != agent && RGKNeighbour(other, d, op, ov) &&
                    RGKWithin(p, op, [goal revenant_maxDistance], heading, [goal revenant_maxAngle], d)) {
                    RGKAddScaled(sum, sum, 1.0f, ov, d);
                    count++;
                }
            }
            if (count > 0) {
                for (NSInteger i = 0; i < d; i++) {
                    desired[i] = sum[i] / (float)count;
                }
                RGKVelocityChange(force, desired, v, d);
            }
            break;
        }
        case RevenantGKGoalCohere: {
            NSArray<GKAgent *> *agents = [goal revenant_agents];
            float sum[3] = {0.0f, 0.0f, 0.0f};
            NSInteger count = 0;
            float heading[3];
            [agent revenant_heading:heading];
            for (GKAgent *other in agents) {
                float op[3], ov[3];
                if (other != agent && RGKNeighbour(other, d, op, ov) &&
                    RGKWithin(p, op, [goal revenant_maxDistance], heading, [goal revenant_maxAngle], d)) {
                    RGKAddScaled(sum, sum, 1.0f, op, d);
                    count++;
                }
            }
            if (count > 0) {
                for (NSInteger i = 0; i < d; i++) {
                    sum[i] /= (float)count;
                }
                RGKSeekPoint(force, p, sum, v, maxSpeed, d);
            }
            break;
        }
        case RevenantGKGoalSeparate: {
            NSArray<GKAgent *> *agents = [goal revenant_agents];
            float sum[3] = {0.0f, 0.0f, 0.0f};
            float heading[3];
            [agent revenant_heading:heading];
            for (GKAgent *other in agents) {
                float op[3], ov[3];
                if (other != agent && RGKNeighbour(other, d, op, ov) &&
                    RGKWithin(p, op, [goal revenant_maxDistance], heading, [goal revenant_maxAngle], d)) {
                    RGKSub(offset, op, p, d);
                    float squared = RGKDot(offset, offset, d);
                    RGKAddScaled(sum, sum, -1.0f / squared, offset, d);
                }
            }
            if (RGKNormalize(desired, sum, d)) {
                for (NSInteger i = 0; i < d; i++) {
                    desired[i] *= maxSpeed;
                }
                RGKVelocityChange(force, desired, v, d);
            }
            break;
        }
        case RevenantGKGoalAvoidAgents: {
            float radius = [agent radius];
            for (GKAgent *other in [goal revenant_agents]) {
                float op[3], ov[3];
                if (other == agent || !RGKNeighbour(other, d, op, ov)) {
                    continue;
                }
                float relative[3], relativeVelocity[3], closest[3];
                RGKSub(relative, op, p, d);
                RGKSub(relativeVelocity, ov, v, d);
                float speedSquared = RGKDot(relativeVelocity, relativeVelocity, d);
                float time = 0.0f;
                if (speedSquared > 0.0f) {
                    time = -RGKDot(relative, relativeVelocity, d) / speedSquared;
                }
                if (time < 0.0f) {
                    time = 0.0f;
                }
                if (horizon >= 0.0 && time > horizon) {
                    time = (float)horizon;
                }
                RGKAddScaled(closest, relative, time, relativeVelocity, d);
                float distance = RGKLength(closest, d);
                float minimum = radius + [other radius];
                float away[3];
                if (distance < minimum && RGKNormalize(away, closest, d)) {
                    RGKAddScaled(force, force, -maxSpeed * (minimum - distance) / minimum, away, d);
                }
            }
            break;
        }
        case RevenantGKGoalAvoidObstacles: {
            float radius = [agent radius];
            float predicted[3];
            RGKAddScaled(predicted, p, (float)(horizon >= 0.0 ? horizon : 0.0), v, d);
            for (GKObstacle *obstacle in [goal revenant_obstacles]) {
                float push[3] = {0.0f, 0.0f, 0.0f};
                if ([obstacle isKindOfClass:[GKCircleObstacle class]] && d == 2) {
                    GKCircleObstacle *circle = (GKCircleObstacle *)obstacle;
                    float centre[3] = {circle.position.x, circle.position.y, 0.0f};
                    float diff[3];
                    RGKSub(diff, predicted, centre, d);
                    float distance = RGKLength(diff, d);
                    float limit = circle.radius + radius;
                    if (distance < limit && RGKNormalize(push, diff, d)) {
                        RGKAddScaled(force, force, maxSpeed * (limit - distance) / limit, push, d);
                    }
                } else if ([obstacle isKindOfClass:[GKSphereObstacle class]] && d == 3) {
                    GKSphereObstacle *sphere = (GKSphereObstacle *)obstacle;
                    float centre[3] = {sphere.position.x, sphere.position.y, sphere.position.z};
                    float diff[3];
                    RGKSub(diff, predicted, centre, d);
                    float distance = RGKLength(diff, d);
                    float limit = sphere.radius + radius;
                    if (distance < limit && RGKNormalize(push, diff, d)) {
                        RGKAddScaled(force, force, maxSpeed * (limit - distance) / limit, push, d);
                    }
                } else if ([obstacle isKindOfClass:[GKPolygonObstacle class]] && d == 2) {
                    GKPolygonObstacle *polygon = (GKPolygonObstacle *)obstacle;
                    NSUInteger count = polygon.vertexCount;
                    if (count < 2) {
                        continue;
                    }
                    float nearest[3] = {0.0f, 0.0f, 0.0f};
                    float best = INFINITY;
                    float centroid[3] = {0.0f, 0.0f, 0.0f};
                    BOOL inside = NO;
                    for (NSUInteger i = 0; i < count; i++) {
                        vector_float2 a2 = [polygon vertexAtIndex:i];
                        vector_float2 b2 = [polygon vertexAtIndex:(i + 1) % count];
                        float a[3] = {a2.x, a2.y, 0.0f}, b[3] = {b2.x, b2.y, 0.0f};
                        centroid[0] += a[0] / (float)count;
                        centroid[1] += a[1] / (float)count;
                        float q[3];
                        RGKNearestOnSegment(predicted, a, b, d, q);
                        float dq[3];
                        RGKSub(dq, predicted, q, d);
                        float distance = RGKLength(dq, d);
                        if (distance < best) {
                            best = distance;
                            nearest[0] = q[0];
                            nearest[1] = q[1];
                        }
                        if ((a[1] > predicted[1]) != (b[1] > predicted[1])) {
                            float crossing = a[0] + (predicted[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1]);
                            if (predicted[0] < crossing) {
                                inside = !inside;
                            }
                        }
                    }
                    if (inside) {
                        RGKSub(push, predicted, centroid, d);
                        if (RGKNormalize(push, push, d)) {
                            RGKAddScaled(force, force, maxSpeed, push, d);
                        }
                    } else if (best < radius) {
                        RGKSub(push, predicted, nearest, d);
                        float limit = radius;
                        if (RGKNormalize(push, push, d)) {
                            RGKAddScaled(force, force, maxSpeed * (limit - best) / limit, push, d);
                        }
                    }
                }
            }
            break;
        }
        case RevenantGKGoalFollowPath:
        case RevenantGKGoalStayOnPath: {
            GKPath *path = [goal revenant_path];
            NSUInteger count = path.numPoints;
            if (count < 2) {
                break;
            }
            float predicted[3];
            RGKAddScaled(predicted, p, (float)(horizon >= 0.0 ? horizon : 0.0), v, d);
            float nearest[3] = {0.0f, 0.0f, 0.0f};
            float best = INFINITY;
            NSUInteger segment = 0;
            NSUInteger segments = path.isCyclical ? count : count - 1;
            for (NSUInteger i = 0; i < segments; i++) {
                float a[3], b[3], q[3];
                [agent revenant_pathPoint:path index:i into:a];
                [agent revenant_pathPoint:path index:(i + 1) % count into:b];
                RGKNearestOnSegment(predicted, a, b, d, q);
                float dq[3];
                RGKSub(dq, predicted, q, d);
                float distance = RGKLength(dq, d);
                if (distance < best) {
                    best = distance;
                    segment = i;
                    for (NSInteger k = 0; k < d; k++) {
                        nearest[k] = q[k];
                    }
                }
            }
            if ([goal revenant_kind] == RevenantGKGoalStayOnPath) {
                if (best > path.radius) {
                    RGKSeekPoint(force, p, nearest, v, maxSpeed, d);
                }
            } else {
                BOOL forward = [goal revenant_forward];
                NSUInteger next = forward ? (segment + 1) % count : (segment + count - 1) % count;
                if (!path.isCyclical && ((forward && segment + 1 >= count) || (!forward && segment == 0))) {
                    next = segment;
                }
                float target[3];
                [agent revenant_pathPoint:path index:next into:target];
                RGKSeekPoint(force, p, target, v, maxSpeed, d);
            }
            break;
        }
        default:
            break;
    }
}

static void RGKCollectGoals(GKBehavior *behavior, float scale, NSMutableArray *goals, NSMutableArray *weights)
{
    if ([behavior isKindOfClass:[GKCompositeBehavior class]]) {
        GKCompositeBehavior *composite = (GKCompositeBehavior *)behavior;
        NSInteger count = composite.behaviorCount;
        for (NSInteger index = 0; index < count; index++) {
            GKBehavior *child = composite[(NSUInteger)index];
            RGKCollectGoals(child, scale * [composite weightForBehavior:child], goals, weights);
        }
    }
    for (GKGoal *goal in behavior) {
        [goals addObject:goal];
        [weights addObject:@(scale * [behavior weightForGoal:goal])];
    }
}

@implementation GKAgent {
    __weak id<GKAgentDelegate> _delegate;
    GKBehavior *_behavior;
    float _mass;
    float _radius;
    float _maxAcceleration;
    float _maxSpeed;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _mass = 1.0f;
        _radius = 0.5f;
        _maxAcceleration = 1.0f;
        _maxSpeed = 1.0f;
    }
    return self;
}

- (id<GKAgentDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<GKAgentDelegate>)delegate
{
    _delegate = delegate;
}

- (GKBehavior *)behavior
{
    return _behavior;
}

- (void)setBehavior:(GKBehavior *)behavior
{
    _behavior = behavior;
}

- (float)mass
{
    return _mass;
}

- (void)setMass:(float)mass
{
    _mass = mass;
}

- (float)radius
{
    return _radius;
}

- (void)setRadius:(float)radius
{
    _radius = radius;
}

- (float)maxAcceleration
{
    return _maxAcceleration;
}

- (void)setMaxAcceleration:(float)maxAcceleration
{
    _maxAcceleration = maxAcceleration;
}

- (float)maxSpeed
{
    return _maxSpeed;
}

- (void)setMaxSpeed:(float)maxSpeed
{
    _maxSpeed = maxSpeed;
}

- (float)speed
{
    float p[3] = {0.0f, 0.0f, 0.0f}, v[3] = {0.0f, 0.0f, 0.0f};
    [self revenant_readPosition:p velocity:v];
    return RGKLength(v, [self revenant_dimension]);
}

- (void)setSpeed:(float)speed
{
    NSInteger d = [self revenant_dimension];
    float p[3] = {0.0f, 0.0f, 0.0f}, v[3] = {0.0f, 0.0f, 0.0f}, heading[3] = {0.0f, 0.0f, 0.0f};
    [self revenant_readPosition:p velocity:v];
    [self revenant_heading:heading];
    for (NSInteger i = 0; i < d; i++) {
        v[i] = heading[i] * speed;
    }
    [self revenant_writePosition:p velocity:v];
}

- (NSInteger)revenant_dimension
{
    return 2;
}

- (void)revenant_readPosition:(float *)p velocity:(float *)v
{
}

- (void)revenant_writePosition:(const float *)p velocity:(const float *)v
{
}

- (void)revenant_heading:(float *)heading
{
}

- (void)revenant_pathPoint:(GKPath *)path index:(NSUInteger)index into:(float *)out
{
    if ([self revenant_dimension] == 3) {
        vector_float3 point = [path float3AtIndex:index];
        out[0] = point.x;
        out[1] = point.y;
        out[2] = point.z;
    } else {
        vector_float2 point = [path pointAtIndex:index];
        out[0] = point.x;
        out[1] = point.y;
        out[2] = 0.0f;
    }
}

- (void)revenant_alignTo:(const float *)v
{
}

- (void)updateWithDeltaTime:(NSTimeInterval)seconds
{
    id<GKAgentDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(agentWillUpdate:)]) {
        [delegate agentWillUpdate:self];
    }
    NSInteger d = [self revenant_dimension];
    float p[3] = {0.0f, 0.0f, 0.0f}, v[3] = {0.0f, 0.0f, 0.0f}, total[3] = {0.0f, 0.0f, 0.0f};
    [self revenant_readPosition:p velocity:v];
    NSMutableArray *goals = [NSMutableArray array];
    NSMutableArray *weights = [NSMutableArray array];
    RGKCollectGoals(_behavior, 1.0f, goals, weights);
    for (NSUInteger index = 0; index < [goals count]; index++) {
        float force[3];
        RGKGoalForce(goals[index], self, d, p, v, _maxSpeed, force);
        RGKAddScaled(total, total, [weights[index] floatValue], force, d);
    }
    float mass = _mass > 0.0f ? _mass : 1.0f;
    for (NSInteger i = 0; i < d; i++) {
        total[i] /= mass;
    }
    float accelerationLength = RGKLength(total, d);
    if (accelerationLength > _maxAcceleration && accelerationLength > 0.0f) {
        for (NSInteger i = 0; i < d; i++) {
            total[i] *= _maxAcceleration / accelerationLength;
        }
    }
    float dt = (float)seconds;
    RGKAddScaled(v, v, dt, total, d);
    float speed = RGKLength(v, d);
    if (speed > _maxSpeed && speed > 0.0f) {
        for (NSInteger i = 0; i < d; i++) {
            v[i] *= _maxSpeed / speed;
        }
    }
    RGKAddScaled(p, p, dt, v, d);
    [self revenant_writePosition:p velocity:v];
    [self revenant_alignTo:v];
    if ([delegate respondsToSelector:@selector(agentDidUpdate:)]) {
        [delegate agentDidUpdate:self];
    }
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeFloat:_mass forKey:@"RevenantGKMass"];
    [coder encodeFloat:_radius forKey:@"RevenantGKRadius"];
    [coder encodeFloat:_maxAcceleration forKey:@"RevenantGKMaxAcceleration"];
    [coder encodeFloat:_maxSpeed forKey:@"RevenantGKMaxSpeed"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [self init];
    if (self) {
        _mass = [coder decodeFloatForKey:@"RevenantGKMass"];
        _radius = [coder decodeFloatForKey:@"RevenantGKRadius"];
        _maxAcceleration = [coder decodeFloatForKey:@"RevenantGKMaxAcceleration"];
        _maxSpeed = [coder decodeFloatForKey:@"RevenantGKMaxSpeed"];
    }
    return self;
}

@end

@implementation GKAgent2D {
    vector_float2 _position;
    vector_float2 _velocity;
    float _rotation;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _rotation = (float)M_PI_2;
    }
    return self;
}

- (vector_float2)position
{
    return _position;
}

- (void)setPosition:(vector_float2)position
{
    _position = position;
}

- (vector_float2)velocity
{
    return _velocity;
}

- (float)rotation
{
    return _rotation;
}

- (void)setRotation:(float)rotation
{
    _rotation = rotation;
}

- (NSInteger)revenant_dimension
{
    return 2;
}

- (void)revenant_readPosition:(float *)p velocity:(float *)v
{
    p[0] = _position.x;
    p[1] = _position.y;
    p[2] = 0.0f;
    v[0] = _velocity.x;
    v[1] = _velocity.y;
    v[2] = 0.0f;
}

- (void)revenant_writePosition:(const float *)p velocity:(const float *)v
{
    _position = (vector_float2){p[0], p[1]};
    _velocity = (vector_float2){v[0], v[1]};
}

- (void)revenant_heading:(float *)heading
{
    heading[0] = cosf(_rotation);
    heading[1] = sinf(_rotation);
    heading[2] = 0.0f;
}

- (void)revenant_alignTo:(const float *)v
{
    if (v[0] != 0.0f || v[1] != 0.0f) {
        _rotation = atan2f(v[1], v[0]);
    }
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeFloat:_position.x forKey:@"RevenantGKPositionX"];
    [coder encodeFloat:_position.y forKey:@"RevenantGKPositionY"];
    [coder encodeFloat:_velocity.x forKey:@"RevenantGKVelocityX"];
    [coder encodeFloat:_velocity.y forKey:@"RevenantGKVelocityY"];
    [coder encodeFloat:_rotation forKey:@"RevenantGKRotation"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        _position = (vector_float2){[coder decodeFloatForKey:@"RevenantGKPositionX"], [coder decodeFloatForKey:@"RevenantGKPositionY"]};
        _velocity = (vector_float2){[coder decodeFloatForKey:@"RevenantGKVelocityX"], [coder decodeFloatForKey:@"RevenantGKVelocityY"]};
        _rotation = [coder decodeFloatForKey:@"RevenantGKRotation"];
    }
    return self;
}

@end

@implementation GKAgent3D {
    vector_float3 _position;
    vector_float3 _velocity;
    BOOL _rightHanded;
    matrix_float3x3 _rotation;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _rightHanded = YES;
        _rotation = (matrix_float3x3){{{0.0f, 0.0f, 1.0f}, {0.0f, 1.0f, 0.0f}, {1.0f, 0.0f, 0.0f}}};
    }
    return self;
}

- (vector_float3)position
{
    return _position;
}

- (void)setPosition:(vector_float3)position
{
    _position = position;
}

- (vector_float3)velocity
{
    return _velocity;
}

- (BOOL)rightHanded
{
    return _rightHanded;
}

- (void)setRightHanded:(BOOL)rightHanded
{
    _rightHanded = rightHanded;
}

- (matrix_float3x3)rotation
{
    return _rotation;
}

- (void)setRotation:(matrix_float3x3)rotation
{
    _rotation = rotation;
}

- (NSInteger)revenant_dimension
{
    return 3;
}

- (void)revenant_readPosition:(float *)p velocity:(float *)v
{
    p[0] = _position.x;
    p[1] = _position.y;
    p[2] = _position.z;
    v[0] = _velocity.x;
    v[1] = _velocity.y;
    v[2] = _velocity.z;
}

- (void)revenant_writePosition:(const float *)p velocity:(const float *)v
{
    _position = (vector_float3){p[0], p[1], p[2]};
    _velocity = (vector_float3){v[0], v[1], v[2]};
}

- (void)revenant_heading:(float *)heading
{
    heading[0] = _rotation.columns[0].x;
    heading[1] = _rotation.columns[0].y;
    heading[2] = _rotation.columns[0].z;
}

- (void)revenant_alignTo:(const float *)v
{
    float forward[3];
    if (!RGKNormalize(forward, v, 3)) {
        return;
    }
    float up[3] = {0.0f, 1.0f, 0.0f};
    float lean = RGKDot(up, forward, 3);
    float side[3];
    for (NSInteger i = 0; i < 3; i++) {
        side[i] = up[i] - lean * forward[i];
    }
    if (!RGKNormalize(side, side, 3)) {
        side[0] = 1.0f; side[1] = 0.0f; side[2] = 0.0f;
    }
    float lift[3];
    if (_rightHanded) {
        RGKCross3(lift, forward, side);
    } else {
        RGKCross3(lift, side, forward);
    }
    _rotation = (matrix_float3x3){{{forward[0], forward[1], forward[2]}, {side[0], side[1], side[2]}, {lift[0], lift[1], lift[2]}}};
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    NSData *position = [NSData dataWithBytes:&_position length:sizeof(_position)];
    NSData *velocity = [NSData dataWithBytes:&_velocity length:sizeof(_velocity)];
    NSData *rotation = [NSData dataWithBytes:&_rotation length:sizeof(_rotation)];
    [coder encodeObject:position forKey:@"RevenantGKPosition"];
    [coder encodeObject:velocity forKey:@"RevenantGKVelocity"];
    [coder encodeObject:rotation forKey:@"RevenantGKRotation"];
    [coder encodeBool:_rightHanded forKey:@"RevenantGKRightHanded"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) {
        NSData *position = [coder decodeObjectOfClass:[NSData class] forKey:@"RevenantGKPosition"];
        NSData *velocity = [coder decodeObjectOfClass:[NSData class] forKey:@"RevenantGKVelocity"];
        NSData *rotation = [coder decodeObjectOfClass:[NSData class] forKey:@"RevenantGKRotation"];
        if (position.length == sizeof(_position)) {
            memcpy(&_position, position.bytes, sizeof(_position));
        }
        if (velocity.length == sizeof(_velocity)) {
            memcpy(&_velocity, velocity.bytes, sizeof(_velocity));
        }
        if (rotation.length == sizeof(_rotation)) {
            memcpy(&_rotation, rotation.bytes, sizeof(_rotation));
        }
        _rightHanded = [coder decodeBoolForKey:@"RevenantGKRightHanded"];
    }
    return self;
}

@end
