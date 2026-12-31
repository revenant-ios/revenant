#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <TargetConditionals.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKActions.h"
#import "../RevenantSayOnce.h"

#define REVENANT_CHANNEL_CAPACITY 6
#define REVENANT_PATH_STEPS 16

static RevenantSKChannelSpec revenant_spec(RevenantSKChannel channel, RevenantSKChannelMode mode, CGFloat value)
{
    RevenantSKChannelSpec spec = {channel, mode, value};
    return spec;
}

static CGFloat revenant_clamp_unit(CGFloat value)
{
    return value < 0 ? 0 : (value > 1 ? 1 : value);
}

static RevenantSKChannelSpec revenant_reversed_spec(RevenantSKChannelSpec spec)
{
    switch (spec.mode) {
        case RevenantSKChannelModeRelative:
            spec.value = -spec.value;
            break;
        case RevenantSKChannelModeMultiplicative:
            spec.value = 1 / spec.value;
            break;
        default:
            spec.mode = RevenantSKChannelModeRelative;
            spec.value = 0;
            break;
    }
    return spec;
}

static void revenant_rgba(SKColor *color, CGFloat *rgba)
{
#if TARGET_OS_IPHONE
    [color getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
#else
    NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
    [rgb getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
#endif
}

static void revenant_flatten_element(void *info, const CGPathElement *element);

typedef struct {
    CGPoint *points;
    NSUInteger count;
    NSUInteger capacity;
    CGPoint last;
    CGPoint start;
    BOOL hasLast;
} RevenantPathBuilder;

static void revenant_builder_append(RevenantPathBuilder *builder, CGPoint point)
{
    if (builder->hasLast && builder->last.x == point.x && builder->last.y == point.y) {
        return;
    }
    if (builder->count == builder->capacity) {
        builder->capacity = builder->capacity ? builder->capacity * 2 : 16;
        builder->points = realloc(builder->points, builder->capacity * sizeof(CGPoint));
    }
    builder->points[builder->count++] = point;
    builder->last = point;
    builder->hasLast = YES;
}

static CGPoint revenant_bezier(CGPoint p0, CGPoint p1, CGPoint p2, CGPoint p3, CGFloat t, BOOL cubic)
{
    CGFloat u = 1 - t;
    if (!cubic) {
        return CGPointMake(u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x, u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y);
    }
    return CGPointMake(u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x,
                       u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y);
}

static void revenant_flatten_element(void *info, const CGPathElement *element)
{
    RevenantPathBuilder *builder = info;
    switch (element->type) {
        case kCGPathElementMoveToPoint:
            builder->start = element->points[0];
            revenant_builder_append(builder, element->points[0]);
            break;
        case kCGPathElementAddLineToPoint:
            revenant_builder_append(builder, element->points[0]);
            break;
        case kCGPathElementAddQuadCurveToPoint:
        case kCGPathElementAddCurveToPoint: {
            BOOL cubic = element->type == kCGPathElementAddCurveToPoint;
            CGPoint p0 = builder->last;
            CGPoint p1 = element->points[0];
            CGPoint p2 = cubic ? element->points[1] : element->points[0];
            CGPoint p3 = cubic ? element->points[2] : element->points[1];
            if (!cubic) {
                p2 = element->points[1];
                p1 = element->points[0];
            }
            for (NSUInteger step = 1; step <= REVENANT_PATH_STEPS; step++) {
                CGFloat t = (CGFloat)step / REVENANT_PATH_STEPS;
                revenant_builder_append(builder, revenant_bezier(p0, p1, p2, p3, t, cubic));
            }
            break;
        }
        case kCGPathElementCloseSubpath:
            revenant_builder_append(builder, builder->start);
            break;
    }
}

static NSDictionary *revenant_flatten_path(CGPathRef path)
{
    RevenantPathBuilder builder = {NULL, 0, 0, CGPointZero, CGPointZero, NO};
    CGPathApply(path, &builder, revenant_flatten_element);
    NSMutableData *points = [NSMutableData dataWithBytes:builder.points length:builder.count * sizeof(CGPoint)];
    NSMutableData *cumulative = [NSMutableData dataWithLength:builder.count * sizeof(CGFloat)];
    CGFloat *lengths = cumulative.mutableBytes;
    CGFloat total = 0;
    for (NSUInteger index = 1; index < builder.count; index++) {
        CGFloat dx = builder.points[index].x - builder.points[index - 1].x;
        CGFloat dy = builder.points[index].y - builder.points[index - 1].y;
        total += sqrt(dx * dx + dy * dy);
        lengths[index] = total;
    }
    free(builder.points);
    return @{@"points": points, @"cumulative": cumulative, @"length": @(total)};
}

static SKAction *revenant_leaf(NSTimeInterval duration, RevenantSKChannelSpec *specs, NSUInteger count)
{
    return [SKAction revenantLeafWithDuration:duration specs:specs count:count];
}

static SKAction *revenant_compound(RevenantSKActionKind kind, NSArray<SKAction *> *children, NSInteger repeat)
{
    return [SKAction revenantCompoundKind:kind children:children repeat:repeat];
}

@implementation SKAction {
    RevenantSKActionKind _kind;
    NSTimeInterval _duration;
    CGFloat _speed;
    SKActionTimingMode _timingMode;
    float (^_timingFunction)(float);
    RevenantSKChannelSpec _channels[REVENANT_CHANNEL_CAPACITY];
    NSUInteger _channelCount;
    NSArray<SKAction *> *_children;
    NSInteger _repeatCount;
    void (^_block)(void);
    void (^_customBlock)(SKNode *, CGFloat);
    NSData *_pathPoints;
    NSData *_pathCumulative;
    BOOL _asOffset;
    BOOL _orientToPath;
    NSArray *_textures;
    NSTimeInterval _timePerFrame;
    BOOL _restoresTexture;
    SKTexture *_texture;
    BOOL _resizes;
    NSString *_unbuiltText;
    NSString *_childName;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _speed = 1;
        _timingMode = SKActionTimingLinear;
        _repeatCount = 0;
    }
    return self;
}

+ (instancetype)revenantCompoundKind:(RevenantSKActionKind)kind children:(NSArray<SKAction *> *)children repeat:(NSInteger)repeat
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = kind;
    action->_children = [children copy];
    action->_repeatCount = repeat;
    return action;
}

