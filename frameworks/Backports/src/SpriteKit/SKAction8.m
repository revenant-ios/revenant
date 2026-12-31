#if defined(REVENANT_HOST_BUILD)
#define SKAction RevenantSKAction
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKActions.h"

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
            break;
    }
    return spec;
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
    RevenantSKChannelSpec _channels[2];
    NSUInteger _channelCount;
    NSArray<SKAction *> *_children;
    NSInteger _repeatCount;
    void (^_block)(void);
    void (^_customBlock)(SKNode *, CGFloat);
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
    for (NSUInteger index = 0; index < count && index < 2; index++) {
        action->_channels[index] = specs[index];
    }
    action->_channelCount = count;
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
    NSTimeInterval extra = range > 0 ? (NSTimeInterval)arc4random_uniform(1000000) / 1000000.0 * range : 0;
    return revenant_leaf(sec + extra, NULL, 0);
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

- (BOOL)revenantIsInstant
{
    switch (_kind) {
        case RevenantSKActionKindBlock:
        case RevenantSKActionKindHide:
        case RevenantSKActionKindUnhide:
        case RevenantSKActionKindRemove:
            return YES;
        case RevenantSKActionKindChannels:
        case RevenantSKActionKindWait:
        case RevenantSKActionKindCustom:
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
            RevenantSKChannelSpec specs[2];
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
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _kind = [coder decodeIntegerForKey:@"kind"];
        _duration = [coder decodeDoubleForKey:@"duration"];
        _speed = [coder decodeDoubleForKey:@"speed"];
        _timingMode = [coder decodeIntegerForKey:@"timingMode"];
        _channelCount = [coder decodeIntegerForKey:@"channelCount"];
        for (NSUInteger index = 0; index < _channelCount && index < 2; index++) {
            NSString *prefix = [NSString stringWithFormat:@"channel%lu", (unsigned long)index];
            _channels[index].channel = [coder decodeIntegerForKey:[prefix stringByAppendingString:@"Channel"]];
            _channels[index].mode = [coder decodeIntegerForKey:[prefix stringByAppendingString:@"Mode"]];
            _channels[index].value = [coder decodeDoubleForKey:[prefix stringByAppendingString:@"Value"]];
        }
        _children = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [SKAction class], nil] forKey:@"children"] copy];
        _repeatCount = [coder decodeIntegerForKey:@"repeatCount"];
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
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation RevenantSKActionRun {
    SKAction *_action;
    NSString *_key;
    void (^_completion)(void);
    BOOL _removed;
    NSMutableArray<RevenantSKActionRun *> *_children;
    NSUInteger _index;
    BOOL _deferred;
    NSInteger _remaining;
    RevenantSKActionRun *_repeated;
    BOOL _started;
    BOOL _finished;
    NSTimeInterval _leftover;
    NSTimeInterval _elapsed;
    CGFloat _start[2];
    CGFloat _target[2];
    CGFloat _delta[2];
    float _previousEased;
}

@synthesize removed = _removed;

- (instancetype)initWithAction:(SKAction *)action key:(NSString *)key completion:(void (^)(void))completion
{
    if ((self = [super init])) {
        _action = action;
        _key = [key copy];
        _completion = [completion copy];
    }
    return self;
}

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
        case RevenantSKActionKindCustom:
            done = [self advanceTimedOn:node dt:dt leftover:&rest custom:YES];
            break;
        case RevenantSKActionKindChannels:
        case RevenantSKActionKindWait:
            done = [self advanceTimedOn:node dt:dt leftover:&rest custom:NO];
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

- (BOOL)advanceTimedOn:(SKNode *)node dt:(NSTimeInterval)dt leftover:(NSTimeInterval *)leftover custom:(BOOL)custom
{
    SKAction *action = _action;
    NSTimeInterval speed = action.speed;
    NSTimeInterval scaled = dt * speed;
    NSTimeInterval duration = action.duration;
    if (!_started) {
        _started = YES;
        _elapsed = 0;
        _previousEased = 0;
        NSUInteger count = action.revenantChannelCount;
        for (NSUInteger index = 0; index < count; index++) {
            RevenantSKChannelSpec spec = [action revenantChannelAtIndex:index];
            CGFloat current = [self valueOf:spec.channel on:node];
            _start[index] = current;
            _delta[index] = spec.value;
            switch (spec.mode) {
                case RevenantSKChannelModeAbsolute:
                    _target[index] = spec.value;
                    break;
                case RevenantSKChannelModeRelative:
                    _target[index] = current + spec.value;
                    break;
                case RevenantSKChannelModeMultiplicative:
                    _target[index] = current * spec.value;
                    break;
            }
        }
    }
    _elapsed += scaled;
    BOOL done = duration <= 0 || _elapsed >= duration;
    NSTimeInterval counted = done ? duration : _elapsed;
    CGFloat fraction = duration > 0 ? (CGFloat)(counted / duration) : 1;
    float eased = [action revenantTimingValueAt:(float)fraction];
    float step = eased - _previousEased;
    _previousEased = eased;
    NSUInteger count = action.revenantChannelCount;
    if (count > 0) {
        CGPoint position = node.position;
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
            }
        }
        node.position = position;
    }
    if (custom) {
        [action revenantCustomOn:node elapsed:(CGFloat)counted];
    }
    if (!done) {
        return NO;
    }
    if (leftover) {
        *leftover = speed > 0 ? (_elapsed - duration) / speed : 0;
    }
    return YES;
}

- (CGFloat)valueOf:(RevenantSKChannel)channel on:(SKNode *)node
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
    }
    return 0;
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

- (SKAction *)action { return _action; }
- (NSString *)key { return _key; }
- (void (^)(void))completion { return _completion; }
- (BOOL)started { return _started; }
- (BOOL)finishedRun { return _finished; }

@end
