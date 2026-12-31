#if defined(REVENANT_HOST_BUILD)
#define SKConstraint RevenantSKConstraint
#define SKRange RevenantSKRange
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

typedef NS_ENUM(NSInteger, RevenantConstraintKind) {
    RevenantConstraintKindPositionX,
    RevenantConstraintKindPositionY,
    RevenantConstraintKindPositionXY,
    RevenantConstraintKindDistanceToNode,
    RevenantConstraintKindDistanceToPoint,
    RevenantConstraintKindDistanceToPointInNode,
    RevenantConstraintKindZRotation,
    RevenantConstraintKindOrientToNode,
    RevenantConstraintKindOrientToPoint,
    RevenantConstraintKindOrientToPointInNode,
};

static CGAffineTransform revenant_local_transform(SKNode *node)
{
    CGAffineTransform scale = CGAffineTransformMakeScale(node.xScale, node.yScale);
    CGAffineTransform rotation = CGAffineTransformMakeRotation(node.zRotation);
    CGAffineTransform place = CGAffineTransformMakeTranslation(node.position.x, node.position.y);
    return CGAffineTransformConcat(CGAffineTransformConcat(scale, rotation), place);
}

static CGAffineTransform revenant_absolute_transform(SKNode *node)
{
    CGAffineTransform transform = CGAffineTransformIdentity;
    for (SKNode *current = node; current != nil; current = current.parent) {
        transform = CGAffineTransformConcat(transform, revenant_local_transform(current));
    }
    return transform;
}

static CGFloat revenant_clamp_value(CGFloat value, SKRange *range)
{
    if (value < range.lowerLimit) {
        return range.lowerLimit;
    }
    if (value > range.upperLimit) {
        return range.upperLimit;
    }
    return value;
}

static CGFloat revenant_orientation_angle(CGFloat angle)
{
    while (angle < -M_PI_2) {
        angle += M_PI * 2;
    }
    while (angle >= M_PI * 3 / 2) {
        angle -= M_PI * 2;
    }
    return angle;
}

@interface SKConstraint (RevenantDefinition)
- (instancetype)initWithKind:(RevenantConstraintKind)kind ranges:(NSArray<SKRange *> *)ranges hasPoint:(BOOL)hasPoint point:(CGPoint)point node:(SKNode *)node;
@end

@implementation SKConstraint {
    RevenantConstraintKind _kind;
    NSArray<SKRange *> *_ranges;
    BOOL _hasPoint;
    CGPoint _point;
    SKNode *_targetNode;
    BOOL _enabled;
    SKNode *_referenceNode;
}

- (instancetype)init
{
    return [self initWithKind:RevenantConstraintKindZRotation ranges:@[] hasPoint:NO point:CGPointZero node:nil];
}

- (instancetype)initWithKind:(RevenantConstraintKind)kind ranges:(NSArray<SKRange *> *)ranges hasPoint:(BOOL)hasPoint point:(CGPoint)point node:(SKNode *)node
{
    if ((self = [super init])) {
        _kind = kind;
        _ranges = [ranges copy];
        _hasPoint = hasPoint;
        _point = point;
        _targetNode = node;
        _enabled = YES;
    }
    return self;
}

+ (instancetype)positionX:(SKRange *)range
{
    return [[self alloc] initWithKind:RevenantConstraintKindPositionX ranges:@[range] hasPoint:NO point:CGPointZero node:nil];
}

+ (instancetype)positionY:(SKRange *)range
{
    return [[self alloc] initWithKind:RevenantConstraintKindPositionY ranges:@[range] hasPoint:NO point:CGPointZero node:nil];
}

+ (instancetype)positionX:(SKRange *)xRange Y:(SKRange *)yRange
{
    return [[self alloc] initWithKind:RevenantConstraintKindPositionXY ranges:@[xRange, yRange] hasPoint:NO point:CGPointZero node:nil];
}

+ (instancetype)distance:(SKRange *)range toNode:(SKNode *)node
{
    return [[self alloc] initWithKind:RevenantConstraintKindDistanceToNode ranges:@[range] hasPoint:NO point:CGPointZero node:node];
}

+ (instancetype)distance:(SKRange *)range toPoint:(CGPoint)point
{
    return [[self alloc] initWithKind:RevenantConstraintKindDistanceToPoint ranges:@[range] hasPoint:YES point:point node:nil];
}