+ (instancetype)revenantLeafWithDuration:(NSTimeInterval)duration specs:(RevenantSKChannelSpec *)specs count:(NSUInteger)count
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = count > 0 ? RevenantSKActionKindChannels : RevenantSKActionKindWait;
    action->_duration = duration;
    for (NSUInteger index = 0; index < count && index < REVENANT_CHANNEL_CAPACITY; index++) {
        action->_channels[index] = specs[index];
    }
    action->_channelCount = MIN(count, REVENANT_CHANNEL_CAPACITY);
    return action;
}

+ (instancetype)revenantUnbuiltNamed:(NSString *)name text:(NSString *)text
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindUnbuilt;
    action->_unbuiltText = [[NSString stringWithFormat:@"%@: %@", name, text] copy];
    return action;
}

+ (instancetype)moveBy:(CGVector)delta duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelPositionX, RevenantSKChannelModeRelative, delta.dx),
        revenant_spec(RevenantSKChannelPositionY, RevenantSKChannelModeRelative, delta.dy),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)moveByX:(CGFloat)deltaX y:(CGFloat)deltaY duration:(NSTimeInterval)sec
{
    return [self moveBy:CGVectorMake(deltaX, deltaY) duration:sec];
}

+ (instancetype)moveTo:(CGPoint)location duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelPositionX, RevenantSKChannelModeAbsolute, location.x),
        revenant_spec(RevenantSKChannelPositionY, RevenantSKChannelModeAbsolute, location.y),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)moveToX:(CGFloat)x duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelPositionX, RevenantSKChannelModeAbsolute, x)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)moveToY:(CGFloat)y duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelPositionY, RevenantSKChannelModeAbsolute, y)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)rotateByAngle:(CGFloat)radians duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelRotation, RevenantSKChannelModeRelative, radians)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)rotateToAngle:(CGFloat)radians duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelRotation, RevenantSKChannelModeAbsolute, radians)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)rotateToAngle:(CGFloat)radians duration:(NSTimeInterval)sec shortestUnitArc:(BOOL)shortest
{
    RevenantSKChannelMode mode = shortest ? RevenantSKChannelModeAbsoluteShortestArc : RevenantSKChannelModeAbsolute;
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelRotation, mode, radians)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)scaleBy:(CGFloat)scale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeMultiplicative, scale),
        revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeMultiplicative, scale),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)scaleTo:(CGFloat)scale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeAbsolute, scale),
        revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeAbsolute, scale),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)scaleXBy:(CGFloat)xScale y:(CGFloat)yScale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeMultiplicative, xScale),
        revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeMultiplicative, yScale),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)scaleXTo:(CGFloat)xScale y:(CGFloat)yScale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeAbsolute, xScale),
        revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeAbsolute, yScale),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)scaleXTo:(CGFloat)xScale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeAbsolute, xScale)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)scaleYTo:(CGFloat)yScale duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeAbsolute, yScale)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)fadeAlphaTo:(CGFloat)alpha duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelAlpha, RevenantSKChannelModeAbsolute, alpha)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)fadeAlphaBy:(CGFloat)factor duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelAlpha, RevenantSKChannelModeRelative, factor)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)fadeInWithDuration:(NSTimeInterval)sec
{
    return [self fadeAlphaTo:1 duration:sec];
}

+ (instancetype)fadeOutWithDuration:(NSTimeInterval)sec
{
    return [self fadeAlphaTo:0 duration:sec];
}

+ (instancetype)resizeToWidth:(CGFloat)width height:(CGFloat)height duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelSpriteWidth, RevenantSKChannelModeAbsolute, width),
        revenant_spec(RevenantSKChannelSpriteHeight, RevenantSKChannelModeAbsolute, height),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)resizeByWidth:(CGFloat)width height:(CGFloat)height duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelSpriteWidth, RevenantSKChannelModeRelative, width),
        revenant_spec(RevenantSKChannelSpriteHeight, RevenantSKChannelModeRelative, height),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)resizeToWidth:(CGFloat)width duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelSpriteWidth, RevenantSKChannelModeAbsolute, width)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)resizeToHeight:(CGFloat)height duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelSpriteHeight, RevenantSKChannelModeAbsolute, height)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)colorizeWithColor:(SKColor *)color colorBlendFactor:(CGFloat)factor duration:(NSTimeInterval)sec
{
    CGFloat rgba[4] = {0, 0, 0, 1};
    revenant_rgba(color, rgba);
    RevenantSKChannelSpec specs[5] = {
        revenant_spec(RevenantSKChannelColorRed, RevenantSKChannelModeAbsolute, rgba[0]),
        revenant_spec(RevenantSKChannelColorGreen, RevenantSKChannelModeAbsolute, rgba[1]),
        revenant_spec(RevenantSKChannelColorBlue, RevenantSKChannelModeAbsolute, rgba[2]),
        revenant_spec(RevenantSKChannelColorAlpha, RevenantSKChannelModeAbsolute, rgba[3]),
        revenant_spec(RevenantSKChannelBlendFactor, RevenantSKChannelModeAbsolute, factor),
    };
    return revenant_leaf(sec, specs, 5);
}

+ (instancetype)colorizeWithColorBlendFactor:(CGFloat)factor duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelBlendFactor, RevenantSKChannelModeAbsolute, factor)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)setTexture:(SKTexture *)texture resize:(BOOL)resize
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindTexture;
    action->_texture = texture;
    action->_resizes = resize;
    return action;
}

