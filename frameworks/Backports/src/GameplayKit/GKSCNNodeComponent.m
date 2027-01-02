#import "RevenantGK.h"

@implementation GKSCNNodeComponent {
    SCNNode *_node;
}

+ (instancetype)componentWithNode:(SCNNode *)node
{
    return [[self alloc] initWithNode:node];
}

- (instancetype)initWithNode:(SCNNode *)node
{
    self = [super init];
    if (self) {
        _node = node;
    }
    return self;
}

- (SCNNode *)node
{
    return _node;
}

- (id)copyWithZone:(NSZone *)zone
{
    return [[[self class] allocWithZone:zone] initWithNode:_node];
}

- (void)encodeWithCoder:(NSCoder *)coder
{
    [coder encodeObject:_node forKey:@"RevenantGKNode"];
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    return [self initWithNode:[coder decodeObjectOfClass:[SCNNode class] forKey:@"RevenantGKNode"]];
}

@end