+ (instancetype)distance:(SKRange *)range toPoint:(CGPoint)point inNode:(SKNode *)node
{
    return [[self alloc] initWithKind:RevenantConstraintKindDistanceToPointInNode ranges:@[range] hasPoint:YES point:point node:node];
}

+ (instancetype)zRotation:(SKRange *)zRange
{
    return [[self alloc] initWithKind:RevenantConstraintKindZRotation ranges:@[zRange] hasPoint:NO point:CGPointZero node:nil];
}

+ (instancetype)orientToNode:(SKNode *)node offset:(SKRange *)radians
{
    return [[self alloc] initWithKind:RevenantConstraintKindOrientToNode ranges:@[radians] hasPoint:NO point:CGPointZero node:node];
}

+ (instancetype)orientToPoint:(CGPoint)point offset:(SKRange *)radians
{
    return [[self alloc] initWithKind:RevenantConstraintKindOrientToPoint ranges:@[radians] hasPoint:YES point:point node:nil];
}

+ (instancetype)orientToPoint:(CGPoint)point inNode:(SKNode *)node offset:(SKRange *)radians
{
    return [[self alloc] initWithKind:RevenantConstraintKindOrientToPointInNode ranges:@[radians] hasPoint:YES point:point node:node];
}

- (BOOL)enabled { return _enabled; }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled; }

- (SKNode *)referenceNode { return _referenceNode; }
- (void)setReferenceNode:(SKNode *)node { _referenceNode = node; }

- (id)copyWithZone:(NSZone *)zone
{
    SKConstraint *copy = [[[self class] allocWithZone:zone] initWithKind:_kind ranges:_ranges hasPoint:_hasPoint point:_point node:_targetNode];
    copy->_enabled = _enabled;
    copy->_referenceNode = _referenceNode;
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _kind = [coder decodeIntegerForKey:@"kind"];
        NSInteger count = [coder decodeIntegerForKey:@"rangeCount"];
        NSMutableArray<SKRange *> *ranges = [NSMutableArray arrayWithCapacity:count];
        for (NSInteger index = 0; index < count; index++) {
            CGFloat lower = [coder decodeDoubleForKey:[NSString stringWithFormat:@"rangeLower%ld", (long)index]];
            CGFloat upper = [coder decodeDoubleForKey:[NSString stringWithFormat:@"rangeUpper%ld", (long)index]];
            [ranges addObject:[SKRange rangeWithLowerLimit:lower upperLimit:upper]];
        }
        _ranges = ranges;
        _hasPoint = [coder decodeBoolForKey:@"hasPoint"];
        _point = CGPointMake([coder decodeDoubleForKey:@"pointX"], [coder decodeDoubleForKey:@"pointY"]);
        _targetNode = [coder decodeObjectOfClass:[SKNode class] forKey:@"targetNode"];
        _enabled = [coder decodeBoolForKey:@"enabled"];
        _referenceNode = [coder decodeObjectOfClass:[SKNode class] forKey:@"referenceNode"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_kind forKey:@"kind"];
    [coder encodeInteger:(NSInteger)_ranges.count forKey:@"rangeCount"];
    [_ranges enumerateObjectsUsingBlock:^(SKRange *range, NSUInteger index, BOOL *stop) {
        [coder encodeDouble:range.lowerLimit forKey:[NSString stringWithFormat:@"rangeLower%lu", (unsigned long)index]];
        [coder encodeDouble:range.upperLimit forKey:[NSString stringWithFormat:@"rangeUpper%lu", (unsigned long)index]];
    }];
    [coder encodeBool:_hasPoint forKey:@"hasPoint"];
    [coder encodeDouble:_point.x forKey:@"pointX"];
    [coder encodeDouble:_point.y forKey:@"pointY"];
    [coder encodeObject:_targetNode forKey:@"targetNode"];
    [coder encodeBool:_enabled forKey:@"enabled"];
    [coder encodeObject:_referenceNode forKey:@"referenceNode"];
}

