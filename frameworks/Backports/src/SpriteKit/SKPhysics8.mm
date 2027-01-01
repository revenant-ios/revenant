#if defined(REVENANT_HOST_BUILD)
#define SKPhysicsBody RevenantSKPhysicsBody
#define SKPhysicsWorld RevenantSKPhysicsWorld
#define SKPhysicsContact RevenantSKPhysicsContact
#define SKPhysicsJoint RevenantSKPhysicsJoint
#define SKPhysicsJointPin RevenantSKPhysicsJointPin
#define SKPhysicsJointSpring RevenantSKPhysicsJointSpring
#define SKPhysicsJointFixed RevenantSKPhysicsJointFixed
#define SKPhysicsJointSliding RevenantSKPhysicsJointSliding
#define SKPhysicsJointLimit RevenantSKPhysicsJointLimit
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#if defined(REVENANT_HOST_BUILD)
#import <SpriteKit/SpriteKit.h>
#else
#import <SpriteKit/SKNode.h>
#import <SpriteKit/SKPhysicsBody.h>
#import <SpriteKit/SKPhysicsJoint.h>
#import <SpriteKit/SKPhysicsContact.h>
#endif
#import <Box2D/Box2D.h>
#import <QuartzCore/QuartzCore.h>
#import <algorithm>
#import <deque>
#import <vector>
#import "RevenantSKPhysics.h"
#import "RevenantSKOutline.h"
#import <vector>

#if !defined(REVENANT_HOST_BUILD)
@protocol SKPhysicsContactDelegate <NSObject>
@optional
- (void)didBeginContact:(SKPhysicsContact *)contact;
- (void)didEndContact:(SKPhysicsContact *)contact;
@end

@interface SKPhysicsWorld : NSObject
@property (nonatomic) CGVector gravity;
@property (nonatomic) CGFloat speed;
@property (nonatomic, weak) id<SKPhysicsContactDelegate> contactDelegate;
- (void)addJoint:(SKPhysicsJoint *)joint;
- (void)removeJoint:(SKPhysicsJoint *)joint;
- (void)removeAllJoints;
- (SKPhysicsBody *)bodyAtPoint:(CGPoint)point;
- (SKPhysicsBody *)bodyInRect:(CGRect)rect;
- (SKPhysicsBody *)bodyAlongRayStart:(CGPoint)start end:(CGPoint)end;
- (void)enumerateBodiesAtPoint:(CGPoint)point usingBlock:(void (^)(SKPhysicsBody *body, BOOL *stop))block;
- (void)enumerateBodiesInRect:(CGRect)rect usingBlock:(void (^)(SKPhysicsBody *body, BOOL *stop))block;
- (void)enumerateBodiesAlongRayStart:(CGPoint)start end:(CGPoint)end usingBlock:(void (^)(SKPhysicsBody *body, CGPoint point, CGVector normal, BOOL *stop))block;
@end
#endif

static const float32 REVENANT_SK_SUBSTEP = 1.0f / 120.0f;
static const double REVENANT_SK_SUBSTEPS_PER_FRAME = 2.0;
static const float32 REVENANT_SK_LINEAR_SLOP = 0.0045f;
static const float32 REVENANT_SK_POLYGON_RADIUS = 2.0f * REVENANT_SK_LINEAR_SLOP;
static const float32 REVENANT_SK_VELOCITY_THRESHOLD = 0.1f;
static const double REVENANT_SK_OUTLINE_TOLERANCE = 1.0;
static const double REVENANT_SK_MIN_PIECE_AREA = 0.01;
static const int32 REVENANT_SK_VELOCITY_ITERATIONS = 8;
static const int32 REVENANT_SK_POSITION_ITERATIONS = 3;

static inline b2Vec2 RevenantMetres(CGPoint point)
{
    return b2Vec2((float32)(point.x / REVENANT_SK_POINTS_PER_METRE), (float32)(point.y / REVENANT_SK_POINTS_PER_METRE));
}

static inline CGPoint RevenantPoints(b2Vec2 vector)
{
    return CGPointMake((CGFloat)vector.x * REVENANT_SK_POINTS_PER_METRE, (CGFloat)vector.y * REVENANT_SK_POINTS_PER_METRE);
}

static inline float32 RevenantMetresOf(CGFloat points)
{
    return (float32)(points / REVENANT_SK_POINTS_PER_METRE);
}

static float32 RevenantBox2DDamping(CGFloat damping)
{
    return (float32)(damping / (1 + damping * REVENANT_SK_SUBSTEP));
}

static NSValue *RevenantPointValue(CGPoint point)
{
    return [NSValue valueWithBytes:&point objCType:@encode(CGPoint)];
}

static CGPoint RevenantPointOfValue(NSValue *value)
{
    CGPoint point = CGPointZero;
    [value getValue:&point];
    return point;
}

static NSMutableArray *revenant_pending_fields(void)
{
    static NSMutableArray *pending = nil;
    if (!pending) {
        pending = [[NSMutableArray alloc] init];
    }
    return pending;
}

void RevenantSKRegisterField(SKFieldNode *field)
{
    if (![revenant_pending_fields() containsObject:field]) {
        [revenant_pending_fields() addObject:field];
    }
}

static NSMutableArray *revenant_pending_bodies(void)
{
    static NSMutableArray *pending = nil;
    if (!pending) {
        pending = [[NSMutableArray alloc] init];
    }
    return pending;
}

struct RevenantRecord;

struct RevenantFixtureInfo {
    RevenantRecord *record;
    __unsafe_unretained SKPhysicsBody *leaf;
    uint32_t category;
    uint32_t collision;
    uint32_t contactTest;
};

struct RevenantPendingForce {
    b2Vec2 force;
    b2Vec2 point;
    bool atPoint;
    float32 torque;
};

struct RevenantRecord {
    __unsafe_unretained SKPhysicsBody *body;
    __strong SKNode *node;
    b2Body *b2body;
    b2Joint *pin;
    std::deque<RevenantFixtureInfo> fixtures;
    std::vector<RevenantPendingForce> pending;
    bool queued;
    bool allowsRotation;
    CGPoint lastPosition;
    CGFloat lastRotation;

    RevenantRecord() : body(nil), node(nil), b2body(NULL), pin(NULL), queued(false), allowsRotation(true), lastPosition(CGPointZero), lastRotation(0) {}
};

struct RevenantEvent {
    RevenantFixtureInfo *a;
    RevenantFixtureInfo *b;
    b2Contact *contact;
    BOOL begin;
    CGPoint point;
    CGVector normal;
};

static bool revenant_responds(b2Fixture *fixture, b2Fixture *other)
{
    RevenantFixtureInfo *info = (RevenantFixtureInfo *)fixture->GetUserData();
    RevenantFixtureInfo *otherInfo = (RevenantFixtureInfo *)other->GetUserData();
    return fixture->GetBody()->GetType() == b2_dynamicBody && (info->collision & otherInfo->category);
}

static bool revenant_collides(b2Fixture *fixtureA, b2Fixture *fixtureB)
{
    return revenant_responds(fixtureA, fixtureB) || revenant_responds(fixtureB, fixtureA);
}

class RevenantContactFilter : public b2ContactFilter {
public:
    bool ShouldCollide(b2Fixture *fixtureA, b2Fixture *fixtureB) override
    {
        RevenantFixtureInfo *a = (RevenantFixtureInfo *)fixtureA->GetUserData();
        RevenantFixtureInfo *b = (RevenantFixtureInfo *)fixtureB->GetUserData();
        bool reports = (a->contactTest & b->category) || (b->contactTest & a->category);
        return revenant_collides(fixtureA, fixtureB) || reports;
    }
};

class RevenantContactListener : public b2ContactListener {
public:
    std::vector<RevenantEvent> *events;
    std::vector<std::pair<b2Contact *, float32> > *impulses;

    void BeginContact(b2Contact *contact) override
    {
        RevenantEvent event = {};
        event.a = (RevenantFixtureInfo *)contact->GetFixtureA()->GetUserData();
        event.b = (RevenantFixtureInfo *)contact->GetFixtureB()->GetUserData();
        event.contact = contact;
        event.begin = YES;
        b2WorldManifold manifold;
        contact->GetWorldManifold(&manifold);
        event.point = RevenantPoints(manifold.points[0]);
        event.normal = CGVectorMake(manifold.normal.x, manifold.normal.y);
        events->push_back(event);
    }

    void EndContact(b2Contact *contact) override
    {
        RevenantEvent event = {};
        event.a = (RevenantFixtureInfo *)contact->GetFixtureA()->GetUserData();
        event.b = (RevenantFixtureInfo *)contact->GetFixtureB()->GetUserData();
        event.contact = contact;
        event.begin = NO;
        events->push_back(event);
    }

    void PreSolve(b2Contact *contact, const b2Manifold *oldManifold) override
    {
        b2Fixture *fixtureA = contact->GetFixtureA();
        b2Fixture *fixtureB = contact->GetFixtureB();
        bool respondsA = revenant_responds(fixtureA, fixtureB);
        bool respondsB = revenant_responds(fixtureB, fixtureA);
        if (respondsA || respondsB) {
            contact->SetResponse(respondsA, respondsB);
        } else {
            contact->SetEnabled(false);
        }
    }

    void PostSolve(b2Contact *contact, const b2ContactImpulse *impulse) override
    {
        float32 total = 0;
        for (int32 index = 0; index < impulse->count; index++) {
            total += impulse->normalImpulses[index];
        }
        impulses->push_back(std::make_pair(contact, total));
    }
};

