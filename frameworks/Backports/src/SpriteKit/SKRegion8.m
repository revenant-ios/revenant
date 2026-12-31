#if defined(REVENANT_HOST_BUILD)
#define SKRegion RevenantSKRegion
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

typedef NS_ENUM(NSInteger, RevenantRegionKind) {
    RevenantRegionKindInfinite,
    RevenantRegionKindEmpty,
    RevenantRegionKindPath,
    RevenantRegionKindRectangle,
    RevenantRegionKindInverse,
    RevenantRegionKindUnion,
    RevenantRegionKindDifference,
    RevenantRegionKindIntersection,
};

static void revenant_append_element(void *info, const CGPathElement *element)
{
    NSMutableArray *elements = (__bridge NSMutableArray *)info;
    NSInteger count = 0;
    switch (element->type) {
        case kCGPathElementMoveToPoint:
        case kCGPathElementAddLineToPoint:
            count = 1;
            break;
        case kCGPathElementAddQuadCurveToPoint:
            count = 2;
            break;
        case kCGPathElementAddCurveToPoint:
            count = 3;
            break;
        case kCGPathElementCloseSubpath:
            count = 0;
            break;
    }
    NSMutableArray *entry = [NSMutableArray arrayWithObject:@(element->type)];
    for (NSInteger index = 0; index < count; index++) {
        [entry addObject:@(element->points[index].x)];
        [entry addObject:@(element->points[index].y)];
    }
    [elements addObject:entry];
}

static CGPathRef revenant_path_from_elements(NSArray *elements)
{
    CGMutablePathRef path = CGPathCreateMutable();
    for (NSArray *entry in elements) {
        CGPathElementType type = (CGPathElementType)[entry[0] integerValue];
        CGPoint points[3];
        NSUInteger count = (entry.count - 1) / 2;
        for (NSUInteger index = 0; index < count; index++) {
            points[index] = CGPointMake([entry[1 + index * 2] doubleValue], [entry[2 + index * 2] doubleValue]);
        }
        switch (type) {
            case kCGPathElementMoveToPoint:
                CGPathMoveToPoint(path, NULL, points[0].x, points[0].y);
                break;
            case kCGPathElementAddLineToPoint:
                CGPathAddLineToPoint(path, NULL, points[0].x, points[0].y);
                break;
            case kCGPathElementAddQuadCurveToPoint:
                CGPathAddQuadCurveToPoint(path, NULL, points[0].x, points[0].y, points[1].x, points[1].y);
                break;
            case kCGPathElementAddCurveToPoint:
                CGPathAddCurveToPoint(path, NULL, points[0].x, points[0].y, points[1].x, points[1].y, points[2].x, points[2].y);
                break;
            case kCGPathElementCloseSubpath:
                CGPathCloseSubpath(path);
                break;
        }
    }
    return path;
}

@implementation SKRegion {
    RevenantRegionKind _kind;
    CGPathRef _path;
    CGRect _rectangle;
    SKRegion *_first;
    SKRegion *_second;
}

- (void)dealloc
{
    if (_path) {
        CGPathRelease(_path);
    }
}

+ (instancetype)regionWithKind:(RevenantRegionKind)kind
{
    SKRegion *region = [[self alloc] init];
    region->_kind = kind;
    return region;
}

+ (instancetype)infiniteRegion
{
    return [self regionWithKind:RevenantRegionKindInfinite];
}

- (instancetype)init
{
    if ((self = [super init])) {
        _kind = RevenantRegionKindEmpty;
    }
    return self;
}

- (instancetype)initWithRadius:(float)radius
{
    if (radius <= 0) {
        return [self initWithKindOnly:RevenantRegionKindInfinite];
    }
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddEllipseInRect(path, NULL, CGRectMake(-radius, -radius, radius * 2, radius * 2));
    self = [self initWithPath:path];
    CGPathRelease(path);
    return self;
}

- (instancetype)initWithSize:(CGSize)size
{
    if ((self = [super init])) {
        _kind = RevenantRegionKindRectangle;
        _rectangle = CGRectMake(-size.width / 2, -size.height / 2, size.width, size.height);
    }
    return self;
}

