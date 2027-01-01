#if defined(REVENANT_HOST_BUILD)
#define SKReachConstraints RevenantSKReachConstraints
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

@implementation SKReachConstraints {
    CGFloat _lowerAngleLimit;
    CGFloat _upperAngleLimit;
}

- (instancetype)init
{
    return [self initWithLowerAngleLimit:0 upperAngleLimit:M_PI * 2];
}

- (instancetype)initWithLowerAngleLimit:(CGFloat)lowerAngleLimit upperAngleLimit:(CGFloat)upperAngleLimit
{
    if ((self = [super init])) {
        _lowerAngleLimit = lowerAngleLimit;
        _upperAngleLimit = upperAngleLimit;
    }
    return self;
}

- (CGFloat)lowerAngleLimit { return _lowerAngleLimit; }
- (void)setLowerAngleLimit:(CGFloat)limit { _lowerAngleLimit = limit; }

- (CGFloat)upperAngleLimit { return _upperAngleLimit; }
- (void)setUpperAngleLimit:(CGFloat)limit { _upperAngleLimit = limit; }

- (instancetype)initWithCoder:(NSCoder *)coder
{
    if ((self = [super init])) {
        _lowerAngleLimit = [coder decodeDoubleForKey:@"lowerAngleLimit"];
        _upperAngleLimit = [coder decodeDoubleForKey:@"upperAngleLimit"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeDouble:_lowerAngleLimit forKey:@"lowerAngleLimit"];
    [coder encodeDouble:_upperAngleLimit forKey:@"upperAngleLimit"];
}

+ (BOOL)supportsSecureCoding { return YES; }

@end