struct RevenantWorldState {
    b2World *world;
    RevenantContactFilter filter;
    RevenantContactListener listener;
    std::vector<RevenantRecord *> records;
    std::vector<RevenantRecord *> forced;
    std::vector<RevenantEvent> events;
    std::vector<std::pair<b2Contact *, float32> > impulses;
    b2Body *ground;

    explicit RevenantWorldState(b2Vec2 gravity) : world(new b2World(gravity)), ground(NULL)
    {
        listener.events = &events;
        listener.impulses = &impulses;
        world->SetLinearSlop(REVENANT_SK_LINEAR_SLOP);
        world->SetVelocityThreshold(REVENANT_SK_VELOCITY_THRESHOLD);
        world->SetContactFilter(&filter);
        world->SetContactListener(&listener);
    }
};

struct RevenantRayHit {
    float32 fraction;
    b2Fixture *fixture;
    b2Vec2 point;
    b2Vec2 normal;
};

class RevenantRayCollector : public b2RayCastCallback {
public:
    std::vector<RevenantRayHit> hits;
    bool closestOnly;

    float32 ReportFixture(b2Fixture *fixture, const b2Vec2 &point, const b2Vec2 &normal, float32 fraction) override
    {
        RevenantRayHit hit = {fraction, fixture, point, normal};
        hits.push_back(hit);
        return closestOnly ? fraction : 1.0f;
    }
};

@interface SKPhysicsBody ()
- (RevenantRecord *)revenantRecordInWorld:(SKPhysicsWorld *)world;
- (b2Body *)revenantBodyInWorld:(SKPhysicsWorld *)world;
- (void)revenantAttachedTo:(SKPhysicsWorld *)world record:(RevenantRecord *)record;
- (void)revenantForget;
- (SKNode *)revenantNode;
- (void)revenantSetNode:(SKNode *)node;
- (void)revenantBuildFixtures:(b2Body *)b2body record:(RevenantRecord *)record;
- (void)revenantRefreshFixtures;
- (CGFloat)revenantNaturalMass;
- (BOOL)revenantHasMassOverride;
- (void)revenantPushVelocityToBody;
- (void)revenantReattach;
- (void)revenantReattachAfterLeaving;
- (void)revenantApplyMassOverride;
- (void)revenantBuildFixtures:(b2Body *)b2body record:(RevenantRecord *)record;
- (void)revenantQueue:(RevenantPendingForce)force;
- (BOOL)revenantMovable;
+ (instancetype)revenantPolygonWithPoints:(NSArray *)points;
@end

@interface SKPhysicsJoint ()
- (void)revenantAttachedTo:(SKPhysicsWorld *)world;
- (void)revenantChanged;
- (b2Joint *)revenantJoint;
- (void)revenantSetJoint:(b2Joint *)joint;
- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB;
@end

@interface SKPhysicsContact ()
- (void)revenantSetBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB point:(CGPoint)point normal:(CGVector)normal impulse:(CGFloat)impulse;
@end

@interface SKPhysicsWorld ()
- (RevenantWorldState *)revenantState;
- (void)revenantAttach:(SKPhysicsBody *)body node:(SKNode *)node;
- (void)revenantDetach:(SKPhysicsBody *)body;
- (void)revenantJointChanged:(SKPhysicsJoint *)joint;
- (void)revenantBodyDetached:(SKPhysicsBody *)body;
- (void)revenantStepWithScene:(SKScene *)scene;
- (void)revenantUpdateFieldsWithScene:(SKScene *)scene;
- (void)revenantApplyFieldsToRecords;
- (CGVector)revenantSampleFieldsAt:(CGPoint)point;
- (void)revenantResolveRayFrom:(CGPoint)start to:(CGPoint)end collector:(RevenantRayCollector *)collector;
- (void)revenantQueueForce:(RevenantRecord *)record;
- (SKPhysicsBody *)revenantRootBodyOf:(b2Fixture *)fixture;
- (NSArray *)revenantJointsOf:(SKPhysicsBody *)body;
- (NSArray *)revenantContactedBodiesOf:(SKPhysicsBody *)body;
@end

static void revenant_dispatch_contacts(RevenantWorldState *state, id<SKPhysicsContactDelegate> delegate)
{
    std::vector<RevenantEvent> events;
    events.swap(state->events);
    for (RevenantEvent &event : events) {
        SKPhysicsBody *bodyA = event.a->record->body;
        SKPhysicsBody *bodyB = event.b->record->body;
        if (!((event.a->contactTest & event.b->category) || (event.b->contactTest & event.a->category))) {
            continue;
        }
        if (!delegate) {
            continue;
        }
        CGFloat impulse = 0;
        for (auto &entry : state->impulses) {
            if (entry.first == event.contact) {
                impulse = (CGFloat)entry.second * REVENANT_SK_POINTS_PER_METRE;
                break;
            }
        }
        SKPhysicsContact *contact = [[SKPhysicsContact alloc] init];
        [contact revenantSetBodyA:bodyA bodyB:bodyB point:event.point normal:event.normal impulse:impulse];
        if (event.begin && [delegate respondsToSelector:@selector(didBeginContact:)]) {
            [delegate didBeginContact:contact];
        } else if (!event.begin && [delegate respondsToSelector:@selector(didEndContact:)]) {
            [delegate didEndContact:contact];
        }
    }
    state->impulses.clear();
}

@implementation SKPhysicsWorld {
    RevenantWorldState *_state;
    NSMutableArray *_joints;
    NSMutableArray *_fields;
    __weak id<SKPhysicsContactDelegate> _contactDelegate;
    CGVector _gravity;
    CGFloat _speed;
    double _substepRemainder;
    BOOL _jointsPending;
    BOOL _fieldsSynced;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _gravity = CGVectorMake(0, -9.8);
        _speed = 1;
        _substepRemainder = 0;
        _fieldsSynced = NO;
        _state = new RevenantWorldState(b2Vec2(0, -9.8f));
        _joints = [[NSMutableArray alloc] init];
        _fields = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    for (RevenantRecord *record : _state->records) {
        [record->body revenantForget];
        delete record;
    }
    for (SKPhysicsJoint *joint in _joints) {
        [joint revenantSetJoint:NULL];
    }
    delete _state->world;
    delete _state;
}

- (RevenantWorldState *)revenantState { return _state; }

- (CGVector)gravity { return _gravity; }

- (void)setGravity:(CGVector)gravity
{
    _gravity = gravity;
    _state->world->SetGravity(b2Vec2((float32)gravity.dx, (float32)gravity.dy));
}

- (CGFloat)speed { return _speed; }
- (void)setSpeed:(CGFloat)speed { _speed = speed; }

- (id<SKPhysicsContactDelegate>)contactDelegate { return _contactDelegate; }
- (void)setContactDelegate:(id<SKPhysicsContactDelegate>)delegate { _contactDelegate = delegate; }

- (void)addJoint:(SKPhysicsJoint *)joint
{
    [joint revenantAttachedTo:self];
    [_joints addObject:joint];
    _jointsPending = YES;
}

- (void)removeJoint:(SKPhysicsJoint *)joint
{
    if ([joint revenantJoint]) {
        _state->world->DestroyJoint([joint revenantJoint]);
        [joint revenantSetJoint:NULL];
    }
    [joint revenantAttachedTo:nil];
    [_joints removeObjectIdenticalTo:joint];
}

- (void)removeAllJoints
{
    for (SKPhysicsJoint *joint in [_joints copy]) {
        [self removeJoint:joint];
    }
}

- (void)revenantJointChanged:(SKPhysicsJoint *)joint
{
    if ([joint revenantJoint]) {
        _state->world->DestroyJoint([joint revenantJoint]);
        [joint revenantSetJoint:NULL];
    }
    _jointsPending = YES;
}

- (void)revenantBodyDetached:(SKPhysicsBody *)body
{
    for (SKPhysicsJoint *joint in _joints) {
        if (joint.bodyA == body || joint.bodyB == body) {
            [joint revenantSetJoint:NULL];
            _jointsPending = YES;
        }
    }
}

- (void)revenantAttach:(SKPhysicsBody *)body node:(SKNode *)node
{
    RevenantRecord *record = new RevenantRecord();
    record->body = body;
    record->node = node;
    record->allowsRotation = body.allowsRotation;
    record->lastPosition = node.position;
    record->lastRotation = node.zRotation;
    _state->records.push_back(record);

    b2BodyDef def;
    def.type = [body revenantMovable] ? b2_dynamicBody : b2_staticBody;
    def.position = RevenantMetres(node.position);
    def.angle = (float32)node.zRotation;
    def.linearDamping = RevenantBox2DDamping(body.linearDamping);
    def.angularDamping = RevenantBox2DDamping(body.angularDamping);
    def.bullet = body.usesPreciseCollisionDetection;
    def.fixedRotation = !body.allowsRotation;
    def.gravityScale = body.affectedByGravity ? 1.0f : 0.0f;
    def.userData = record;
    b2Body *b2body = _state->world->CreateBody(&def);
    record->b2body = b2body;
    [body revenantAttachedTo:self record:record];
    [body revenantBuildFixtures:b2body record:record];
    if (body.pinned) {
        if (!_state->ground) {
            b2BodyDef groundDef;
            _state->ground = _state->world->CreateBody(&groundDef);
        }
        b2RevoluteJointDef pin;
        pin.Initialize(_state->ground, b2body, b2body->GetPosition());
        record->pin = _state->world->CreateJoint(&pin);
    }
    [body revenantPushVelocityToBody];
    _jointsPending = YES;
}

- (void)revenantDetach:(SKPhysicsBody *)body
{
    RevenantRecord *record = [body revenantRecordInWorld:self];
    if (!record) {
        return;
    }
    [body revenantForget];
    auto found = std::find(_state->records.begin(), _state->records.end(), record);
    if (found != _state->records.end()) {
        _state->records.erase(found);
    }
    if (record->b2body) {
        _state->world->DestroyBody(record->b2body);
        record->b2body = NULL;
    }
    [self revenantBodyDetached:body];
    delete record;
}

