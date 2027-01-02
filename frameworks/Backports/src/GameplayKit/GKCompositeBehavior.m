#import "RevenantGK.h"

@implementation GKCompositeBehavior {
    NSMutableArray<GKBehavior *> *_behaviors;
    NSMutableArray<NSNumber *> *_weights;
}

+ (instancetype)behaviorWithBehaviors:(NSArray<GKBehavior *> *)behaviors
{
    return [self behaviorWithBehaviors:behaviors andWeights:@[]];
}

+ (instancetype)behaviorWithBehaviors:(NSArray<GKBehavior *> *)behaviors andWeights:(NSArray<NSNumber *> *)weights
{
    GKCompositeBehavior *composite = [[self alloc] init];
    for (NSUInteger index = 0; index < [behaviors count]; index++) {
        float weight = index < [weights count] ? [weights[index] floatValue] : 1.0f;
        [composite setWeight:weight forBehavior:behaviors[index]];
    }
    return composite;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _behaviors = [NSMutableArray array];
        _weights = [NSMutableArray array];
    }
    return self;
}

- (NSInteger)behaviorCount
{
    return (NSInteger)[_behaviors count];
}

- (NSUInteger)revenant_indexOfBehavior:(GKBehavior *)behavior
{
    NSUInteger index = 0;
    for (GKBehavior *known in _behaviors) {
        if (known == behavior) {
            return index;
        }
        index++;
    }
    return NSNotFound;
}

- (void)setWeight:(float)weight forBehavior:(GKBehavior *)behavior
{
    if (!behavior) {
        [NSException raise:NSInvalidArgumentException format:@"%@ needs a behaviour", NSStringFromSelector(_cmd)];
    }
    NSUInteger index = [self revenant_indexOfBehavior:behavior];
    if (index == NSNotFound) {
        [_behaviors addObject:behavior];
        [_weights addObject:@(weight)];
    } else {
        _weights[index] = @(weight);
    }
}

- (float)weightForBehavior:(GKBehavior *)behavior
{
    NSUInteger index = behavior ? [self revenant_indexOfBehavior:behavior] : NSNotFound;
    return index == NSNotFound ? 0.0f : [_weights[index] floatValue];
}

- (void)removeBehavior:(GKBehavior *)behavior
{
    if (!behavior) {
        return;
    }
    NSUInteger index = [self revenant_indexOfBehavior:behavior];
    if (index != NSNotFound) {
        [_behaviors removeObjectAtIndex:index];
        [_weights removeObjectAtIndex:index];
    }
}

- (void)removeAllBehaviors
{
    [_behaviors removeAllObjects];
    [_weights removeAllObjects];
}

- (GKBehavior *)objectAtIndexedSubscript:(NSUInteger)idx
{
    return [_behaviors objectAtIndex:idx];
}

- (void)setObject:(NSNumber *)weight forKeyedSubscript:(GKBehavior *)behavior
{
    [self setWeight:[weight floatValue] forBehavior:behavior];
}

- (NSNumber *)objectForKeyedSubscript:(GKBehavior *)behavior
{
    NSUInteger index = behavior ? [self revenant_indexOfBehavior:behavior] : NSNotFound;
    return index == NSNotFound ? nil : _weights[index];
}

- (id)copyWithZone:(NSZone *)zone
{
    GKBehavior *copy = [[GKBehavior allocWithZone:zone] init];
    for (GKGoal *goal in self) {
        [copy setWeight:[self weightForGoal:goal] forGoal:goal];
    }
    return copy;
}

@end