+ (instancetype)setTexture:(SKTexture *)texture
{
    return [self setTexture:texture resize:YES];
}

+ (instancetype)animateWithTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec resize:(BOOL)resize restore:(BOOL)restore
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindAnimate;
    action->_textures = [textures copy];
    action->_timePerFrame = sec;
    action->_duration = sec * textures.count;
    action->_resizes = resize;
    action->_restoresTexture = restore;
    return action;
}

+ (instancetype)animateWithTextures:(NSArray<SKTexture *> *)textures timePerFrame:(NSTimeInterval)sec
{
    return [self animateWithTextures:textures timePerFrame:sec resize:NO restore:NO];
}

+ (instancetype)followPath:(CGPathRef)path asOffset:(BOOL)asOffset orientToPath:(BOOL)orient duration:(NSTimeInterval)sec
{
    NSDictionary *flat = revenant_flatten_path(path);
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindFollowPath;
    action->_pathPoints = flat[@"points"];
    action->_pathCumulative = flat[@"cumulative"];
    action->_asOffset = asOffset;
    action->_orientToPath = orient;
    action->_duration = sec;
    return action;
}

+ (instancetype)followPath:(CGPathRef)path asOffset:(BOOL)asOffset orientToPath:(BOOL)orient speed:(CGFloat)speed
{
    NSDictionary *flat = revenant_flatten_path(path);
    CGFloat length = [flat[@"length"] doubleValue];
    NSTimeInterval sec = speed > 0 ? length / speed : 0;
    return [self followPath:path asOffset:asOffset orientToPath:orient duration:sec];
}

+ (instancetype)followPath:(CGPathRef)path speed:(CGFloat)speed
{
    return [self followPath:path asOffset:YES orientToPath:YES speed:speed];
}

+ (instancetype)hide
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindHide;
    return action;
}

+ (instancetype)unhide
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindUnhide;
    return action;
}

+ (instancetype)removeFromParent
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindRemove;
    return action;
}

+ (instancetype)runBlock:(void (^)(void))block
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindBlock;
    action->_block = [block copy];
    return action;
}

+ (instancetype)customActionWithDuration:(NSTimeInterval)sec actionBlock:(void (^)(SKNode *, CGFloat))block
{
    SKAction *action = [[SKAction alloc] init];
    action->_kind = RevenantSKActionKindCustom;
    action->_duration = sec;
    action->_customBlock = [block copy];
    return action;
}

+ (instancetype)waitForDuration:(NSTimeInterval)sec
{
    return revenant_leaf(sec, NULL, 0);
}

+ (instancetype)waitForDuration:(NSTimeInterval)sec withRange:(NSTimeInterval)range
{
    NSTimeInterval spread = (NSTimeInterval)arc4random_uniform(1000001) / 1000000.0 * range;
    NSTimeInterval chosen = MAX(0, sec - range / 2 + spread);
    return revenant_leaf(chosen, NULL, 0);
}

+ (instancetype)playSoundFileNamed:(NSString *)name waitForCompletion:(BOOL)wait
{
    return [self revenantUnbuiltNamed:@"playSoundFileNamed:waitForCompletion:" text:@"sound output is not built in the backport, so the action does nothing"];
}

+ (instancetype)applyForce:(CGVector)force duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyForce:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)applyForce:(CGVector)force atPoint:(CGPoint)point duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyForce:atPoint:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)applyTorque:(CGFloat)torque duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyTorque:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)applyImpulse:(CGVector)impulse duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyImpulse:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)applyImpulse:(CGVector)impulse atPoint:(CGPoint)point duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyImpulse:atPoint:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)applyAngularImpulse:(CGFloat)impulse duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"applyAngularImpulse:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)reachToNode:(SKNode *)node rootNode:(SKNode *)root duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"reachToNode:rootNode:duration:" text:@"reach constraints are not solved in the backport, so the action does nothing"];
}

+ (instancetype)reachTo:(CGPoint)position rootNode:(SKNode *)root duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"reachTo:rootNode:duration:" text:@"reach constraints are not solved in the backport, so the action does nothing"];
}

+ (instancetype)changeMassTo:(float)mass duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeMassTo:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)changeVolumeTo:(float)volume duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeVolumeTo:duration:" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)changeVolumeBy:(float)volume duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeVolumeBy:duration:" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)changePlaybackRateTo:(float)rate duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changePlaybackRateTo:duration:" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)changePlaybackRateBy:(float)rate duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changePlaybackRateBy:duration:" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)changeMassBy:(float)mass duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeMassBy:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)changeChargeTo:(float)charge duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeChargeTo:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)changeChargeBy:(float)charge duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"changeChargeBy:duration:" text:@"physics bodies are not built in the backport, so the action does nothing"];
}

+ (instancetype)falloffTo:(float)falloff duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"falloffTo:duration:" text:@"physics fields are not built in the backport, so the action does nothing"];
}

+ (instancetype)falloffBy:(float)falloff duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"falloffBy:duration:" text:@"physics fields are not built in the backport, so the action does nothing"];
}

+ (instancetype)strengthTo:(float)strength duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"strengthTo:duration:" text:@"physics fields are not built in the backport, so the action does nothing"];
}

+ (instancetype)strengthBy:(float)strength duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"strengthBy:duration:" text:@"physics fields are not built in the backport, so the action does nothing"];
}

+ (instancetype)reachTo:(CGPoint)position rootNode:(SKNode *)root velocity:(CGFloat)velocity
{
    return [self revenantUnbuiltNamed:@"reachTo:rootNode:velocity:" text:@"reach constraints are not solved in the backport, so the action does nothing"];
}

