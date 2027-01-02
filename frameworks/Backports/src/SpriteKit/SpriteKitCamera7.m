#import "RevenantSpriteKit.h"
#import "RevenantSKDraw.h"

@implementation SKCameraNode

- (BOOL)containsNode:(SKNode *)node
{
    return RevenantSKCameraContainsNode(self, node);
}

- (NSSet *)containedNodeSet
{
    return RevenantSKCameraContainedNodes(self);
}

@end