- (void)revenant_applyToNode:(SKNode *)node
{
    if (!_enabled) {
        return;
    }
    CGAffineTransform parentTransform = node.parent ? revenant_absolute_transform(node.parent) : CGAffineTransformIdentity;
    CGAffineTransform inverseParent = CGAffineTransformInvert(parentTransform);
    switch (_kind) {
        case RevenantConstraintKindPositionX:
        case RevenantConstraintKindPositionY:
        case RevenantConstraintKindPositionXY: {
            CGPoint position = node.position;
            CGPoint clamped = position;
            if (_referenceNode) {
                CGAffineTransform referenceTransform = revenant_absolute_transform(_referenceNode);
                CGPoint scene = CGPointApplyAffineTransform(position, parentTransform);
                CGPoint local = CGPointApplyAffineTransform(scene, CGAffineTransformInvert(referenceTransform));
                local = [self revenant_clampPoint:local];
                scene = CGPointApplyAffineTransform(local, referenceTransform);
                clamped = CGPointApplyAffineTransform(scene, inverseParent);
            } else {
                clamped = [self revenant_clampPoint:position];
            }
            node.position = clamped;
            break;
        }
        case RevenantConstraintKindDistanceToNode:
        case RevenantConstraintKindDistanceToPoint:
        case RevenantConstraintKindDistanceToPointInNode: {
            CGPoint target = [self revenant_targetInParent:inverseParent];
            CGPoint position = node.position;
            CGFloat distance = hypot(position.x - target.x, position.y - target.y);
            if (distance > 0 && _ranges.count > 0) {
                CGFloat limited = revenant_clamp_value(distance, _ranges[0]);
                if (limited != distance) {
                    CGFloat scale = limited / distance;
                    node.position = CGPointMake(target.x + (position.x - target.x) * scale, target.y + (position.y - target.y) * scale);
                }
            }
            break;
        }
        case RevenantConstraintKindZRotation:
            if (_ranges.count > 0) {
                node.zRotation = revenant_clamp_value(node.zRotation, _ranges[0]);
            }
            break;
        case RevenantConstraintKindOrientToNode:
        case RevenantConstraintKindOrientToPoint:
        case RevenantConstraintKindOrientToPointInNode: {
            if (_ranges.count == 0) {
                break;
            }
            CGPoint target = [self revenant_targetInParent:inverseParent];
            CGPoint position = node.position;
            CGFloat angle = revenant_orientation_angle(atan2(target.y - position.y, target.x - position.x));
            SKRange *offset = _ranges[0];
            node.zRotation = revenant_clamp_value(node.zRotation, [SKRange rangeWithLowerLimit:angle + offset.lowerLimit upperLimit:angle + offset.upperLimit]);
            break;
        }
    }
}

- (CGPoint)revenant_clampPoint:(CGPoint)point
{
    if (_kind == RevenantConstraintKindPositionX) {
        point.x = revenant_clamp_value(point.x, _ranges[0]);
    } else if (_kind == RevenantConstraintKindPositionY) {
        point.y = revenant_clamp_value(point.y, _ranges[0]);
    } else {
        point.x = revenant_clamp_value(point.x, _ranges[0]);
        point.y = revenant_clamp_value(point.y, _ranges[1]);
    }
    return point;
}

- (CGPoint)revenant_targetInParent:(CGAffineTransform)inverseParent
{
    switch (_kind) {
        case RevenantConstraintKindDistanceToNode:
        case RevenantConstraintKindOrientToNode: {
            CGPoint origin = CGPointApplyAffineTransform(CGPointZero, revenant_absolute_transform(_targetNode));
            return CGPointApplyAffineTransform(origin, inverseParent);
        }
        case RevenantConstraintKindDistanceToPointInNode:
        case RevenantConstraintKindOrientToPointInNode: {
            CGPoint scene = CGPointApplyAffineTransform(_point, revenant_absolute_transform(_targetNode));
            return CGPointApplyAffineTransform(scene, inverseParent);
        }
        default:
            return _point;
    }
}

+ (BOOL)supportsSecureCoding { return YES; }

@end

@implementation SKNode (RevenantConstraints)

- (void)revenant_applyConstraintsInTree
{
    for (SKConstraint *constraint in self.constraints) {
        [constraint revenant_applyToNode:self];
    }
    for (SKNode *child in self.children) {
        [child revenant_applyConstraintsInTree];
    }
}

@end