+ (instancetype)reachToNode:(SKNode *)node rootNode:(SKNode *)root velocity:(CGFloat)velocity
{
    return [self revenantUnbuiltNamed:@"reachToNode:rootNode:velocity:" text:@"reach constraints are not solved in the backport, so the action does nothing"];
}

+ (instancetype)play
{
    return [self revenantUnbuiltNamed:@"play" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)pause
{
    return [self revenantUnbuiltNamed:@"pause" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)stop
{
    return [self revenantUnbuiltNamed:@"stop" text:@"audio output is not built in the backport, so the action does nothing"];
}

+ (instancetype)performSelector:(SEL)selector onTarget:(id)target
{
    return [self runBlock:^{
        [target performSelector:selector];
    }];
}

+ (instancetype)speedBy:(CGFloat)speed duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelSpeed, RevenantSKChannelModeMultiplicative, speed)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)scaleToSize:(CGSize)size duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[2] = {
        revenant_spec(RevenantSKChannelScaleX, RevenantSKChannelModeToSize, size.width),
        revenant_spec(RevenantSKChannelScaleY, RevenantSKChannelModeToSize, size.height),
    };
    return revenant_leaf(sec, specs, 2);
}

+ (instancetype)followPath:(CGPathRef)path duration:(NSTimeInterval)sec
{
    return [self followPath:path asOffset:YES orientToPath:YES duration:sec];
}

+ (instancetype)runAction:(SKAction *)action onChildWithName:(NSString *)name
{
    SKAction *wrapper = [[SKAction alloc] init];
    wrapper->_kind = RevenantSKActionKindRunOnChild;
    wrapper->_childName = [name copy];
    wrapper->_children = @[action];
    return wrapper;
}

+ (instancetype)warpTo:(id)warp duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"warpTo:duration:" text:@"warp geometry is not built in the backport, so the action does nothing"];
}

+ (instancetype)stereoPanTo:(float)pan duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"stereoPanTo:duration:" text:@"stereo audio is not built in the backport, so the action does nothing"];
}

+ (instancetype)stereoPanBy:(float)pan duration:(NSTimeInterval)sec
{
    return [self revenantUnbuiltNamed:@"stereoPanBy:duration:" text:@"stereo audio is not built in the backport, so the action does nothing"];
}

+ (instancetype)speedTo:(CGFloat)speed duration:(NSTimeInterval)sec
{
    RevenantSKChannelSpec specs[1] = {revenant_spec(RevenantSKChannelSpeed, RevenantSKChannelModeAbsolute, speed)};
    return revenant_leaf(sec, specs, 1);
}

+ (instancetype)sequence:(NSArray<SKAction *> *)actions
{
    return revenant_compound(RevenantSKActionKindSequence, actions, 0);
}

+ (instancetype)group:(NSArray<SKAction *> *)actions
{
    return revenant_compound(RevenantSKActionKindGroup, actions, 0);
}

+ (instancetype)repeatAction:(SKAction *)action count:(NSUInteger)count
{
    return revenant_compound(RevenantSKActionKindRepeat, @[action], (NSInteger)count);
}

+ (instancetype)repeatActionForever:(SKAction *)action
{
    return revenant_compound(RevenantSKActionKindRepeat, @[action], -1);
}

- (RevenantSKActionKind)revenantKind { return _kind; }
- (NSUInteger)revenantChannelCount { return _channelCount; }
- (RevenantSKChannelSpec)revenantChannelAtIndex:(NSUInteger)index { return _channels[index]; }
- (NSArray<SKAction *> *)revenantChildren { return _children; }
- (NSInteger)revenantRepeatCount { return _repeatCount; }
- (NSData *)revenantPathPoints { return _pathPoints; }
- (NSData *)revenantPathCumulative { return _pathCumulative; }
- (BOOL)revenantAsOffset { return _asOffset; }
- (BOOL)revenantOrientToPath { return _orientToPath; }
- (NSArray *)revenantTextures { return _textures; }
- (NSTimeInterval)revenantTimePerFrame { return _timePerFrame; }
- (BOOL)revenantRestoresTexture { return _restoresTexture; }
- (NSString *)revenantUnbuiltText { return _unbuiltText; }

- (BOOL)revenantIsInstant
{
    switch (_kind) {
        case RevenantSKActionKindBlock:
        case RevenantSKActionKindHide:
        case RevenantSKActionKindUnhide:
        case RevenantSKActionKindRemove:
        case RevenantSKActionKindTexture:
        case RevenantSKActionKindUnbuilt:
        case RevenantSKActionKindRunOnChild:
            return YES;
        case RevenantSKActionKindChannels:
        case RevenantSKActionKindWait:
        case RevenantSKActionKindCustom:
        case RevenantSKActionKindFollowPath:
        case RevenantSKActionKindAnimate:
            return _duration <= 0;
        default:
            return NO;
    }
}

- (void)revenantPerformInstantOn:(SKNode *)node
{
    switch (_kind) {
        case RevenantSKActionKindBlock:
            _block();
            break;
        case RevenantSKActionKindHide:
            node.hidden = YES;
            break;
        case RevenantSKActionKindUnhide:
            node.hidden = NO;
            break;
        case RevenantSKActionKindRemove:
            [node removeFromParent];
            break;
        case RevenantSKActionKindTexture:
            if ([node isKindOfClass:[SKSpriteNode class]]) {
                SKSpriteNode *sprite = (SKSpriteNode *)node;
                sprite.texture = _texture;
                sprite.size = _texture.size;
            }
            break;
        case RevenantSKActionKindUnbuilt:
            revenant_say_once_for(_unbuiltText, _unbuiltText);
            break;
        case RevenantSKActionKindRunOnChild: {
            SKNode *child = [node childNodeWithName:_childName];
            if (child) {
                RevenantSKRunAction(child, _children.firstObject, nil, nil);
            }
            break;
        }
        default:
            break;
    }
}

