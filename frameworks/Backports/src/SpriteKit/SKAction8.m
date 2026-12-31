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
@package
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
    copy->_childName = _childName;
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
        _childName = [coder decodeObjectOfClass:[NSString class] forKey:@"childName"];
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
    [coder encodeObject:_childName forKey:@"childName"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

typedef struct RevenantSKStep {
    __unsafe_unretained SKAction *action;
    struct RevenantSKStep *children;
    NSUInteger childCount;
    NSUInteger index;
    NSInteger remaining;
    BOOL deferred;
    BOOL started;
    BOOL finished;
    NSTimeInterval leftover;
    NSTimeInterval elapsed;
    CGFloat start[REVENANT_CHANNEL_CAPACITY];
    CGFloat target[REVENANT_CHANNEL_CAPACITY];
    float previousEased;
    CGPoint origin;
    NSUInteger pathSegment;
    CFTypeRef startTexture;
} RevenantSKStep;

static void revenant_step_reset(RevenantSKStep *step)
{
    step->index = 0;
    step->deferred = NO;
    step->started = NO;
    step->finished = NO;
    if (step->startTexture) {
        CFRelease(step->startTexture);
        step->startTexture = NULL;
    }
    for (NSUInteger index = 0; index < step->childCount; index++) {
        revenant_step_reset(&step->children[index]);
    }
}

static void revenant_step_destroy(RevenantSKStep *step)
{
    if (step->startTexture) {
        CFRelease(step->startTexture);
    }
    for (NSUInteger index = 0; index < step->childCount; index++) {
        revenant_step_destroy(&step->children[index]);
    }
    free(step->children);
}

static void revenant_step_children(RevenantSKStep *step)
{
    if (step->children) {
        return;
    }
    CFArrayRef children = (__bridge CFArrayRef)step->action->_children;
    CFIndex count = children ? CFArrayGetCount(children) : 0;
    if (count == 0) {
        return;
    }
    step->children = calloc((size_t)count, sizeof(RevenantSKStep));
    step->childCount = (NSUInteger)count;
    for (CFIndex index = 0; index < count; index++) {
        step->children[index].action = (__bridge SKAction *)CFArrayGetValueAtIndex(children, index);
    }
}

static BOOL revenant_is_instant(__unsafe_unretained SKAction *action)
{
    switch (action->_kind) {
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
            return action->_duration <= 0;
        default:
            return NO;
    }
}

static float revenant_eased(__unsafe_unretained SKAction *action, float fraction)
{
    float t = (float)revenant_clamp_unit(fraction);
    if (action->_timingFunction) {
        return action->_timingFunction(t);
    }
    switch (action->_timingMode) {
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

static __unsafe_unretained SKSpriteNode *revenant_sprite(__unsafe_unretained SKNode *node)
{
    return [node isKindOfClass:[SKSpriteNode class]] ? (SKSpriteNode *)node : nil;
}

static CGFloat revenant_channel_value(RevenantSKChannel channel, __unsafe_unretained SKNode *node)
{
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
            return revenant_sprite(node).size.width;
        case RevenantSKChannelSpriteHeight:
            return revenant_sprite(node).size.height;
        case RevenantSKChannelColorRed:
        case RevenantSKChannelColorGreen:
        case RevenantSKChannelColorBlue:
        case RevenantSKChannelColorAlpha: {
            CGFloat rgba[4] = {0, 0, 0, 1};
            SKSpriteNode *sprite = revenant_sprite(node);
            if (sprite) {
                revenant_rgba(sprite.color, rgba);
            }
            return rgba[channel - RevenantSKChannelColorRed];
        }
        case RevenantSKChannelBlendFactor:
            return revenant_sprite(node).colorBlendFactor;
        case RevenantSKChannelSpeed:
            return node.speed;
    }
    return 0;
}

static void revenant_capture_channels(RevenantSKStep *step, __unsafe_unretained SKNode *node)
{
    __unsafe_unretained SKAction *action = step->action;
    for (NSUInteger index = 0; index < action->_channelCount; index++) {
        RevenantSKChannelSpec spec = action->_channels[index];
        CGFloat current = revenant_channel_value(spec.channel, node);
        step->start[index] = current;
        step->target[index] = spec.value;
        switch (spec.mode) {
            case RevenantSKChannelModeAbsolute:
            case RevenantSKChannelModeRelative:
                break;
            case RevenantSKChannelModeAbsoluteShortestArc: {
                CGFloat difference = spec.value - current;
                while (difference <= -M_PI) {
                    difference += M_PI * 2;
                }
                while (difference > M_PI) {
                    difference -= M_PI * 2;
                }
                step->start[index] = spec.value - difference;
                break;
            }
            case RevenantSKChannelModeMultiplicative:
                step->target[index] = current * spec.value;
                break;
            case RevenantSKChannelModeToSize: {
                CGSize size = revenant_sprite(node).size;
                CGFloat side = spec.channel == RevenantSKChannelScaleX ? size.width : size.height;
                CGFloat base = current != 0 ? side / current : 0;
                step->target[index] = base != 0 ? spec.value / base : current;
                break;
            }
        }
    }
}

static void revenant_apply_channels(RevenantSKStep *step, __unsafe_unretained SKNode *node, float eased, float advance)
{
    __unsafe_unretained SKAction *action = step->action;
    CGPoint position = CGPointZero;
    CGSize size = CGSizeZero;
    CGFloat rgba[4] = {0, 0, 0, 1};
    BOOL placed = NO;
    BOOL sized = NO;
    BOOL colored = NO;
    for (NSUInteger index = 0; index < action->_channelCount; index++) {
        RevenantSKChannelSpec spec = action->_channels[index];
        CGFloat value = spec.mode == RevenantSKChannelModeRelative
            ? revenant_channel_value(spec.channel, node) + spec.value * advance
            : step->start[index] + (step->target[index] - step->start[index]) * eased;
        switch (spec.channel) {
            case RevenantSKChannelPositionX:
            case RevenantSKChannelPositionY:
                if (!placed) {
                    placed = YES;
                    position = node.position;
                }
                if (spec.channel == RevenantSKChannelPositionX) {
                    position.x = value;
                } else {
                    position.y = value;
                }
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
            case RevenantSKChannelSpriteHeight:
                if (!sized) {
                    sized = YES;
                    size = revenant_sprite(node).size;
                }
                if (spec.channel == RevenantSKChannelSpriteWidth) {
                    size.width = value;
                } else {
                    size.height = value;
                }
                break;
            case RevenantSKChannelColorRed:
            case RevenantSKChannelColorGreen:
            case RevenantSKChannelColorBlue:
            case RevenantSKChannelColorAlpha:
                if (!colored) {
                    colored = YES;
                    SKSpriteNode *sprite = revenant_sprite(node);
                    if (sprite) {
                        revenant_rgba(sprite.color, rgba);
                    }
                }
                rgba[spec.channel - RevenantSKChannelColorRed] = value;
                break;
            case RevenantSKChannelBlendFactor:
                revenant_sprite(node).colorBlendFactor = value;
                break;
            case RevenantSKChannelSpeed:
                node.speed = value;
                break;
        }
    }
    if (placed) {
        node.position = position;
    }
    if (sized) {
        revenant_sprite(node).size = size;
    }
    if (colored) {
        revenant_sprite(node).color = [SKColor colorWithRed:rgba[0] green:rgba[1] blue:rgba[2] alpha:rgba[3]];
    }
}

static void revenant_apply_path(RevenantSKStep *step, __unsafe_unretained SKNode *node, CGFloat eased)
{
    __unsafe_unretained SKAction *action = step->action;
    CFDataRef pointData = (__bridge CFDataRef)action->_pathPoints;
    CFDataRef cumulativeData = (__bridge CFDataRef)action->_pathCumulative;
    NSUInteger count = pointData ? (NSUInteger)CFDataGetLength(pointData) / sizeof(CGPoint) : 0;
    if (count == 0) {
        return;
    }
    const CGPoint *points = (const CGPoint *)CFDataGetBytePtr(pointData);
    CGPoint origin = action->_asOffset ? step->origin : CGPointZero;
    if (count == 1) {
        node.position = CGPointMake(origin.x + points[0].x, origin.y + points[0].y);
        return;
    }
    const CGFloat *cumulative = (const CGFloat *)CFDataGetBytePtr(cumulativeData);
    CGFloat total = cumulative[count - 1];
    CGFloat distance = eased * total;
    CGFloat tolerance = total * 1e-9;
    while (step->pathSegment + 2 < count && cumulative[step->pathSegment + 1] < distance - tolerance) {
        step->pathSegment++;
    }
    NSUInteger segment = step->pathSegment;
    CGFloat length = cumulative[segment + 1] - cumulative[segment];
    CGFloat t = revenant_clamp_unit(length > 0 ? (distance - cumulative[segment]) / length : 0);
    CGPoint from = points[segment];
    CGPoint to = points[segment + 1];
    node.position = CGPointMake(origin.x + (from.x + (to.x - from.x) * t), origin.y + (from.y + (to.y - from.y) * t));
    if (action->_orientToPath && eased > 0) {
        node.zRotation = atan2(to.y - from.y, to.x - from.x) - M_PI_2;
    }
}

static void revenant_apply_textures(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval counted, BOOL done)
{
    __unsafe_unretained SKAction *action = step->action;
    __unsafe_unretained SKSpriteNode *sprite = revenant_sprite(node);
    NSUInteger count = action->_textures.count;
    if (!sprite || count == 0) {
        return;
    }
    if (done && action->_restoresTexture) {
        sprite.texture = (__bridge SKTexture *)step->startTexture;
        return;
    }
    NSUInteger index = count - 1;
    if (!done && action->_timePerFrame > 0) {
        index = MIN((NSUInteger)floor(counted / action->_timePerFrame), count - 1);
    }
    sprite.texture = action->_textures[index];
}

static BOOL revenant_advance(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover);

static BOOL revenant_advance_timed(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover)
{
    __unsafe_unretained SKAction *action = step->action;
    NSTimeInterval speed = action->_speed;
    NSTimeInterval duration = action->_duration;
    RevenantSKActionKind kind = action->_kind;
    if (!step->started) {
        step->started = YES;
        step->elapsed = 0;
        step->previousEased = 0;
        step->pathSegment = 0;
        if (kind == RevenantSKActionKindFollowPath) {
            step->origin = node.position;
        } else if (kind == RevenantSKActionKindAnimate) {
            step->startTexture = CFBridgingRetain(revenant_sprite(node).texture);
        } else if (kind == RevenantSKActionKindChannels) {
            revenant_capture_channels(step, node);
        }
    }
    step->elapsed += dt * speed;
    BOOL done = duration <= 0 || step->elapsed >= duration;
    NSTimeInterval counted = done ? duration : step->elapsed;
    CGFloat fraction = duration > 0 ? (CGFloat)(counted / duration) : 1;
    switch (kind) {
        case RevenantSKActionKindChannels: {
            float eased = revenant_eased(action, (float)fraction);
            float advance = eased - step->previousEased;
            step->previousEased = eased;
            revenant_apply_channels(step, node, eased, advance);
            break;
        }
        case RevenantSKActionKindFollowPath: {
            BOOL linear = !action->_timingFunction && action->_timingMode == SKActionTimingLinear;
            revenant_apply_path(step, node, linear ? fraction : (CGFloat)revenant_eased(action, (float)fraction));
            break;
        }
        case RevenantSKActionKindAnimate:
            revenant_apply_textures(step, node, counted, done);
            break;
        case RevenantSKActionKindCustom:
            action->_customBlock(node, (CGFloat)counted);
            break;
        default:
            break;
    }
    if (!done) {
        return NO;
    }
    *leftover = speed > 0 ? (step->elapsed - duration) / speed : 0;
    return YES;
}

static BOOL revenant_advance_sequence(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover)
{
    NSTimeInterval speed = step->action->_speed;
    NSTimeInterval current = dt;
    while (step->index < step->childCount) {
        RevenantSKStep *child = &step->children[step->index];
        if (step->index > 0 && !child->started && revenant_is_instant(child->action)) {
            if (!step->deferred) {
                step->deferred = YES;
                return NO;
            }
            step->deferred = NO;
        }
        NSTimeInterval rest = 0;
        if (!revenant_advance(child, node, current * speed, &rest)) {
            return NO;
        }
        current = speed > 0 ? rest / speed : 0;
        step->index++;
    }
    *leftover = current;
    return YES;
}

static BOOL revenant_advance_group(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover)
{
    NSTimeInterval speed = step->action->_speed;
    BOOL all = YES;
    for (NSUInteger index = 0; index < step->childCount; index++) {
        RevenantSKStep *child = &step->children[index];
        if (child->finished) {
            continue;
        }
        NSTimeInterval rest = 0;
        if (revenant_advance(child, node, dt * speed, &rest)) {
            child->leftover = speed > 0 ? rest / speed : 0;
        } else {
            all = NO;
        }
    }
    if (!all) {
        return NO;
    }
    NSTimeInterval least = dt;
    for (NSUInteger index = 0; index < step->childCount; index++) {
        if (index == 0 || step->children[index].leftover < least) {
            least = step->children[index].leftover;
        }
    }
    *leftover = least;
    return YES;
}

static BOOL revenant_advance_repeat(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover)
{
    NSTimeInterval speed = step->action->_speed;
    NSTimeInterval current = dt;
    RevenantSKStep *child = step->children;
    while (child) {
        NSTimeInterval given = current * speed;
        NSTimeInterval rest = 0;
        if (!revenant_advance(child, node, given, &rest)) {
            return NO;
        }
        current = speed > 0 ? rest / speed : 0;
        if (step->remaining > 0) {
            step->remaining--;
            if (step->remaining == 0) {
                break;
            }
        }
        revenant_step_reset(child);
        if (step->remaining <= 0 && rest >= given) {
            return NO;
        }
    }
    *leftover = current;
    return YES;
}

static BOOL revenant_advance(RevenantSKStep *step, __unsafe_unretained SKNode *node, NSTimeInterval dt, NSTimeInterval *leftover)
{
    if (step->finished) {
        *leftover = step->leftover;
        return YES;
    }
    __unsafe_unretained SKAction *action = step->action;
    BOOL done = NO;
    NSTimeInterval rest = dt;
    switch (action->_kind) {
        case RevenantSKActionKindSequence:
        case RevenantSKActionKindGroup:
        case RevenantSKActionKindRepeat:
            if (!step->started) {
                step->started = YES;
                step->remaining = action->_repeatCount;
                revenant_step_children(step);
            }
            done = action->_kind == RevenantSKActionKindSequence ? revenant_advance_sequence(step, node, dt, &rest)
                : action->_kind == RevenantSKActionKindGroup ? revenant_advance_group(step, node, dt, &rest)
                                                             : revenant_advance_repeat(step, node, dt, &rest);
            break;
        case RevenantSKActionKindChannels:
        case RevenantSKActionKindWait:
        case RevenantSKActionKindCustom:
        case RevenantSKActionKindFollowPath:
        case RevenantSKActionKindAnimate:
            done = revenant_advance_timed(step, node, dt, &rest);
            break;
        default:
            step->started = YES;
            [action revenantPerformInstantOn:node];
            done = YES;
            break;
    }
    if (done) {
        step->finished = YES;
        step->leftover = rest;
        *leftover = rest;
    }
    return done;
}

@implementation RevenantSKActionRun {
@package
    RevenantSKStep _step;
}

- (instancetype)initWithAction:(SKAction *)action key:(NSString *)key completion:(void (^)(void))completion
{
    if ((self = [super init])) {
        _action = action;
        _key = [key copy];
        _completion = [completion copy];
        _step.action = action;
    }
    return self;
}

- (void)dealloc
{
    revenant_step_destroy(&_step);
}

@end

BOOL RevenantSKAdvanceRun(__unsafe_unretained RevenantSKActionRun *run, __unsafe_unretained SKNode *node, NSTimeInterval dt)
{
    NSTimeInterval leftover = 0;
    return revenant_advance(&run->_step, node, dt, &leftover);
}