- (NSArray *)revenantJointsOf:(SKPhysicsBody *)body
{
    NSMutableArray *found = [[NSMutableArray alloc] init];
    for (SKPhysicsJoint *joint in _joints) {
        if (joint.bodyA == body || joint.bodyB == body) {
            [found addObject:joint];
        }
    }
    return found;
}

- (NSArray *)revenantContactedBodiesOf:(SKPhysicsBody *)body
{
    NSMutableArray *found = [[NSMutableArray alloc] init];
    b2Body *own = [body revenantBodyInWorld:self];
    if (!own) {
        return found;
    }
    for (b2ContactEdge *edge = own->GetContactList(); edge; edge = edge->next) {
        b2Contact *contact = edge->contact;
        if (!contact->IsTouching()) {
            continue;
        }
        b2Body *other = edge->other;
        RevenantRecord *record = (RevenantRecord *)other->GetUserData();
        if (record && ![found containsObject:record->body]) {
            [found addObject:record->body];
        }
    }
    return found;
}

- (void)revenantQueueForce:(RevenantRecord *)record
{
    _state->forced.push_back(record);
}

- (void)revenantUpdateFieldsWithScene:(SKScene *)scene
{
    NSMutableArray *pending = revenant_pending_fields();
    for (NSUInteger index = 0; index < pending.count;) {
        SKFieldNode *field = pending[index];
        if (RevenantSKNodeScene((SKNode *)field) == scene) {
            if (![_fields containsObject:field]) {
                [_fields addObject:field];
            }
            [pending removeObjectAtIndex:index];
        } else {
            index++;
        }
    }
    for (NSUInteger index = 0; index < _fields.count;) {
        SKFieldNode *field = _fields[index];
        if (RevenantSKNodeScene((SKNode *)field) != scene) {
            [_fields removeObjectAtIndex:index];
        } else {
            index++;
        }
    }
    if (!_fieldsSynced && !_state->records.empty()) {
        _fieldsSynced = YES;
    }
    if (_fieldsSynced) {
        for (SKFieldNode *field in _fields) {
            RevenantSKFieldSnapshot(field);
        }
    }
}

- (CGVector)revenantSampleFieldsAt:(CGPoint)point
{
    BOOL exclusive = NO;
    for (SKFieldNode *field in _fields) {
        if (RevenantSKFieldReaches(field, point) && RevenantSKFieldIsExclusive(field)) {
            exclusive = YES;
            break;
        }
    }
    CGVector sum = CGVectorMake(0, 0);
    for (SKFieldNode *field in _fields) {
        if (!RevenantSKFieldReaches(field, point) || (exclusive && !RevenantSKFieldIsExclusive(field))) {
            continue;
        }
        CGVector sample = RevenantSKFieldSample(field, point);
        sum.dx += sample.dx;
        sum.dy += sample.dy;
    }
    return sum;
}

- (void)revenantApplyFieldsToRecords
{
    if (_fields.count == 0) {
        return;
    }
    for (RevenantRecord *record : _state->records) {
        b2Body *b2body = record->b2body;
        if (!b2body || b2body->GetType() != b2_dynamicBody) {
            continue;
        }
        __unsafe_unretained SKPhysicsBody *body = record->body;
        CGPoint position = RevenantPoints(b2body->GetPosition());
        uint32_t mask = body.fieldBitMask;
        CGFloat mass = body.mass;
        CGFloat charge = body.charge;
        b2Vec2 metres = b2body->GetLinearVelocity();
        CGPoint pointsPerSecond = RevenantPoints(metres);
        CGVector velocity = CGVectorMake(pointsPerSecond.x, pointsPerSecond.y);
        BOOL exclusive = NO;
        for (SKFieldNode *field in _fields) {
            if (RevenantSKFieldActsOn(field, position, mask) && RevenantSKFieldIsExclusive(field)) {
                exclusive = YES;
                break;
            }
        }
        CGVector total = CGVectorMake(0, 0);
        CGVector carried = CGVectorMake(0, 0);
        CGVector magnetic = CGVectorMake(0, 0);
        BOOL setsVelocity = NO;
        for (SKFieldNode *field in _fields) {
            if (!RevenantSKFieldActsOn(field, position, mask) || (exclusive && !RevenantSKFieldIsExclusive(field))) {
                continue;
            }
            if (RevenantSKFieldIsVelocity(field)) {
                CGVector drift = RevenantSKFieldVelocity(field, position);
                carried.dx += drift.dx;
                carried.dy += drift.dy;
                setsVelocity = YES;
                continue;
            }
            CGVector force = RevenantSKFieldForce(field, position, velocity, mass, charge, REVENANT_SK_SUBSTEP);
            total.dx += force.dx;
            total.dy += force.dy;
            CGVector lorentz = RevenantSKFieldMagnetic(field, position, CGVectorMake(metres.x, metres.y), charge);
            magnetic.dx += lorentz.dx;
            magnetic.dy += lorentz.dy;
        }
        if (setsVelocity) {
            b2body->SetLinearVelocity(RevenantMetres(CGPointMake(carried.dx, carried.dy)));
        }
        b2Vec2 force = RevenantMetres(CGPointMake(total.dx, total.dy));
        force += b2Vec2((float32)magnetic.dx, (float32)magnetic.dy);
        if (force.x != 0 || force.y != 0) {
            b2body->ApplyForce(force, b2body->GetWorldCenter());
        }
    }
}

- (void)revenantStepWithScene:(SKScene *)scene
{
    NSMutableArray *pending = revenant_pending_bodies();
    for (NSUInteger index = 0; index < pending.count;) {
        SKPhysicsBody *body = pending[index];
        SKNode *node = [body revenantNode];
        if (!node) {
            [pending removeObjectAtIndex:index];
        } else if (RevenantSKNodeScene(node) == scene) {
            if (![body revenantRecordInWorld:self]) {
                [self revenantAttach:body node:node];
            }
            [pending removeObjectAtIndex:index];
        } else {
            index++;
        }
    }

    [self revenantUpdateFieldsWithScene:scene];
    if (_state->records.empty()) {
        return;
    }

    for (RevenantRecord *record : _state->records) {
        b2Body *b2body = record->b2body;
        if (!b2body || b2body->GetType() != b2_dynamicBody) {
            continue;
        }
        __unsafe_unretained SKNode *node = record->node;
        CGPoint position = node.position;
        CGFloat rotation = node.zRotation;
        if (position.x != record->lastPosition.x || position.y != record->lastPosition.y || rotation != record->lastRotation) {
            b2body->SetTransform(RevenantMetres(position), (float32)rotation);
            record->lastPosition = position;
            record->lastRotation = rotation;
        }
        b2body->SetAwake(true);
    }

    if (_jointsPending) {
        for (SKPhysicsJoint *joint in _joints) {
            if ([joint revenantJoint]) {
                continue;
            }
            SKPhysicsBody *bodyA = joint.bodyA;
            SKPhysicsBody *bodyB = joint.bodyB;
            b2Body *a = [bodyA revenantBodyInWorld:self];
            b2Body *b = [bodyB revenantBodyInWorld:self];
            if (a && b) {
                [joint revenantSetJoint:[joint revenantCreateWithBodyA:a bodyB:b]];
            }
        }
        _jointsPending = NO;
    }

    _substepRemainder += (_speed > 0 ? _speed : 0) * REVENANT_SK_SUBSTEPS_PER_FRAME;
    int32 substeps = (int32)floor(_substepRemainder + 1e-9);
    _substepRemainder -= substeps;
    for (int32 substep = 0; substep < substeps; substep++) {
        for (RevenantRecord *record : _state->forced) {
            for (const RevenantPendingForce &force : record->pending) {
                if (force.torque != 0) {
                    record->b2body->ApplyTorque(force.torque);
                }
                if (force.atPoint) {
                    record->b2body->ApplyForce(force.force, force.point);
                } else if (force.force.x != 0 || force.force.y != 0) {
                    record->b2body->ApplyForce(force.force, record->b2body->GetWorldCenter());
                }
            }
        }
        [self revenantApplyFieldsToRecords];
        _state->world->Step(REVENANT_SK_SUBSTEP, REVENANT_SK_VELOCITY_ITERATIONS, REVENANT_SK_POSITION_ITERATIONS);
    }
    for (RevenantRecord *record : _state->forced) {
        record->pending.clear();
        record->queued = false;
    }
    _state->forced.clear();

    for (RevenantRecord *record : _state->records) {
        b2Body *b2body = record->b2body;
        if (!b2body || b2body->GetType() != b2_dynamicBody) {
            continue;
        }
        __unsafe_unretained SKNode *node = record->node;
        CGPoint position = RevenantPoints(b2body->GetPosition());
        if (position.x != record->lastPosition.x || position.y != record->lastPosition.y) {
            node.position = position;
            record->lastPosition = position;
        }
        if (record->allowsRotation) {
            CGFloat rotation = b2body->GetAngle();
            if (rotation != record->lastRotation) {
                node.zRotation = rotation;
                record->lastRotation = rotation;
            }
        }
    }

    revenant_dispatch_contacts(_state, _contactDelegate);
}

- (void)revenantResolveRayFrom:(CGPoint)start to:(CGPoint)end collector:(RevenantRayCollector *)collector
{
    _state->world->RayCast(collector, RevenantMetres(start), RevenantMetres(end));
}