- (void)revenantCustomOn:(SKNode *)node elapsed:(CGFloat)elapsed
{
    _customBlock(node, elapsed);
}

- (float)revenantTimingValueAt:(float)fraction
{
    float t = (float)revenant_clamp_unit(fraction);
    if (_timingFunction) {
        return _timingFunction(t);
    }
    switch (_timingMode) {
        case SKActionTimingEaseIn:
            return 2 * t * t - t * t * t;
        case SKActionTimingEaseOut: {
            float u = 1 - t;
            return 1 - (2 * u * u - u * u * u);
        }
        case SKActionTimingEaseInEaseOut:
            return 3 * t * t - 2 * t * t * t;
        default:
            return t;
    }
}

- (NSTimeInterval)duration
{
    switch (_kind) {
        case RevenantSKActionKindSequence: {
            NSTimeInterval total = 0;
            for (SKAction *child in _children) {
                total += child.duration;
            }
            return total;
        }
        case RevenantSKActionKindGroup: {
            NSTimeInterval longest = 0;
            for (SKAction *child in _children) {
                longest = MAX(longest, child.duration);
            }
            return longest;
        }
        case RevenantSKActionKindRepeat:
            return _repeatCount < 0 ? CGFLOAT_MAX : _children.firstObject.duration * _repeatCount;
        default:
            return _duration;
    }
}

- (void)setDuration:(NSTimeInterval)duration
{
    _duration = duration;
}

- (CGFloat)speed { return _speed; }
- (void)setSpeed:(CGFloat)speed { _speed = speed; }

- (SKActionTimingMode)timingMode { return _timingMode; }
- (void)setTimingMode:(SKActionTimingMode)mode { _timingMode = mode; }

- (float (^)(float))timingFunction { return _timingFunction; }
- (void)setTimingFunction:(float (^)(float))function { _timingFunction = [function copy]; }

- (SKAction *)reversedAction
{
    switch (_kind) {
        case RevenantSKActionKindChannels: {
            RevenantSKChannelSpec specs[REVENANT_CHANNEL_CAPACITY];
            for (NSUInteger index = 0; index < _channelCount; index++) {
                specs[index] = revenant_reversed_spec(_channels[index]);
            }
            SKAction *reversed = revenant_leaf(_duration, specs, _channelCount);
            reversed->_speed = _speed;
            reversed->_timingMode = _timingMode;
            reversed->_timingFunction = _timingFunction;
            return reversed;
        }
        case RevenantSKActionKindSequence: {
            NSMutableArray<SKAction *> *children = [NSMutableArray arrayWithCapacity:_children.count];
            for (SKAction *child in [_children reverseObjectEnumerator]) {
                [children addObject:child.reversedAction];
            }
            return revenant_compound(RevenantSKActionKindSequence, children, 0);
        }
        case RevenantSKActionKindGroup: {
            NSMutableArray<SKAction *> *children = [NSMutableArray arrayWithCapacity:_children.count];
            for (SKAction *child in _children) {
                [children addObject:child.reversedAction];
            }
            return revenant_compound(RevenantSKActionKindGroup, children, 0);
        }
        case RevenantSKActionKindRepeat:
            return revenant_compound(RevenantSKActionKindRepeat, @[_children.firstObject.reversedAction], _repeatCount);
        default:
            return [self copy];
    }
}

