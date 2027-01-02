#import "RevenantGK.h"

@implementation GKSKNodeComponent {
    SKNode *_node;
}

+ (instancetype)componentWithNode:(SKNode *)node
{
    return [[self alloc] initWithNode:node];
}

- (instancetype)initWithNode:(SKNode *)node
{
    self = [super init];
    if (self) {
        _node = node;
    }
    return self;
}

- (SKNode *)node
{
    return _node;
}

- (void)setNode:(SKNode *)node
{
    _node = node;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithNode:[_node copy]];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_node forKey:@"RevenantGKNode"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithNode:[coder decodeObjectOfClass:[SKNode class] forKey:@"RevenantGKNode"]];
}

@end