- (SKPhysicsBody *)revenantRootBodyOf:(b2Fixture *)fixture
{
    RevenantFixtureInfo *info = (RevenantFixtureInfo *)fixture->GetUserData();
    return info->record->body;
}

- (void)enumerateBodiesAtPoint:(CGPoint)point usingBlock:(void (^)(SKPhysicsBody *body, BOOL *stop))block
{
    b2Vec2 metres = RevenantMetres(point);
    NSMutableArray *found = [[NSMutableArray alloc] init];
    for (RevenantRecord *record : _state->records) {
        if (!record->b2body) {
            continue;
        }
        for (b2Fixture *fixture = record->b2body->GetFixtureList(); fixture; fixture = fixture->GetNext()) {
            if (fixture->TestPoint(metres)) {
                [found addObject:record->body];
                break;
            }
        }
    }
    BOOL stop = NO;
    for (SKPhysicsBody *body in found) {
        block(body, &stop);
        if (stop) {
            break;
        }
    }
}

- (SKPhysicsBody *)bodyAtPoint:(CGPoint)point
{
    __block SKPhysicsBody *result = nil;
    [self enumerateBodiesAtPoint:point usingBlock:^(SKPhysicsBody *body, BOOL *stop) {
        result = body;
        *stop = YES;
    }];
    return result;
}

- (void)enumerateBodiesInRect:(CGRect)rect usingBlock:(void (^)(SKPhysicsBody *body, BOOL *stop))block
{
    b2PolygonShape region;
    b2Vec2 center = RevenantMetres(CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect)));
    region.SetAsBox(RevenantMetresOf(CGRectGetWidth(rect) / 2), RevenantMetresOf(CGRectGetHeight(rect) / 2), center, 0);
    b2Transform identity;
    identity.SetIdentity();
    b2AABB regionBox;
    regionBox.lowerBound = center - b2Vec2(RevenantMetresOf(CGRectGetWidth(rect) / 2), RevenantMetresOf(CGRectGetHeight(rect) / 2));
    regionBox.upperBound = center + b2Vec2(RevenantMetresOf(CGRectGetWidth(rect) / 2), RevenantMetresOf(CGRectGetHeight(rect) / 2));
    NSMutableArray *found = [[NSMutableArray alloc] init];
    for (RevenantRecord *record : _state->records) {
        if (!record->b2body) {
            continue;
        }
        for (b2Fixture *fixture = record->b2body->GetFixtureList(); fixture; fixture = fixture->GetNext()) {
            b2AABB box = fixture->GetAABB(0);
            if (!b2TestOverlap(box, regionBox)) {
                continue;
            }
            if (b2TestOverlap(fixture->GetShape(), 0, &region, 0, record->b2body->GetTransform(), identity)) {
                [found addObject:record->body];
                break;
            }
        }
    }
    BOOL stop = NO;
    for (SKPhysicsBody *body in found) {
        block(body, &stop);
        if (stop) {
            break;
        }
    }
}

- (SKPhysicsBody *)bodyInRect:(CGRect)rect
{
    __block SKPhysicsBody *result = nil;
    [self enumerateBodiesInRect:rect usingBlock:^(SKPhysicsBody *body, BOOL *stop) {
        result = body;
        *stop = YES;
    }];
    return result;
}

- (void)enumerateBodiesAlongRayStart:(CGPoint)start end:(CGPoint)end usingBlock:(void (^)(SKPhysicsBody *body, CGPoint point, CGVector normal, BOOL *stop))block
{
    RevenantRayCollector collector;
    collector.closestOnly = false;
    [self revenantResolveRayFrom:start to:end collector:&collector];
    std::stable_sort(collector.hits.begin(), collector.hits.end(), [](const RevenantRayHit &a, const RevenantRayHit &b) {
        return a.fraction < b.fraction;
    });
    BOOL stop = NO;
    NSMutableArray *reported = [[NSMutableArray alloc] init];
    for (const RevenantRayHit &hit : collector.hits) {
        SKPhysicsBody *body = [self revenantRootBodyOf:hit.fixture];
        if ([reported containsObject:body]) {
            continue;
        }
        [reported addObject:body];
        block(body, RevenantPoints(hit.point), CGVectorMake(hit.normal.x * REVENANT_SK_POINTS_PER_METRE, hit.normal.y * REVENANT_SK_POINTS_PER_METRE), &stop);
        if (stop) {
            break;
        }
    }
}

- (SKPhysicsBody *)bodyAlongRayStart:(CGPoint)start end:(CGPoint)end
{
    RevenantRayCollector collector;
    collector.closestOnly = true;
    [self revenantResolveRayFrom:start to:end collector:&collector];
    if (collector.hits.empty()) {
        return nil;
    }
    auto closest = std::min_element(collector.hits.begin(), collector.hits.end(), [](const RevenantRayHit &a, const RevenantRayHit &b) {
        return a.fraction < b.fraction;
    });
    return [self revenantRootBodyOf:closest->fixture];
}

@end

CGVector RevenantSKSampleFields(SKPhysicsWorld *world, CGPoint point)
{
    return [world revenantSampleFieldsAt:point];
}

@implementation SKPhysicsContact {
    SKPhysicsBody *_bodyA;
    SKPhysicsBody *_bodyB;
    CGPoint _contactPoint;
    CGVector _contactNormal;
    CGFloat _collisionImpulse;
}

- (void)revenantSetBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB point:(CGPoint)point normal:(CGVector)normal impulse:(CGFloat)impulse
{
    _bodyA = bodyA;
    _bodyB = bodyB;
    _contactPoint = point;
    _contactNormal = normal;
    _collisionImpulse = impulse;
}

- (SKPhysicsBody *)bodyA { return _bodyA; }
- (SKPhysicsBody *)bodyB { return _bodyB; }
- (CGPoint)contactPoint { return _contactPoint; }
- (CGVector)contactNormal { return _contactNormal; }
- (CGFloat)collisionImpulse { return _collisionImpulse; }

@end

enum {
    RevenantShapeCircle = 1,
    RevenantShapeRectangle,
    RevenantShapePolygon,
    RevenantShapeEdge,
    RevenantShapeEdgeLoop,
    RevenantShapeEdgeChain,
    RevenantShapeCompound,
};

@implementation SKPhysicsBody {
    NSUInteger _shapeKind;
    CGFloat _radius;
    CGSize _size;
    CGPoint _center;
    NSArray *_points;
    NSArray *_children;
    BOOL _dynamic;
    BOOL _allowsRotation;
    BOOL _affectedByGravity;
    BOOL _pinned;
    BOOL _precise;
    BOOL _massOverridden;
    CGFloat _friction;
    CGFloat _restitution;
    CGFloat _linearDamping;
    CGFloat _angularDamping;
    CGFloat _density;
    CGFloat _mass;
    CGFloat _charge;
    uint32_t _categoryBitMask;
    uint32_t _collisionBitMask;
    uint32_t _contactTestBitMask;
    uint32_t _fieldBitMask;
    CGVector _velocity;
    CGFloat _angularVelocity;
    __weak SKNode *_node;
    __unsafe_unretained SKPhysicsWorld *_world;
    RevenantRecord *_record;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _dynamic = YES;
        _allowsRotation = YES;
        _affectedByGravity = YES;
        _friction = 0.2;
        _restitution = 0.2;
        _linearDamping = 0.1;
        _angularDamping = 0.1;
        _density = 1;
        _charge = 0;
        _categoryBitMask = 0xFFFFFFFF;
        _collisionBitMask = 0xFFFFFFFF;
        _contactTestBitMask = 0;
        _fieldBitMask = 0xFFFFFFFF;
    }
    return self;
}

