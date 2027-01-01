#if defined(REVENANT_HOST_BUILD)
#define SKKeyframeSequence RevenantSKKeyframeSequence
#endif

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <TargetConditionals.h>
#import <SpriteKit/SpriteKit.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
typedef UIColor RevenantKeyframeColor;
#else
#import <AppKit/AppKit.h>
typedef NSColor RevenantKeyframeColor;
#endif

static NSString *const RevenantKeyframeValueMessage = @"SKKeyframeSequence values must be either SKColors or NSNumbers";
static NSString *const RevenantKeyframeSplineMessage = @"SKKeyframeSequence: SKInterpolationModeSpline is not implemented by the backport";

static BOOL RevenantKeyframeIsSupported(id value)
{
    return [value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[RevenantKeyframeColor class]];
}

static BOOL RevenantKeyframeRGBA(id color, CGFloat *rgba)
{
#if TARGET_OS_IPHONE
    return [color getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
#else
    NSColor *converted = [color colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
    if (converted == nil) {
        return NO;
    }
    [converted getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
    return YES;
#endif
}

static id RevenantKeyframeMix(id from, id to, float fraction)
{
    if (!RevenantKeyframeIsSupported(from) || !RevenantKeyframeIsSupported(to)) {
        NSLog(@"%@", RevenantKeyframeValueMessage);
        return nil;
    }
    if ([from isKindOfClass:[NSNumber class]] && [to isKindOfClass:[NSNumber class]]) {
        float a = [from floatValue];
        float b = [to floatValue];
        return @(a + (b - a) * fraction);
    }
    CGFloat start[4];
    CGFloat end[4];
    if (![from isKindOfClass:[RevenantKeyframeColor class]] || ![to isKindOfClass:[RevenantKeyframeColor class]]
        || !RevenantKeyframeRGBA(from, start) || !RevenantKeyframeRGBA(to, end)) {
        NSLog(@"%@", RevenantKeyframeValueMessage);
        return nil;
    }
    CGFloat red = start[0] + (end[0] - start[0]) * fraction;
    CGFloat green = start[1] + (end[1] - start[1]) * fraction;
    CGFloat blue = start[2] + (end[2] - start[2]) * fraction;
    CGFloat alpha = start[3] + (end[3] - start[3]) * fraction;
#if TARGET_OS_IPHONE
    return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
#else
    return [NSColor colorWithDeviceRed:red green:green blue:blue alpha:alpha];
#endif
}

static void RevenantKeyframeCheckIndex(NSUInteger index, NSUInteger count)
{
    if (index >= count) {
        [NSException raise:NSRangeException format:@"index %lu is beyond the %lu keyframes", (unsigned long)index, (unsigned long)count];
    }
}

static void RevenantKeyframeCheckValues(NSArray *values)
{
    for (id value in values) {
        if (!RevenantKeyframeIsSupported(value)) {
            NSLog(@"%@", RevenantKeyframeValueMessage);
            return;
        }
    }
}

@implementation SKKeyframeSequence {
    NSMutableArray *_values;
    NSMutableArray *_times;
    SKInterpolationMode _interpolationMode;
    SKRepeatMode _repeatMode;
}

@synthesize interpolationMode = _interpolationMode;
@synthesize repeatMode = _repeatMode;

+ (BOOL)supportsSecureCoding
{
    return YES;
}

- (instancetype)init
{
    return [self initWithCapacity:0];
}

- (instancetype)initWithKeyframeValues:(NSArray *)values times:(NSArray<NSNumber *> *)times
{
    if (values.count != times.count) {
        [NSException raise:NSInvalidArgumentException format:@"SKKeyframeSequence needs as many times as values (%lu values, %lu times)",
            (unsigned long)values.count, (unsigned long)times.count];
    }
    self = [super init];
    if (self) {
        _values = [values mutableCopy];
        _times = [times mutableCopy];
        RevenantKeyframeCheckValues(_values);
        _interpolationMode = SKInterpolationModeLinear;
        _repeatMode = SKRepeatModeClamp;
    }
    return self;
}

- (instancetype)initWithCapacity:(NSUInteger)numItems
{
    self = [self initWithKeyframeValues:@[] times:@[]];
    if (self) {
        _values = [NSMutableArray arrayWithCapacity:numItems];
        _times = [NSMutableArray arrayWithCapacity:numItems];
    }
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super init];
    if (self) {
        NSSet *classes = [NSSet setWithObjects:[NSArray class], [NSNumber class], [RevenantKeyframeColor class], nil];
        _values = [[coder decodeObjectOfClasses:classes forKey:@"_values"] mutableCopy];
        _times = [[coder decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil] forKey:@"_times"] mutableCopy];
        _interpolationMode = [coder decodeIntegerForKey:@"_interpolationMode"];
        _repeatMode = [coder decodeIntegerForKey:@"_repeatMode"];
        if (_values == nil || _times == nil || _values.count != _times.count) {
            return nil;
        }
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeInteger:_interpolationMode forKey:@"_interpolationMode"];
    [coder encodeInteger:_repeatMode forKey:@"_repeatMode"];
    [coder encodeObject:_times forKey:@"_times"];
    [coder encodeObject:_values forKey:@"_values"];
}

- (id)copyWithZone:(NSZone *)zone
{
    SKKeyframeSequence *copy = [[[self class] allocWithZone:zone] initWithCapacity:_values.count];
    copy->_values = [_values mutableCopy];
    copy->_times = [_times mutableCopy];
    return copy;
}

- (NSUInteger)count
{
    return _values.count;
}

- (void)addKeyframeValue:(id)value time:(CGFloat)time
{
    if (!RevenantKeyframeIsSupported(value)) {
        NSLog(@"%@", RevenantKeyframeValueMessage);
    }
    [_values addObject:value];
    [_times addObject:@((float)time)];
}

- (void)removeLastKeyframe
{
    [_values removeLastObject];
    [_times removeLastObject];
}

- (void)removeKeyframeAtIndex:(NSUInteger)index
{
    RevenantKeyframeCheckIndex(index, _values.count);
    [_values removeObjectAtIndex:index];
    [_times removeObjectAtIndex:index];
}

- (void)setKeyframeValue:(id)value forIndex:(NSUInteger)index
{
    RevenantKeyframeCheckIndex(index, _values.count);
    if (!RevenantKeyframeIsSupported(value)) {
        NSLog(@"%@", RevenantKeyframeValueMessage);
    }
    _values[index] = value;
}

- (void)setKeyframeTime:(CGFloat)time forIndex:(NSUInteger)index
{
    RevenantKeyframeCheckIndex(index, _times.count);
    _times[index] = @((float)time);
}

- (void)setKeyframeValue:(id)value time:(CGFloat)time forIndex:(NSUInteger)index
{
    [self setKeyframeValue:value forIndex:index];
    [self setKeyframeTime:time forIndex:index];
}

- (id)getKeyframeValueForIndex:(NSUInteger)index
{
    RevenantKeyframeCheckIndex(index, _values.count);
    return _values[index];
}

- (CGFloat)getKeyframeTimeForIndex:(NSUInteger)index
{
    RevenantKeyframeCheckIndex(index, _times.count);
    return [_times[index] doubleValue];
}

- (id)sampleAtTime:(CGFloat)time
{
    NSUInteger count = _values.count;
    if (count == 0) {
        return nil;
    }
    if (_interpolationMode == SKInterpolationModeSpline) {
        [NSException raise:NSInvalidArgumentException format:@"%@", RevenantKeyframeSplineMessage];
    }
    if (_repeatMode == SKRepeatModeLoop) {
        CGFloat period = [_times[count - 1] doubleValue];
        if (period > 0) {
            time = time - floor(time / period) * period;
        }
    }
    NSUInteger next = 0;
    while (next < count && [_times[next] doubleValue] <= time) {
        next++;
    }
    if (next == 0) {
        return _values[0];
    }
    if (next == count) {
        return _values[count - 1];
    }
    if (_interpolationMode == SKInterpolationModeStep) {
        return _values[next - 1];
    }
    float from = [_times[next - 1] floatValue];
    float to = [_times[next] floatValue];
    return RevenantKeyframeMix(_values[next - 1], _values[next], ((float)time - from) / (to - from));
}

@end