- (id)copyWithZone:(NSZone *)zone
{
    SKAction *copy = [[[self class] allocWithZone:zone] init];
    copy->_kind = _kind;
    copy->_duration = _duration;
    copy->_speed = _speed;
    copy->_timingMode = _timingMode;
    copy->_timingFunction = _timingFunction;
    copy->_channelCount = _channelCount;
    for (NSUInteger index = 0; index < _channelCount; index++) {
        copy->_channels[index] = _channels[index];
    }
    copy->_children = [_children copy];
    copy->_repeatCount = _repeatCount;
    copy->_block = _block;
    copy->_customBlock = _customBlock;
    copy->_pathPoints = _pathPoints;
    copy->_pathCumulative = _pathCumulative;
    copy->_asOffset = _asOffset;
    copy->_orientToPath = _orientToPath;
    copy->_textures = _textures;
    copy->_timePerFrame = _timePerFrame;
    copy->_restoresTexture = _restoresTexture;
    copy->_texture = _texture;
    copy->_resizes = _resizes;
    copy->_unbuiltText = _unbuiltText;
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _kind = [coder decodeIntegerForKey:@"kind"];
        _duration = [coder decodeDoubleForKey:@"duration"];
        _speed = [coder decodeDoubleForKey:@"speed"];
        _timingMode = [coder decodeIntegerForKey:@"timingMode"];
        _channelCount = MIN((NSUInteger)[coder decodeIntegerForKey:@"channelCount"], REVENANT_CHANNEL_CAPACITY);
        for (NSUInteger index = 0; index < _channelCount; index++) {
            NSString *prefix = [NSString stringWithFormat:@"channel%lu", (unsigned long)index];
            _channels[index].channel = [coder decodeIntegerForKey:[prefix stringByAppendingString:@"Channel"]];
            _channels[index].mode = [coder decodeIntegerForKey:[prefix stringByAppendingString:@"Mode"]];
            _channels[index].value = [coder decodeDoubleForKey:[prefix stringByAppendingString:@"Value"]];
        }
        _children = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [SKAction class], nil] forKey:@"children"] copy];
        _repeatCount = [coder decodeIntegerForKey:@"repeatCount"];
        _pathPoints = [coder decodeObjectOfClass:[NSData class] forKey:@"pathPoints"];
        _pathCumulative = [coder decodeObjectOfClass:[NSData class] forKey:@"pathCumulative"];
        _asOffset = [coder decodeBoolForKey:@"asOffset"];
        _orientToPath = [coder decodeBoolForKey:@"orientToPath"];
        _timePerFrame = [coder decodeDoubleForKey:@"timePerFrame"];
        _restoresTexture = [coder decodeBoolForKey:@"restoresTexture"];
        _resizes = [coder decodeBoolForKey:@"resizes"];
        _unbuiltText = [coder decodeObjectOfClass:[NSString class] forKey:@"unbuiltText"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_kind forKey:@"kind"];
    [coder encodeDouble:_duration forKey:@"duration"];
    [coder encodeDouble:_speed forKey:@"speed"];
    [coder encodeInteger:_timingMode forKey:@"timingMode"];
    [coder encodeInteger:(NSInteger)_channelCount forKey:@"channelCount"];
    for (NSUInteger index = 0; index < _channelCount; index++) {
        NSString *prefix = [NSString stringWithFormat:@"channel%lu", (unsigned long)index];
        [coder encodeInteger:_channels[index].channel forKey:[prefix stringByAppendingString:@"Channel"]];
        [coder encodeInteger:_channels[index].mode forKey:[prefix stringByAppendingString:@"Mode"]];
        [coder encodeDouble:_channels[index].value forKey:[prefix stringByAppendingString:@"Value"]];
    }
    [coder encodeObject:_children forKey:@"children"];
    [coder encodeInteger:_repeatCount forKey:@"repeatCount"];
    [coder encodeObject:_pathPoints forKey:@"pathPoints"];
    [coder encodeObject:_pathCumulative forKey:@"pathCumulative"];
    [coder encodeBool:_asOffset forKey:@"asOffset"];
    [coder encodeBool:_orientToPath forKey:@"orientToPath"];
    [coder encodeDouble:_timePerFrame forKey:@"timePerFrame"];
    [coder encodeBool:_restoresTexture forKey:@"restoresTexture"];
    [coder encodeBool:_resizes forKey:@"resizes"];
    [coder encodeObject:_unbuiltText forKey:@"unbuiltText"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation RevenantSKActionRun {
    SKAction *_action;
    NSString *_key;
    void (^_completion)(void);
    BOOL _removed;
    BOOL _begun;
    BOOL _ignorePause;
    NSInteger _deadFrames;
    NSMutableArray<RevenantSKActionRun *> *_children;
    NSUInteger _index;
    BOOL _deferred;
    NSInteger _remaining;
    RevenantSKActionRun *_repeated;
    BOOL _started;
    BOOL _finished;
    NSTimeInterval _leftover;
    NSTimeInterval _elapsed;
    CGFloat _start[REVENANT_CHANNEL_CAPACITY];
    CGFloat _target[REVENANT_CHANNEL_CAPACITY];
    CGFloat _delta[REVENANT_CHANNEL_CAPACITY];
    float _previousEased;
    CGPoint _origin;
    NSUInteger _pathSegment;
    SKTexture *_startTexture;
}

@synthesize removed = _removed;
@synthesize begun = _begun;
@synthesize ignorePause = _ignorePause;
@synthesize deadFrames = _deadFrames;

- (instancetype)initWithAction:(SKAction *)action key:(NSString *)key completion:(void (^)(void))completion
{
    if ((self = [super init])) {
        _action = action;
        _key = [key copy];
        _completion = [completion copy];
    }
    return self;
}

- (SKAction *)action { return _action; }
- (NSString *)key { return _key; }
- (void (^)(void))completion { return _completion; }
- (BOOL)started { return _started; }
- (BOOL)finishedRun { return _finished; }

- (BOOL)advanceOn:(SKNode *)node by:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover
{
    if (_finished) {
        if (leftover) {
            *leftover = _leftover;
        }
        return YES;
    }
    BOOL done = NO;
    NSTimeInterval rest = dt;
    switch (_action.revenantKind) {
        case RevenantSKActionKindSequence:
            done = [self advanceSequenceOn:node dt:dt leftover:&rest];
            break;
        case RevenantSKActionKindGroup:
            done = [self advanceGroupOn:node dt:dt leftover:&rest];
            break;
        case RevenantSKActionKindRepeat:
            done = [self advanceRepeatOn:node dt:dt leftover:&rest];
            break;
        case RevenantSKActionKindChannels:
        case RevenantSKActionKindWait:
        case RevenantSKActionKindCustom:
        case RevenantSKActionKindFollowPath:
        case RevenantSKActionKindAnimate:
            done = [self advanceTimedOn:node dt:dt leftover:&rest];
            break;
        default:
            if (!_started) {
                _started = YES;
                [_action revenantPerformInstantOn:node];
            }
            done = YES;
            break;
    }
    if (done) {
        _finished = YES;
        _leftover = rest;
        if (leftover) {
            *leftover = rest;
        }
    }
    return done;
}

- (CGFloat)valueOf:(RevenantSKChannel)channel on:(SKNode *)node
{
    SKSpriteNode *sprite = [node isKindOfClass:[SKSpriteNode class]] ? (SKSpriteNode *)node : nil;
    switch (channel) {
        case RevenantSKChannelPositionX:
            return node.position.x;
        case RevenantSKChannelPositionY:
            return node.position.y;
        case RevenantSKChannelRotation:
            return node.zRotation;
        case RevenantSKChannelScaleX:
            return node.xScale;
        case RevenantSKChannelScaleY:
            return node.yScale;
        case RevenantSKChannelAlpha:
            return node.alpha;
        case RevenantSKChannelSpriteWidth:
            return sprite.size.width;
        case RevenantSKChannelSpriteHeight:
            return sprite.size.height;
        case RevenantSKChannelColorRed:
        case RevenantSKChannelColorGreen:
        case RevenantSKChannelColorBlue:
        case RevenantSKChannelColorAlpha: {
            CGFloat rgba[4] = {0, 0, 0, 1};
            if (sprite) {
                revenant_rgba(sprite.color, rgba);
            }
            return rgba[channel - RevenantSKChannelColorRed];
        }
        case RevenantSKChannelBlendFactor:
            return sprite.colorBlendFactor;
        case RevenantSKChannelSpeed:
            return node.speed;
    }
    return 0;
}

- (void)captureChannelsOn:(SKNode *)node
{
    SKAction *action = _action;
    NSUInteger count = action.revenantChannelCount;
    for (NSUInteger index = 0; index < count; index++) {
        RevenantSKChannelSpec spec = [action revenantChannelAtIndex:index];
        CGFloat current = [self valueOf:spec.channel on:node];
        _delta[index] = spec.value;
        _start[index] = current;
        _target[index] = spec.value;
        switch (spec.mode) {
            case RevenantSKChannelModeAbsolute:
                break;
            case RevenantSKChannelModeAbsoluteShortestArc: {
                CGFloat difference = spec.value - current;
                while (difference <= -M_PI) {
                    difference += M_PI * 2;
                }
                while (difference > M_PI) {
                    difference -= M_PI * 2;
                }
                _start[index] = spec.value - difference;
                break;
            }
            case RevenantSKChannelModeRelative:
                _target[index] = current + spec.value;
                break;
            case RevenantSKChannelModeMultiplicative:
                _target[index] = current * spec.value;
                break;
            case RevenantSKChannelModeToSize: {
                SKSpriteNode *sprite = [node isKindOfClass:[SKSpriteNode class]] ? (SKSpriteNode *)node : nil;
                CGFloat size = sprite ? (spec.channel == RevenantSKChannelScaleX ? sprite.size.width : sprite.size.height) : 0;
                CGFloat base = current != 0 ? size / current : 0;
                _target[index] = base != 0 ? spec.value / base : current;
                break;
            }
        }
    }
}

- (void)applyChannelsOn:(SKNode *)node eased:(float)eased step:(float)step
{
    SKAction *action = _action;
    NSUInteger count = action.revenantChannelCount;
    if (count == 0) {
        return;
    }
    CGPoint position = node.position;
    SKSpriteNode *sprite = [node isKindOfClass:[SKSpriteNode class]] ? (SKSpriteNode *)node : nil;
    CGSize size = sprite ? sprite.size : CGSizeZero;
    CGFloat rgba[4] = {0, 0, 0, 1};
    BOOL colorChanged = NO;
    CGFloat blend = sprite ? sprite.colorBlendFactor : 0;
    BOOL blendChanged = NO;
    if (sprite) {
        revenant_rgba(sprite.color, rgba);
    }
    for (NSUInteger index = 0; index < count; index++) {
        RevenantSKChannelSpec spec = [action revenantChannelAtIndex:index];
        CGFloat value = spec.mode == RevenantSKChannelModeRelative
            ? [self valueOf:spec.channel on:node] + _delta[index] * step
            : _start[index] + (_target[index] - _start[index]) * eased;
        switch (spec.channel) {
            case RevenantSKChannelPositionX:
                position.x = value;
                break;
            case RevenantSKChannelPositionY:
                position.y = value;
                break;
            case RevenantSKChannelRotation:
                node.zRotation = value;
                break;
            case RevenantSKChannelScaleX:
                node.xScale = value;
                break;
            case RevenantSKChannelScaleY:
                node.yScale = value;
                break;
            case RevenantSKChannelAlpha:
                node.alpha = value;
                break;
            case RevenantSKChannelSpriteWidth:
                size.width = value;
                break;
            case RevenantSKChannelSpriteHeight:
                size.height = value;
                break;
            case RevenantSKChannelColorRed:
            case RevenantSKChannelColorGreen:
            case RevenantSKChannelColorBlue:
            case RevenantSKChannelColorAlpha:
                rgba[spec.channel - RevenantSKChannelColorRed] = value;
                colorChanged = YES;
                break;
            case RevenantSKChannelBlendFactor:
                blend = value;
                blendChanged = YES;
                break;
            case RevenantSKChannelSpeed:
                node.speed = value;
                break;
        }
    }
    node.position = position;
    if (sprite) {
        if (size.width != sprite.size.width || size.height != sprite.size.height) {
            sprite.size = size;
        }
        if (colorChanged) {
            sprite.color = [SKColor colorWithRed:rgba[0] green:rgba[1] blue:rgba[2] alpha:rgba[3]];
        }
        if (blendChanged) {
            sprite.colorBlendFactor = blend;
        }
    }
}

- (void)applyPathOn:(SKNode *)node eased:(CGFloat)eased
{
    NSData *pointData = _action.revenantPathPoints;
    NSData *cumulativeData = _action.revenantPathCumulative;
    const CGPoint *points = pointData.bytes;
    const CGFloat *cumulative = cumulativeData.bytes;
    NSUInteger count = pointData.length / sizeof(CGPoint);
    if (count == 0) {
        return;
    }
    if (count == 1) {
        node.position = _action.revenantAsOffset ? CGPointMake(_origin.x + points[0].x, _origin.y + points[0].y) : points[0];
        return;
    }
    CGFloat total = cumulative[count - 1];
    CGFloat distance = eased * total;
    CGFloat tolerance = total * 1e-9;
    while (_pathSegment + 2 < count && cumulative[_pathSegment + 1] < distance - tolerance) {
        _pathSegment++;
    }
    CGFloat segmentLength = cumulative[_pathSegment + 1] - cumulative[_pathSegment];
    CGFloat t = segmentLength > 0 ? (distance - cumulative[_pathSegment]) / segmentLength : 0;
    t = revenant_clamp_unit(t);
    CGPoint from = points[_pathSegment];
    CGPoint to = points[_pathSegment + 1];
    CGPoint point = CGPointMake(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t);
    node.position = _action.revenantAsOffset ? CGPointMake(_origin.x + point.x, _origin.y + point.y) : point;
    if (_action.revenantOrientToPath && eased > 0) {
        node.zRotation = atan2(to.y - from.y, to.x - from.x) - M_PI_2;
    }
}

- (void)applyAnimateOn:(SKNode *)node counted:(NSTimeInterval)counted done:(BOOL)done
{
    if (![node isKindOfClass:[SKSpriteNode class]]) {
        return;
    }
    SKSpriteNode *sprite = (SKSpriteNode *)node;
    NSArray *textures = _action.revenantTextures;
    NSUInteger count = textures.count;
    if (count == 0) {
        return;
    }
    if (done && _action.revenantRestoresTexture) {
        sprite.texture = _startTexture;
        return;
    }
    NSTimeInterval perFrame = _action.revenantTimePerFrame;
    NSUInteger index = count - 1;
    if (!done && perFrame > 0) {
        NSUInteger computed = (NSUInteger)floor(counted / perFrame);
        index = MIN(computed, count - 1);
    }
    sprite.texture = textures[index];
}

- (BOOL)advanceTimedOn:(SKNode *)node dt:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover
{
    SKAction *action = _action;
    NSTimeInterval speed = action.speed;
    NSTimeInterval scaled = dt * speed;
    NSTimeInterval duration = action.duration;
    RevenantSKActionKind kind = action.revenantKind;
    if (!_started) {
        _started = YES;
        _elapsed = 0;
        _previousEased = 0;
        _origin = node.position;
        _pathSegment = 0;
        if ([node isKindOfClass:[SKSpriteNode class]]) {
            _startTexture = ((SKSpriteNode *)node).texture;
        }
        [self captureChannelsOn:node];
    }
    _elapsed += scaled;
    BOOL done = duration <= 0 || _elapsed >= duration;
    NSTimeInterval counted = done ? duration : _elapsed;
    CGFloat fraction = duration > 0 ? (CGFloat)(counted / duration) : 1;
    float eased = [action revenantTimingValueAt:(float)fraction];
    float step = eased - _previousEased;
    _previousEased = eased;
    switch (kind) {
        case RevenantSKActionKindChannels:
            [self applyChannelsOn:node eased:eased step:step];
            break;
        case RevenantSKActionKindFollowPath:
            [self applyPathOn:node eased:(action.timingFunction || action.timingMode != SKActionTimingLinear) ? (CGFloat)eased : fraction];
            break;
        case RevenantSKActionKindAnimate:
            [self applyAnimateOn:node counted:counted done:done];
            break;
        case RevenantSKActionKindCustom:
            [action revenantCustomOn:node elapsed:(CGFloat)counted];
            break;
        default:
            break;
    }
    if (!done) {
        return NO;
    }
    if (leftover) {
        *leftover = speed > 0 ? (_elapsed - duration) / speed : 0;
    }
    return YES;
}

- (BOOL)advanceSequenceOn:(SKNode *)node dt:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover
{
    NSTimeInterval speed = _action.speed;
    if (!_started) {
        _started = YES;
        _children = [NSMutableArray arrayWithCapacity:_action.revenantChildren.count];
        for (SKAction *child in _action.revenantChildren) {
            [_children addObject:[[RevenantSKActionRun alloc] initWithAction:child key:nil completion:nil]];
        }
    }
    NSTimeInterval current = dt;
    while (_index < _children.count) {
        RevenantSKActionRun *child = _children[_index];
        if (!child.started && child.action.revenantIsInstant && _index > 0) {
            if (!_deferred) {
                _deferred = YES;
                return NO;
            }
            _deferred = NO;
        }
        NSTimeInterval rest = 0;
        if (![child advanceOn:node by:current * speed leftover:&rest]) {
            return NO;
        }
        current = speed > 0 ? rest / speed : 0;
        _index++;
    }
    *leftover = current;
    return YES;
}

- (BOOL)advanceGroupOn:(SKNode *)node dt:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover
{
    NSTimeInterval speed = _action.speed;
    if (!_started) {
        _started = YES;
        _children = [NSMutableArray arrayWithCapacity:_action.revenantChildren.count];
        for (SKAction *child in _action.revenantChildren) {
            [_children addObject:[[RevenantSKActionRun alloc] initWithAction:child key:nil completion:nil]];
        }
    }
    BOOL all = YES;
    for (RevenantSKActionRun *child in _children) {
        if (child.finishedRun) {
            continue;
        }
        NSTimeInterval rest = 0;
        if ([child advanceOn:node by:dt * speed leftover:&rest]) {
            child->_leftover = speed > 0 ? rest / speed : 0;
        } else {
            all = NO;
        }
    }
    if (!all) {
        return NO;
    }
    NSTimeInterval least = dt;
    BOOL first = YES;
    for (RevenantSKActionRun *child in _children) {
        if (first || child->_leftover < least) {
            least = child->_leftover;
            first = NO;
        }
    }
    *leftover = least;
    return YES;
}

- (BOOL)advanceRepeatOn:(SKNode *)node dt:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover
{
    NSTimeInterval speed = _action.speed;
    SKAction *child = _action.revenantChildren.firstObject;
    if (!_started) {
        _started = YES;
        _remaining = _action.revenantRepeatCount;
        _repeated = [[RevenantSKActionRun alloc] initWithAction:child key:nil completion:nil];
    }
    NSTimeInterval current = dt;
    while (YES) {
        NSTimeInterval rest = 0;
        if (![_repeated advanceOn:node by:current * speed leftover:&rest]) {
            return NO;
        }
        current = speed > 0 ? rest / speed : 0;
        if (_remaining > 0) {
            _remaining--;
            if (_remaining == 0) {
                break;
            }
        }
        _repeated = [[RevenantSKActionRun alloc] initWithAction:child key:nil completion:nil];
        if (_remaining < 0 && child.revenantIsInstant) {
            return NO;
        }
    }
    *leftover = current;
    return YES;
}

@end