- (void)dealloc
{
    if (_world) {
        [_world revenantDetach:self];
    }
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (id)copyWithZone:(NSZone *)zone
{
    SKPhysicsBody *copy = [[[self class] allocWithZone:zone] init];
    copy->_shapeKind = _shapeKind;
    copy->_radius = _radius;
    copy->_size = _size;
    copy->_center = _center;
    copy->_points = [_points copy];
    if (_children) {
        NSMutableArray *children = [[NSMutableArray alloc] init];
        for (SKPhysicsBody *child in _children) {
            [children addObject:[child copy]];
        }
        copy->_children = children;
    }
    copy->_dynamic = _dynamic;
    copy->_allowsRotation = _allowsRotation;
    copy->_affectedByGravity = _affectedByGravity;
    copy->_pinned = _pinned;
    copy->_precise = _precise;
    copy->_massOverridden = _massOverridden;
    copy->_friction = _friction;
    copy->_restitution = _restitution;
    copy->_linearDamping = _linearDamping;
    copy->_angularDamping = _angularDamping;
    copy->_density = _density;
    copy->_mass = _mass;
    copy->_charge = _charge;
    copy->_categoryBitMask = _categoryBitMask;
    copy->_collisionBitMask = _collisionBitMask;
    copy->_contactTestBitMask = _contactTestBitMask;
    copy->_fieldBitMask = _fieldBitMask;
    copy->_velocity = _velocity;
    copy->_angularVelocity = _angularVelocity;
    return copy;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:(NSInteger)_shapeKind forKey:@"shapeKind"];
    [coder encodeDouble:_radius forKey:@"radius"];
    [coder encodeObject:[NSValue valueWithBytes:&_size objCType:@encode(CGSize)] forKey:@"size"];
    [coder encodeObject:RevenantPointValue(_center) forKey:@"center"];
    [coder encodeObject:_points forKey:@"points"];
    [coder encodeObject:_children forKey:@"children"];
    [coder encodeBool:_dynamic forKey:@"dynamic"];
    [coder encodeBool:_allowsRotation forKey:@"allowsRotation"];
    [coder encodeBool:_affectedByGravity forKey:@"affectedByGravity"];
    [coder encodeBool:_pinned forKey:@"pinned"];
    [coder encodeBool:_precise forKey:@"usesPreciseCollisionDetection"];
    [coder encodeBool:_massOverridden forKey:@"massOverridden"];
    [coder encodeDouble:_friction forKey:@"friction"];
    [coder encodeDouble:_restitution forKey:@"restitution"];
    [coder encodeDouble:_linearDamping forKey:@"linearDamping"];
    [coder encodeDouble:_angularDamping forKey:@"angularDamping"];
    [coder encodeDouble:_density forKey:@"density"];
    [coder encodeDouble:_mass forKey:@"mass"];
    [coder encodeDouble:_charge forKey:@"charge"];
    [coder encodeInt64:(int64_t)_categoryBitMask forKey:@"categoryBitMask"];
    [coder encodeInt64:(int64_t)_collisionBitMask forKey:@"collisionBitMask"];
    [coder encodeInt64:(int64_t)_contactTestBitMask forKey:@"contactTestBitMask"];
    [coder encodeInt64:(int64_t)_fieldBitMask forKey:@"fieldBitMask"];
    [coder encodeObject:[NSValue valueWithBytes:&_velocity objCType:@encode(CGVector)] forKey:@"velocity"];
    [coder encodeDouble:_angularVelocity forKey:@"angularVelocity"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _shapeKind = (NSUInteger)[coder decodeIntegerForKey:@"shapeKind"];
        _radius = [coder decodeDoubleForKey:@"radius"];
        NSValue *size = [coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"size"];
        [size getValue:&_size];
        _center = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"center"]);
        _points = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSValue class], nil] forKey:@"points"];
        _children = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [SKPhysicsBody class], nil] forKey:@"children"];
        _dynamic = [coder decodeBoolForKey:@"dynamic"];
        _allowsRotation = [coder decodeBoolForKey:@"allowsRotation"];
        _affectedByGravity = [coder decodeBoolForKey:@"affectedByGravity"];
        _pinned = [coder decodeBoolForKey:@"pinned"];
        _precise = [coder decodeBoolForKey:@"usesPreciseCollisionDetection"];
        _massOverridden = [coder decodeBoolForKey:@"massOverridden"];
        _friction = [coder decodeDoubleForKey:@"friction"];
        _restitution = [coder decodeDoubleForKey:@"restitution"];
        _linearDamping = [coder decodeDoubleForKey:@"linearDamping"];
        _angularDamping = [coder decodeDoubleForKey:@"angularDamping"];
        _density = [coder decodeDoubleForKey:@"density"];
        _mass = [coder decodeDoubleForKey:@"mass"];
        _charge = [coder decodeDoubleForKey:@"charge"];
        _categoryBitMask = (uint32_t)[coder decodeInt64ForKey:@"categoryBitMask"];
        _collisionBitMask = (uint32_t)[coder decodeInt64ForKey:@"collisionBitMask"];
        _contactTestBitMask = (uint32_t)[coder decodeInt64ForKey:@"contactTestBitMask"];
        _fieldBitMask = (uint32_t)[coder decodeInt64ForKey:@"fieldBitMask"];
        NSValue *velocity = [coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"velocity"];
        [velocity getValue:&_velocity];
        _angularVelocity = [coder decodeDoubleForKey:@"angularVelocity"];
    }
    return self;
}

+ (instancetype)bodyWithCircleOfRadius:(CGFloat)r
{
    return [self bodyWithCircleOfRadius:r center:CGPointZero];
}

+ (instancetype)bodyWithCircleOfRadius:(CGFloat)r center:(CGPoint)center
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeCircle;
    body->_radius = r;
    body->_center = center;
    return body;
}

+ (instancetype)bodyWithRectangleOfSize:(CGSize)s
{
    return [self bodyWithRectangleOfSize:s center:CGPointZero];
}

+ (instancetype)bodyWithRectangleOfSize:(CGSize)s center:(CGPoint)center
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeRectangle;
    body->_size = s;
    body->_center = center;
    return body;
}

static void revenant_collect_path_point(void *info, const CGPathElement *element)
{
    NSMutableArray *points = (__bridge NSMutableArray *)info;
    if (element->type == kCGPathElementMoveToPoint || element->type == kCGPathElementAddLineToPoint) {
        [points addObject:RevenantPointValue(element->points[0])];
    }
}

+ (NSArray *)revenantPointsOfPath:(CGPathRef)path
{
    NSMutableArray *points = [[NSMutableArray alloc] init];
    CGPathApply(path, (__bridge void *)points, revenant_collect_path_point);
    return points;
}

+ (instancetype)bodyWithPolygonFromPath:(CGPathRef)path
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapePolygon;
    body->_points = [self revenantPointsOfPath:path];
    return body;
}

+ (instancetype)bodyWithEdgeFromPoint:(CGPoint)p1 toPoint:(CGPoint)p2
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeEdge;
    body->_points = @[RevenantPointValue(p1), RevenantPointValue(p2)];
    return body;
}

+ (instancetype)bodyWithEdgeChainFromPath:(CGPathRef)path
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeEdgeChain;
    body->_points = [self revenantPointsOfPath:path];
    return body;
}

+ (instancetype)bodyWithEdgeLoopFromPath:(CGPathRef)path
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeEdgeLoop;
    body->_points = [self revenantPointsOfPath:path];
    return body;
}

+ (instancetype)bodyWithEdgeLoopFromRect:(CGRect)rect
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeEdgeLoop;
    body->_points = @[RevenantPointValue(CGPointMake(CGRectGetMinX(rect), CGRectGetMinY(rect))),
                      RevenantPointValue(CGPointMake(CGRectGetMaxX(rect), CGRectGetMinY(rect))),
                      RevenantPointValue(CGPointMake(CGRectGetMaxX(rect), CGRectGetMaxY(rect))),
                      RevenantPointValue(CGPointMake(CGRectGetMinX(rect), CGRectGetMaxY(rect)))];
    return body;
}

+ (instancetype)revenantPolygonWithPoints:(NSArray *)points
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapePolygon;
    body->_points = [points copy];
    return body;
}

#if !defined(REVENANT_HOST_BUILD)
+ (SKPhysicsBody *)bodyWithTexture:(SKTexture *)texture size:(CGSize)size
{
    return [self bodyWithTexture:texture alphaThreshold:REVENANT_SK_DEFAULT_ALPHA_THRESHOLD size:size];
}

+ (SKPhysicsBody *)bodyWithTexture:(SKTexture *)texture alphaThreshold:(float)alphaThreshold size:(CGSize)size
{
    return RevenantSKBodyWithCGImage(RevenantSKTextureImage(texture), alphaThreshold, size);
}
#endif

+ (instancetype)bodyWithBodies:(NSArray *)bodies
{
    SKPhysicsBody *body = [[self alloc] init];
    body->_shapeKind = RevenantShapeCompound;
    body->_children = [bodies copy];
    return body;
}

- (RevenantRecord *)revenantRecordInWorld:(SKPhysicsWorld *)world
{
    return _world == world ? _record : NULL;
}

- (b2Body *)revenantBodyInWorld:(SKPhysicsWorld *)world
{
    return (_world == world && _record) ? _record->b2body : NULL;
}

- (void)revenantAttachedTo:(SKPhysicsWorld *)world record:(RevenantRecord *)record
{
    _world = world;
    _record = record;
}

- (void)revenantForget
{
    if (_record && _record->b2body) {
        _velocity = CGVectorMake(_record->b2body->GetLinearVelocity().x * REVENANT_SK_POINTS_PER_METRE, _record->b2body->GetLinearVelocity().y * REVENANT_SK_POINTS_PER_METRE);
        _angularVelocity = _record->b2body->GetAngularVelocity();
    }
    _world = nil;
    _record = NULL;
}

- (void)revenantPushVelocityToBody
{
    if (_record && _record->b2body) {
        if (_velocity.dx != 0 || _velocity.dy != 0) {
            _record->b2body->SetLinearVelocity(RevenantMetres(CGPointMake(_velocity.dx, _velocity.dy)));
        }
        if (_angularVelocity != 0) {
            _record->b2body->SetAngularVelocity((float32)_angularVelocity);
        }
    }
}

- (void)revenantReattachAfterLeaving
{
    if (_world) {
        [_world revenantDetach:self];
    }
    if (![revenant_pending_bodies() containsObject:self]) {
        [revenant_pending_bodies() addObject:self];
    }
}

- (void)revenantQueue:(RevenantPendingForce)force
{
    if (!_record || !_record->b2body) {
        return;
    }
    _record->pending.push_back(force);
    if (!_record->queued) {
        _record->queued = true;
        [_world revenantQueueForce:_record];
    }
}

- (void)applyForce:(CGVector)force
{
    RevenantPendingForce pending = {RevenantMetres(CGPointMake(force.dx, force.dy)), b2Vec2_zero, false, 0};
    [self revenantQueue:pending];
}

- (void)applyForce:(CGVector)force atPoint:(CGPoint)point
{
    RevenantPendingForce pending = {RevenantMetres(CGPointMake(force.dx, force.dy)), RevenantMetres(point), true, 0};
    [self revenantQueue:pending];
}

- (void)applyTorque:(CGFloat)torque
{
    RevenantPendingForce pending = {b2Vec2_zero, b2Vec2_zero, false, (float32)torque};
    [self revenantQueue:pending];
}

- (void)applyAngularImpulse:(CGFloat)impulse
{
    if (_record && _record->b2body) {
        _record->b2body->ApplyAngularImpulse((float32)impulse);
    }
}