- (instancetype)initWithPath:(CGPathRef)path
{
    if ((self = [super init])) {
        _kind = RevenantRegionKindPath;
        _path = CGPathCreateCopy(path);
    }
    return self;
}

- (instancetype)initWithKindOnly:(RevenantRegionKind)kind
{
    if ((self = [super init])) {
        _kind = kind;
    }
    return self;
}

- (CGPathRef)path
{
    return _kind == RevenantRegionKindPath ? _path : NULL;
}

- (instancetype)inverseRegion
{
    SKRegion *region = [SKRegion regionWithKind:RevenantRegionKindInverse];
    region->_first = self;
    return region;
}

- (SKRegion *)combinedWithKind:(RevenantRegionKind)kind region:(SKRegion *)region
{
    SKRegion *result = [SKRegion regionWithKind:kind];
    result->_first = self;
    result->_second = region;
    return result;
}

- (instancetype)regionByUnionWithRegion:(SKRegion *)region
{
    return [self combinedWithKind:RevenantRegionKindUnion region:region];
}

- (instancetype)regionByDifferenceFromRegion:(SKRegion *)region
{
    return [self combinedWithKind:RevenantRegionKindDifference region:region];
}

- (instancetype)regionByIntersectionWithRegion:(SKRegion *)region
{
    return [self combinedWithKind:RevenantRegionKindIntersection region:region];
}

- (BOOL)containsPoint:(CGPoint)point
{
    switch (_kind) {
        case RevenantRegionKindInfinite:
            return YES;
        case RevenantRegionKindEmpty:
            return NO;
        case RevenantRegionKindPath:
            return CGPathContainsPoint(_path, NULL, point, false);
        case RevenantRegionKindRectangle:
            return point.x > CGRectGetMinX(_rectangle) && point.x < CGRectGetMaxX(_rectangle)
                && point.y > CGRectGetMinY(_rectangle) && point.y < CGRectGetMaxY(_rectangle);
        case RevenantRegionKindInverse:
            return ![_first containsPoint:point];
        case RevenantRegionKindUnion:
            return [_first containsPoint:point] || [_second containsPoint:point];
        case RevenantRegionKindDifference:
            return [_first containsPoint:point] && ![_second containsPoint:point];
        case RevenantRegionKindIntersection:
            return [_first containsPoint:point] && [_second containsPoint:point];
    }
    return NO;
}

- (id)copyWithZone:(NSZone *)zone
{
    SKRegion *copy = [[[self class] allocWithZone:zone] initWithKindOnly:_kind];
    copy->_path = _path ? CGPathRetain(_path) : NULL;
    copy->_rectangle = _rectangle;
    copy->_first = _first;
    copy->_second = _second;
    return copy;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _kind = [coder decodeIntegerForKey:@"kind"];
        NSArray *elements = [coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil] forKey:@"pathElements"];
        if (elements) {
            _path = revenant_path_from_elements(elements);
        }
        _rectangle = CGRectMake([coder decodeDoubleForKey:@"rectangleX"], [coder decodeDoubleForKey:@"rectangleY"],
                                [coder decodeDoubleForKey:@"rectangleWidth"], [coder decodeDoubleForKey:@"rectangleHeight"]);
        _first = [coder decodeObjectOfClass:[SKRegion class] forKey:@"first"];
        _second = [coder decodeObjectOfClass:[SKRegion class] forKey:@"second"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_kind forKey:@"kind"];
    if (_kind == RevenantRegionKindPath && _path) {
        NSMutableArray *elements = [NSMutableArray array];
        CGPathApply(_path, (__bridge void *)elements, revenant_append_element);
        [coder encodeObject:elements forKey:@"pathElements"];
    }
    [coder encodeDouble:_rectangle.origin.x forKey:@"rectangleX"];
    [coder encodeDouble:_rectangle.origin.y forKey:@"rectangleY"];
    [coder encodeDouble:_rectangle.size.width forKey:@"rectangleWidth"];
    [coder encodeDouble:_rectangle.size.height forKey:@"rectangleHeight"];
    [coder encodeObject:_first forKey:@"first"];
    [coder encodeObject:_second forKey:@"second"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
