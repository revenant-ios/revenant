#if defined(REVENANT_HOST_BUILD)
#define SKRange RevenantSKRange
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

@implementation SKRange {
    CGFloat _lowerLimit;
    CGFloat _upperLimit;
}

- (instancetype)init
{
    return [self initWithLowerLimit:-CGFLOAT_MAX upperLimit:CGFLOAT_MAX];
}

- (instancetype)initWithLowerLimit:(CGFloat)lower upperLimit:(CGFloat)upper
{
    if ((self = [super init])) {
        _lowerLimit = lower;
        _upperLimit = upper;
    }
    return self;
}

+ (instancetype)rangeWithLowerLimit:(CGFloat)lower upperLimit:(CGFloat)upper
{
    return [[self alloc] initWithLowerLimit:lower upperLimit:upper];
}

+ (instancetype)rangeWithLowerLimit:(CGFloat)lower
{
    return [self rangeWithLowerLimit:lower upperLimit:CGFLOAT_MAX];
}

+ (instancetype)rangeWithUpperLimit:(CGFloat)upper
{
    return [self rangeWithLowerLimit:-CGFLOAT_MAX upperLimit:upper];
}

+ (instancetype)rangeWithConstantValue:(CGFloat)value
{
    return [self rangeWithLowerLimit:value upperLimit:value];
}

+ (instancetype)rangeWithValue:(CGFloat)value variance:(CGFloat)variance
{
    return [self rangeWithLowerLimit:value - variance upperLimit:value + variance];
}

+ (instancetype)rangeWithNoLimits
{
    return [self rangeWithLowerLimit:-CGFLOAT_MAX upperLimit:CGFLOAT_MAX];
}

- (CGFloat)lowerLimit { return _lowerLimit; }
- (void)setLowerLimit:(CGFloat)limit { _lowerLimit = limit; }

- (CGFloat)upperLimit { return _upperLimit; }
- (void)setUpperLimit:(CGFloat)limit { _upperLimit = limit; }

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithLowerLimit:_lowerLimit upperLimit:_upperLimit];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _lowerLimit = [coder decodeDoubleForKey:@"lowerLimit"];
        _upperLimit = [coder decodeDoubleForKey:@"upperLimit"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeDouble:_lowerLimit forKey:@"lowerLimit"];
    [coder encodeDouble:_upperLimit forKey:@"upperLimit"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