- (void)applyImpulse:(CGVector)impulse
{
    if (_record && _record->b2body) {
        b2Body *body = _record->b2body;
        body->ApplyLinearImpulse(RevenantMetres(CGPointMake(impulse.dx, impulse.dy)), body->GetWorldCenter());
    } else if (self.mass > 0) {
        _velocity.dx += impulse.dx / self.mass;
        _velocity.dy += impulse.dy / self.mass;
    }
}

- (void)applyImpulse:(CGVector)impulse atPoint:(CGPoint)point
{
    if (_record && _record->b2body) {
        _record->b2body->ApplyLinearImpulse(RevenantMetres(CGPointMake(impulse.dx, impulse.dy)), RevenantMetres(point));
    } else if (self.mass > 0) {
        _velocity.dx += impulse.dx / self.mass;
        _velocity.dy += impulse.dy / self.mass;
    }
}

- (SKNode *)revenantNode { return _node; }
- (void)revenantSetNode:(SKNode *)node { _node = node; }

- (void)revenantBuildFixtures:(b2Body *)b2body record:(RevenantRecord *)record
{
    if (_shapeKind == RevenantShapeCompound) {
        for (SKPhysicsBody *child in _children) {
            [child revenantBuildFixtures:b2body record:record];
        }
        return;
    }
    RevenantFixtureInfo info = {record, self, _categoryBitMask, _collisionBitMask, _contactTestBitMask};
    record->fixtures.push_back(info);
    RevenantFixtureInfo *stored = &record->fixtures.back();

    b2FixtureDef fixture;
    fixture.userData = stored;
    fixture.density = _dynamic ? (float32)_density : 0;
    fixture.friction = (float32)_friction;
    fixture.restitution = (float32)_restitution;

    if (_shapeKind == RevenantShapeCircle) {
        b2CircleShape shape;
        shape.m_radius = RevenantMetresOf(_radius);
        shape.m_p = RevenantMetres(_center);
        fixture.shape = &shape;
        b2body->CreateFixture(&fixture);
    } else if (_shapeKind == RevenantShapeRectangle) {
        b2PolygonShape shape;
        shape.SetAsBox(RevenantMetresOf(_size.width / 2), RevenantMetresOf(_size.height / 2), RevenantMetres(_center), 0);
        shape.m_radius = REVENANT_SK_POLYGON_RADIUS;
        fixture.shape = &shape;
        b2body->CreateFixture(&fixture);
    } else if (_shapeKind == RevenantShapePolygon) {
        std::vector<b2Vec2> points;
        for (NSValue *value in _points) {
            points.push_back(RevenantMetres(RevenantPointOfValue(value)));
        }
        if (points.size() < 3 || points.size() > b2_maxPolygonVertices) {
            [NSException raise:NSInvalidArgumentException format:@"a polygon body needs from 3 to %d corners", b2_maxPolygonVertices];
        }
        b2PolygonShape shape;
        shape.Set(points.data(), (int32)points.size());
        shape.m_radius = REVENANT_SK_POLYGON_RADIUS;
        fixture.shape = &shape;
        b2body->CreateFixture(&fixture);
    } else if (_shapeKind == RevenantShapeEdge) {
        b2EdgeShape shape;
        shape.Set(RevenantMetres(RevenantPointOfValue(_points[0])), RevenantMetres(RevenantPointOfValue(_points[1])));
        shape.m_radius = REVENANT_SK_POLYGON_RADIUS;
        fixture.shape = &shape;
        fixture.density = 0;
        b2body->CreateFixture(&fixture);
    } else if (_shapeKind == RevenantShapeEdgeLoop || _shapeKind == RevenantShapeEdgeChain) {
        std::vector<b2Vec2> points;
        for (NSValue *value in _points) {
            points.push_back(RevenantMetres(RevenantPointOfValue(value)));
        }
        b2ChainShape shape;
        shape.m_radius = REVENANT_SK_POLYGON_RADIUS;
        if (_shapeKind == RevenantShapeEdgeLoop) {
            shape.CreateLoop(points.data(), (int32)points.size());
        } else {
            shape.CreateChain(points.data(), (int32)points.size());
        }
        fixture.shape = &shape;
        fixture.density = 0;
        b2body->CreateFixture(&fixture);
    }
    b2body->ResetMassData();
    if (_massOverridden) {
        [self revenantApplyMassOverride];
    }
}

- (void)revenantRefreshFixtures
{
    if (!_record || !_record->b2body) {
        return;
    }
    for (b2Fixture *fixture = _record->b2body->GetFixtureList(); fixture; fixture = fixture->GetNext()) {
        RevenantFixtureInfo *info = (RevenantFixtureInfo *)fixture->GetUserData();
        SKPhysicsBody *leaf = info->leaf;
        info->category = leaf->_categoryBitMask;
        info->collision = leaf->_collisionBitMask;
        info->contactTest = leaf->_contactTestBitMask;
        fixture->SetFriction((float32)leaf->_friction);
        fixture->SetRestitution((float32)leaf->_restitution);
        fixture->SetDensity(leaf->_dynamic ? (float32)leaf->_density : 0);
    }
    _record->b2body->ResetMassData();
    if (_massOverridden) {
        [self revenantApplyMassOverride];
    }
}

- (void)revenantApplyMassOverride
{
    b2MassData data;
    _record->b2body->GetMassData(&data);
    if (data.mass > 0) {
        data.I *= (float32)(_mass / data.mass);
    }
    data.mass = (float32)_mass;
    _record->b2body->SetMassData(&data);
}

- (BOOL)revenantHasMassOverride { return _massOverridden; }

- (void)revenantReattach
{
    if (!_world || !_record) {
        return;
    }
    SKPhysicsWorld *world = _world;
    SKNode *node = _node;
    [world revenantDetach:self];
    if (node) {
        [world revenantAttach:self node:node];
    }
}

- (CGFloat)revenantNaturalMass
{
    if (_shapeKind == RevenantShapeCompound) {
        CGFloat total = 0;
        for (SKPhysicsBody *child in _children) {
            total += [child revenantNaturalMass];
        }
        return total;
    }
    return [self area] * _density;
}

- (BOOL)isDynamic { return _dynamic; }

- (void)setDynamic:(BOOL)dynamic
{
    _dynamic = dynamic;
    if (_record && _record->b2body) {
        _record->b2body->SetType([self revenantMovable] ? b2_dynamicBody : b2_staticBody);
        [self revenantRefreshFixtures];
    }
}

- (BOOL)revenantMovable
{
    return _dynamic && _shapeKind != RevenantShapeEdge && _shapeKind != RevenantShapeEdgeLoop && _shapeKind != RevenantShapeEdgeChain;
}

- (BOOL)usesPreciseCollisionDetection { return _precise; }

- (void)setUsesPreciseCollisionDetection:(BOOL)precise
{
    _precise = precise;
    if (_record && _record->b2body) {
        _record->b2body->SetBullet(precise);
    }
}

- (BOOL)allowsRotation { return _allowsRotation; }

- (void)setAllowsRotation:(BOOL)allows
{
    _allowsRotation = allows;
    if (_record) {
        _record->allowsRotation = allows;
    }
    if (_record && _record->b2body) {
        _record->b2body->SetFixedRotation(!allows);
    }
}

- (BOOL)pinned { return _pinned; }

- (void)setPinned:(BOOL)pinned
{
    _pinned = pinned;
    [self revenantReattach];
}

- (BOOL)isResting
{
    return (_record && _record->b2body) ? !_record->b2body->IsAwake() : NO;
}

- (void)setResting:(BOOL)resting
{
    if (_record && _record->b2body) {
        _record->b2body->SetAwake(!resting);
    }
}

- (CGFloat)friction { return _friction; }

- (void)setFriction:(CGFloat)friction
{
    _friction = friction;
    [self revenantRefreshFixtures];
}

- (CGFloat)charge { return _charge; }
- (void)setCharge:(CGFloat)charge { _charge = charge; }

- (CGFloat)restitution { return _restitution; }

- (void)setRestitution:(CGFloat)restitution
{
    _restitution = restitution;
    [self revenantRefreshFixtures];
}

- (CGFloat)linearDamping { return _linearDamping; }

- (void)setLinearDamping:(CGFloat)damping
{
    _linearDamping = damping;
    if (_record && _record->b2body) {
        _record->b2body->SetLinearDamping(RevenantBox2DDamping(damping));
    }
}

- (CGFloat)angularDamping { return _angularDamping; }

- (void)setAngularDamping:(CGFloat)damping
{
    _angularDamping = damping;
    if (_record && _record->b2body) {
        _record->b2body->SetAngularDamping(RevenantBox2DDamping(damping));
    }
}

- (CGFloat)density { return _density; }

- (void)setDensity:(CGFloat)density
{
    _density = density;
    _massOverridden = NO;
    [self revenantRefreshFixtures];
}

- (CGFloat)mass
{
    return _massOverridden ? _mass : [self revenantNaturalMass];
}

- (void)setMass:(CGFloat)mass
{
    _mass = mass;
    _massOverridden = YES;
    if (_record && _record->b2body) {
        [self revenantApplyMassOverride];
    }
}

- (CGFloat)area
{
    switch (_shapeKind) {
        case RevenantShapeCircle:
            return M_PI * _radius * _radius / (REVENANT_SK_POINTS_PER_METRE * REVENANT_SK_POINTS_PER_METRE);
        case RevenantShapeRectangle:
            return _size.width * _size.height / (REVENANT_SK_POINTS_PER_METRE * REVENANT_SK_POINTS_PER_METRE);
        case RevenantShapePolygon: {
            CGFloat twice = 0;
            NSUInteger count = _points.count;
            for (NSUInteger index = 0; index < count; index++) {
                CGPoint a = RevenantPointOfValue(_points[index]);
                CGPoint b = RevenantPointOfValue(_points[(index + 1) % count]);
                twice += a.x * b.y - b.x * a.y;
            }
            return fabs(twice) / 2 / (REVENANT_SK_POINTS_PER_METRE * REVENANT_SK_POINTS_PER_METRE);
        }
        case RevenantShapeCompound: {
            CGFloat total = 0;
            for (SKPhysicsBody *child in _children) {
                total += [child area];
            }
            return total;
        }
        default:
            return 0;
    }
}

