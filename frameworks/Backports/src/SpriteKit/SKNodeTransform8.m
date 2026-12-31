#import "RevenantSpriteKit.h"
#import "RevenantSKPhysics.h"

CGAffineTransform RevenantSKLocalTransform(SKNode *node)
{
    CGAffineTransform scale = CGAffineTransformMakeScale(node.xScale, node.yScale);
    CGAffineTransform rotation = CGAffineTransformMakeRotation(node.zRotation);
    CGAffineTransform place = CGAffineTransformMakeTranslation(node.position.x, node.position.y);
    return CGAffineTransformConcat(CGAffineTransformConcat(scale, rotation), place);
}

CGAffineTransform RevenantSKAbsoluteTransform(SKNode *node)
{
    CGAffineTransform transform = CGAffineTransformIdentity;
    for (SKNode *current = node; current != nil; current = current.parent) {
        transform = CGAffineTransformConcat(transform, RevenantSKLocalTransform(current));
    }
    return transform;
}