- (BOOL)affectedByGravity { return _affectedByGravity; }

- (void)setAffectedByGravity:(BOOL)affected
{
    _affectedByGravity = affected;
    if (_record && _record->b2body) {
        _record->b2body->SetGravityScale(affected ? 1.0f : 0.0f);
    }
}

- (uint32_t)fieldBitMask { return _fieldBitMask; }
- (void)setFieldBitMask:(uint32_t)mask { _fieldBitMask = mask; }

- (uint32_t)categoryBitMask { return _categoryBitMask; }

- (void)setCategoryBitMask:(uint32_t)mask
{
    _categoryBitMask = mask;
    [self revenantRefreshFixtures];
}

- (uint32_t)collisionBitMask { return _collisionBitMask; }

- (void)setCollisionBitMask:(uint32_t)mask
{
    _collisionBitMask = mask;
    [self revenantRefreshFixtures];
}

- (uint32_t)contactTestBitMask { return _contactTestBitMask; }

- (void)setContactTestBitMask:(uint32_t)mask
{
    _contactTestBitMask = mask;
    [self revenantRefreshFixtures];
}

- (NSArray *)joints
{
    return _world ? [_world revenantJointsOf:self] : @[];
}

- (SKNode *)node { return _node; }

- (NSArray *)allContactedBodies
{
    return _world ? [_world revenantContactedBodiesOf:self] : @[];
}

- (CGVector)velocity
{
    if (_record && _record->b2body) {
        b2Vec2 v = _record->b2body->GetLinearVelocity();
        return CGVectorMake(v.x * REVENANT_SK_POINTS_PER_METRE, v.y * REVENANT_SK_POINTS_PER_METRE);
    }
    return _velocity;
}

- (void)setVelocity:(CGVector)velocity
{
    _velocity = velocity;
    if (_record && _record->b2body) {
        _record->b2body->SetLinearVelocity(RevenantMetres(CGPointMake(velocity.dx, velocity.dy)));
    }
}

- (CGFloat)angularVelocity
{
    if (_record && _record->b2body) {
        return _record->b2body->GetAngularVelocity();
    }
    return _angularVelocity;
}

- (void)setAngularVelocity:(CGFloat)velocity
{
    _angularVelocity = velocity;
    if (_record && _record->b2body) {
        _record->b2body->SetAngularVelocity((float32)velocity);
    }
}

@end

@implementation SKPhysicsJoint {
    __weak SKPhysicsWorld *_world;
    SKPhysicsBody *_bodyA;
    SKPhysicsBody *_bodyB;
    b2Joint *_joint;
}

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _bodyA = [coder decodeObjectOfClasses:[NSSet setWithObject:[SKPhysicsBody class]] forKey:@"bodyA"];
        _bodyB = [coder decodeObjectOfClasses:[NSSet setWithObject:[SKPhysicsBody class]] forKey:@"bodyB"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_bodyA forKey:@"bodyA"];
    [coder encodeObject:_bodyB forKey:@"bodyB"];
}

- (SKPhysicsBody *)bodyA { return _bodyA; }

- (void)setBodyA:(SKPhysicsBody *)body
{
    _bodyA = body;
    [self revenantChanged];
}

- (SKPhysicsBody *)bodyB { return _bodyB; }

- (void)setBodyB:(SKPhysicsBody *)body
{
    _bodyB = body;
    [self revenantChanged];
}

- (void)revenantAttachedTo:(SKPhysicsWorld *)world { _world = world; }

- (void)revenantChanged
{
    [_world revenantJointChanged:self];
}

- (b2Joint *)revenantJoint { return _joint; }
- (void)revenantSetJoint:(b2Joint *)joint { _joint = joint; }

- (CGVector)reactionForce
{
    if (!_joint) {
        return CGVectorMake(0, 0);
    }
    b2Vec2 force = _joint->GetReactionForce(1.0f);
    return CGVectorMake(force.x, force.y);
}

- (CGFloat)reactionTorque
{
    return _joint ? _joint->GetReactionTorque(1.0f) : 0;
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    [self doesNotRecognizeSelector:_cmd];
    return NULL;
}

@end

@implementation SKPhysicsJointPin {
    CGPoint _anchor;
    BOOL _shouldEnableLimits;
    CGFloat _lowerAngleLimit;
    CGFloat _upperAngleLimit;
    CGFloat _frictionTorque;
    CGFloat _rotationSpeed;
}

+ (SKPhysicsJointPin *)jointWithBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB anchor:(CGPoint)anchor
{
    SKPhysicsJointPin *joint = [[self alloc] init];
    joint.bodyA = bodyA;
    joint.bodyB = bodyB;
    joint->_anchor = anchor;
    return joint;
}

- (BOOL)shouldEnableLimits { return _shouldEnableLimits; }
- (void)setShouldEnableLimits:(BOOL)enable { _shouldEnableLimits = enable; [self revenantChanged]; }
- (CGFloat)lowerAngleLimit { return _lowerAngleLimit; }
- (void)setLowerAngleLimit:(CGFloat)limit { _lowerAngleLimit = limit; [self revenantChanged]; }
- (CGFloat)upperAngleLimit { return _upperAngleLimit; }
- (void)setUpperAngleLimit:(CGFloat)limit { _upperAngleLimit = limit; [self revenantChanged]; }
- (CGFloat)frictionTorque { return _frictionTorque; }
- (void)setFrictionTorque:(CGFloat)torque { _frictionTorque = torque; [self revenantChanged]; }
- (CGFloat)rotationSpeed { return _rotationSpeed; }
- (void)setRotationSpeed:(CGFloat)speed { _rotationSpeed = speed; [self revenantChanged]; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _anchor = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchor"]);
        _shouldEnableLimits = [coder decodeBoolForKey:@"shouldEnableLimits"];
        _lowerAngleLimit = [coder decodeDoubleForKey:@"lowerAngleLimit"];
        _upperAngleLimit = [coder decodeDoubleForKey:@"upperAngleLimit"];
        _frictionTorque = [coder decodeDoubleForKey:@"frictionTorque"];
        _rotationSpeed = [coder decodeDoubleForKey:@"rotationSpeed"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:RevenantPointValue(_anchor) forKey:@"anchor"];
    [coder encodeBool:_shouldEnableLimits forKey:@"shouldEnableLimits"];
    [coder encodeDouble:_lowerAngleLimit forKey:@"lowerAngleLimit"];
    [coder encodeDouble:_upperAngleLimit forKey:@"upperAngleLimit"];
    [coder encodeDouble:_frictionTorque forKey:@"frictionTorque"];
    [coder encodeDouble:_rotationSpeed forKey:@"rotationSpeed"];
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    b2RevoluteJointDef def;
    def.Initialize(bodyA, bodyB, RevenantMetres(_anchor));
    def.enableLimit = _shouldEnableLimits;
    def.lowerAngle = (float32)_lowerAngleLimit;
    def.upperAngle = (float32)_upperAngleLimit;
    def.enableMotor = _rotationSpeed != 0 || _frictionTorque != 0;
    def.motorSpeed = (float32)_rotationSpeed;
    def.maxMotorTorque = (float32)_frictionTorque;
    return bodyA->GetWorld()->CreateJoint(&def);
}

@end

@implementation SKPhysicsJointSpring {
    CGPoint _anchorA;
    CGPoint _anchorB;
    CGFloat _damping;
    CGFloat _frequency;
}

+ (SKPhysicsJointSpring *)jointWithBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB anchorA:(CGPoint)anchorA anchorB:(CGPoint)anchorB
{
    SKPhysicsJointSpring *joint = [[self alloc] init];
    joint.bodyA = bodyA;
    joint.bodyB = bodyB;
    joint->_anchorA = anchorA;
    joint->_anchorB = anchorB;
    return joint;
}

- (CGFloat)damping { return _damping; }
- (void)setDamping:(CGFloat)damping { _damping = damping; [self revenantChanged]; }
- (CGFloat)frequency { return _frequency; }
- (void)setFrequency:(CGFloat)frequency { _frequency = frequency; [self revenantChanged]; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _anchorA = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchorA"]);
        _anchorB = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchorB"]);
        _damping = [coder decodeDoubleForKey:@"damping"];
        _frequency = [coder decodeDoubleForKey:@"frequency"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:RevenantPointValue(_anchorA) forKey:@"anchorA"];
    [coder encodeObject:RevenantPointValue(_anchorB) forKey:@"anchorB"];
    [coder encodeDouble:_damping forKey:@"damping"];
    [coder encodeDouble:_frequency forKey:@"frequency"];
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    b2DistanceJointDef def;
    def.Initialize(bodyA, bodyB, RevenantMetres(_anchorA), RevenantMetres(_anchorB));
    def.frequencyHz = (float32)_frequency;
    def.dampingRatio = (float32)_damping;
    return bodyA->GetWorld()->CreateJoint(&def);
}

@end

@implementation SKPhysicsJointFixed {
    CGPoint _anchor;
}

+ (SKPhysicsJointFixed *)jointWithBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB anchor:(CGPoint)anchor
{
    SKPhysicsJointFixed *joint = [[self alloc] init];
    joint.bodyA = bodyA;
    joint.bodyB = bodyB;
    joint->_anchor = anchor;
    return joint;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _anchor = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchor"]);
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:RevenantPointValue(_anchor) forKey:@"anchor"];
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    b2WeldJointDef def;
    def.Initialize(bodyA, bodyB, RevenantMetres(_anchor));
    return bodyA->GetWorld()->CreateJoint(&def);
}

@end

@implementation SKPhysicsJointSliding {
    CGPoint _anchor;
    CGVector _axis;
    BOOL _shouldEnableLimits;
    CGFloat _lowerDistanceLimit;
    CGFloat _upperDistanceLimit;
}

+ (SKPhysicsJointSliding *)jointWithBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB anchor:(CGPoint)anchor axis:(CGVector)axis
{
    SKPhysicsJointSliding *joint = [[self alloc] init];
    joint.bodyA = bodyA;
    joint.bodyB = bodyB;
    joint->_anchor = anchor;
    joint->_axis = axis;
    return joint;
}

- (BOOL)shouldEnableLimits { return _shouldEnableLimits; }
- (void)setShouldEnableLimits:(BOOL)enable { _shouldEnableLimits = enable; [self revenantChanged]; }
- (CGFloat)lowerDistanceLimit { return _lowerDistanceLimit; }
- (void)setLowerDistanceLimit:(CGFloat)limit { _lowerDistanceLimit = limit; [self revenantChanged]; }
- (CGFloat)upperDistanceLimit { return _upperDistanceLimit; }
- (void)setUpperDistanceLimit:(CGFloat)limit { _upperDistanceLimit = limit; [self revenantChanged]; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _anchor = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchor"]);
        NSValue *axis = [coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"axis"];
        [axis getValue:&_axis];
        _shouldEnableLimits = [coder decodeBoolForKey:@"shouldEnableLimits"];
        _lowerDistanceLimit = [coder decodeDoubleForKey:@"lowerDistanceLimit"];
        _upperDistanceLimit = [coder decodeDoubleForKey:@"upperDistanceLimit"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:RevenantPointValue(_anchor) forKey:@"anchor"];
    [coder encodeObject:[NSValue valueWithBytes:&_axis objCType:@encode(CGVector)] forKey:@"axis"];
    [coder encodeBool:_shouldEnableLimits forKey:@"shouldEnableLimits"];
    [coder encodeDouble:_lowerDistanceLimit forKey:@"lowerDistanceLimit"];
    [coder encodeDouble:_upperDistanceLimit forKey:@"upperDistanceLimit"];
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    b2PrismaticJointDef def;
    b2Vec2 axis((float32)_axis.dx, (float32)_axis.dy);
    axis.Normalize();
    def.Initialize(bodyA, bodyB, RevenantMetres(_anchor), axis);
    def.enableLimit = _shouldEnableLimits;
    def.lowerTranslation = RevenantMetresOf(_lowerDistanceLimit);
    def.upperTranslation = RevenantMetresOf(_upperDistanceLimit);
    b2PrismaticJoint *joint = static_cast<b2PrismaticJoint *>(bodyA->GetWorld()->CreateJoint(&def));
    joint->SetLinearSlop(REVENANT_SK_LINEAR_SLOP);
    return joint;
}

@end

@implementation SKPhysicsJointLimit {
    CGPoint _anchorA;
    CGPoint _anchorB;
    CGFloat _maxLength;
}

+ (SKPhysicsJointLimit *)jointWithBodyA:(SKPhysicsBody *)bodyA bodyB:(SKPhysicsBody *)bodyB anchorA:(CGPoint)anchorA anchorB:(CGPoint)anchorB
{
    SKPhysicsJointLimit *joint = [[self alloc] init];
    joint.bodyA = bodyA;
    joint.bodyB = bodyB;
    joint->_anchorA = anchorA;
    joint->_anchorB = anchorB;
    return joint;
}

- (CGFloat)maxLength { return _maxLength; }
- (void)setMaxLength:(CGFloat)length { _maxLength = length; [self revenantChanged]; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super initWithCoder:coder])) {
        _anchorA = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchorA"]);
        _anchorB = RevenantPointOfValue([coder decodeObjectOfClasses:[NSSet setWithObject:[NSValue class]] forKey:@"anchorB"]);
        _maxLength = [coder decodeDoubleForKey:@"maxLength"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [super encodeWithCoder:coder];
    [coder encodeObject:RevenantPointValue(_anchorA) forKey:@"anchorA"];
    [coder encodeObject:RevenantPointValue(_anchorB) forKey:@"anchorB"];
    [coder encodeDouble:_maxLength forKey:@"maxLength"];
}

- (b2Joint *)revenantCreateWithBodyA:(b2Body *)bodyA bodyB:(b2Body *)bodyB
{
    b2RopeJointDef def;
    def.bodyA = bodyA;
    def.bodyB = bodyB;
    def.localAnchorA = bodyA->GetLocalPoint(RevenantMetres(_anchorA));
    def.localAnchorB = bodyB->GetLocalPoint(RevenantMetres(_anchorB));
    def.maxLength = RevenantMetresOf(_maxLength);
    return bodyA->GetWorld()->CreateJoint(&def);
}

@end

void RevenantSKSetPhysicsBody(SKNode *node, SKPhysicsBody *body)
{
    SKPhysicsBody *previous = objc_getAssociatedObject(node, @selector(physicsBody));
    if (previous) {
        [previous revenantSetNode:nil];
    }
    objc_setAssociatedObject(node, @selector(physicsBody), body, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (body) {
        [body revenantSetNode:node];
        [revenant_pending_bodies() addObject:body];
    }
}

SKPhysicsBody *RevenantSKPhysicsBodyOf(SKNode *node)
{
    return objc_getAssociatedObject(node, @selector(physicsBody));
}

SKPhysicsWorld *RevenantSKPhysicsWorldOf(SKScene *scene)
{
    SKPhysicsWorld *world = objc_getAssociatedObject(scene, @selector(physicsWorld));
    if (!world) {
        world = [[SKPhysicsWorld alloc] init];
        objc_setAssociatedObject(scene, @selector(physicsWorld), world, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return world;
}

void RevenantSKStepPhysics(SKScene *scene)
{
    SKPhysicsWorld *world = objc_getAssociatedObject(scene, @selector(physicsWorld));
    if (!world) {
        if (revenant_pending_bodies().count == 0 && revenant_pending_fields().count == 0) {
            return;
        }
        world = RevenantSKPhysicsWorldOf(scene);
    }
    [world revenantStepWithScene:scene];
}

void RevenantSKPhysicsNodeLeft(SKNode *node)
{
    SKPhysicsBody *body = RevenantSKPhysicsBodyOf(node);
    if (!body) {
        return;
    }
    [body revenantReattachAfterLeaving];
}

SKPhysicsBody *RevenantSKBodyWithCGImage(CGImageRef image, float alphaThreshold, CGSize size)
{
    if (image == NULL) {
        return nil;
    }
    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    if (width == 0 || height == 0) {
        return nil;
    }
    std::vector<uint8_t> pixels(width * height * 4, 0);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.data(), width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (context == NULL) {
        NSLog(@"SpriteKit: no bitmap for a texture's physics body");
        return nil;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, (CGFloat)width, (CGFloat)height), image);
    CGContextRelease(context);
    std::vector<float> alpha(width * height, 0);
    for (size_t index = 0; index < width * height; index++) {
        alpha[index] = (float)pixels[index * 4 + 3] / 255.0f;
    }
    std::vector<std::vector<RevenantSKPoint> > pieces = RevenantSKConvexPieces(alpha, (int)width, (int)height, alphaThreshold, REVENANT_SK_OUTLINE_TOLERANCE);
    if (pieces.empty()) {
        return nil;
    }
    CGFloat scaleX = size.width / (CGFloat)width;
    CGFloat scaleY = size.height / (CGFloat)height;
    NSMutableArray *children = [[NSMutableArray alloc] init];
    for (const std::vector<RevenantSKPoint> &piece : pieces) {
        NSMutableArray *points = [[NSMutableArray alloc] init];
        double twiceArea = 0;
        for (size_t index = 0; index < piece.size(); index++) {
            CGFloat x = ((CGFloat)piece[index].x + 0.5 - (CGFloat)width / 2) * scaleX;
            CGFloat y = ((CGFloat)height / 2 - ((CGFloat)piece[index].y + 0.5)) * scaleY;
            CGPoint point = CGPointMake(x, y);
            CGPoint next = CGPointMake(((CGFloat)piece[(index + 1) % piece.size()].x + 0.5 - (CGFloat)width / 2) * scaleX,
                                       ((CGFloat)height / 2 - ((CGFloat)piece[(index + 1) % piece.size()].y + 0.5)) * scaleY);
            twiceArea += point.x * next.y - next.x * point.y;
            [points addObject:RevenantPointValue(point)];
        }
        if (fabs(twiceArea) / 2 < REVENANT_SK_MIN_PIECE_AREA) {
            continue;
        }
        if (twiceArea < 0) {
            points = [[[points reverseObjectEnumerator] allObjects] mutableCopy];
        }
        [children addObject:[SKPhysicsBody revenantPolygonWithPoints:points]];
    }
    if (children.count == 0) {
        return nil;
    }
    return [SKPhysicsBody bodyWithBodies:children];
}

#if !defined(REVENANT_HOST_BUILD)
@implementation SKNode (RevenantPhysics)

- (SKPhysicsBody *)physicsBody
{
    return RevenantSKPhysicsBodyOf(self);
}

- (void)setPhysicsBody:(SKPhysicsBody *)body
{
    RevenantSKSetPhysicsBody(self, body);
}

@end

#endif
