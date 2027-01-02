#import "RevenantSKDraw.h"
#import "RevenantSKPhysics.h"

typedef struct {
    CGPoint corner[4];
} RevenantSKPolygon;

CGAffineTransform RevenantSKSceneTransform(SKScene *scene, CGSize viewSize)
{
    CGFloat width = scene.size.width;
    CGFloat height = scene.size.height;
    if (width <= 0 || height <= 0) {
        return CGAffineTransformMake(0, 0, 0, 0, 0, 0);
    }
    CGFloat sx = viewSize.width / width;
    CGFloat sy = viewSize.height / height;
    CGFloat offsetX = 0;
    CGFloat offsetY = 0;
    if (scene.scaleMode == SKSceneScaleModeAspectFill || scene.scaleMode == SKSceneScaleModeAspectFit) {
        CGFloat scale = scene.scaleMode == SKSceneScaleModeAspectFill ? MAX(sx, sy) : MIN(sx, sy);
        sx = scale;
        sy = scale;
        offsetX = (viewSize.width - width * scale) / 2;
        offsetY = (viewSize.height - height * scale) / 2;
    }
    SKCameraNode *camera = RevenantSKActiveCamera(scene);
    if (camera != nil) {
        CGAffineTransform view = CGAffineTransformMake(sx, 0, 0, sy, viewSize.width / 2, viewSize.height / 2);
        return CGAffineTransformConcat(CGAffineTransformInvert(RevenantSKAbsoluteTransform(camera)), view);
    }
    CGFloat tx = offsetX + scene.anchorPoint.x * width * sx;
    CGFloat ty = offsetY + scene.anchorPoint.y * height * sy;
    return CGAffineTransformMake(sx, 0, 0, sy, tx, ty);
}

SKCameraNode *RevenantSKActiveCamera(SKScene *scene)
{
    SKCameraNode *camera = scene.camera;
    return camera != nil && camera.scene == scene ? camera : nil;
}

static RevenantSKPolygon RevenantSKVisiblePolygon(SKCameraNode *camera, SKScene *scene)
{
    CGFloat halfWidth = scene.size.width / 2;
    CGFloat halfHeight = scene.size.height / 2;
    CGPoint local[4] = {
        CGPointMake(-halfWidth, -halfHeight),
        CGPointMake(halfWidth, -halfHeight),
        CGPointMake(halfWidth, halfHeight),
        CGPointMake(-halfWidth, halfHeight),
    };
    CGAffineTransform absolute = RevenantSKAbsoluteTransform(camera);
    RevenantSKPolygon polygon;
    for (int i = 0; i < 4; i++) {
        polygon.corner[i] = CGPointApplyAffineTransform(local[i], absolute);
    }
    return polygon;
}

static BOOL RevenantSKOwnPolygon(SKNode *node, RevenantSKPolygon *polygon)
{
    if (![node isKindOfClass:[SKSpriteNode class]]) {
        return NO;
    }
    SKSpriteNode *sprite = (SKSpriteNode *)node;
    CGFloat scaleX = sprite.xScale != 0 ? sprite.xScale : 1;
    CGFloat scaleY = sprite.yScale != 0 ? sprite.yScale : 1;
    CGFloat width = sprite.size.width / scaleX;
    CGFloat height = sprite.size.height / scaleY;
    if (!(width > 0 && height > 0)) {
        return NO;
    }
    CGFloat x0 = -sprite.anchorPoint.x * width;
    CGFloat y0 = -sprite.anchorPoint.y * height;
    CGPoint local[4] = {
        CGPointMake(x0, y0),
        CGPointMake(x0 + width, y0),
        CGPointMake(x0 + width, y0 + height),
        CGPointMake(x0, y0 + height),
    };
    CGAffineTransform absolute = RevenantSKAbsoluteTransform(node);
    for (int i = 0; i < 4; i++) {
        polygon->corner[i] = CGPointApplyAffineTransform(local[i], absolute);
    }
    return YES;
}

static BOOL RevenantSKSeparatesOnEdge(const RevenantSKPolygon *edges, int i, const RevenantSKPolygon *a, const RevenantSKPolygon *b)
{
    CGPoint from = edges->corner[i];
    CGPoint to = edges->corner[(i + 1) % 4];
    CGFloat nx = -(to.y - from.y);
    CGFloat ny = to.x - from.x;
    CGFloat minA = CGFLOAT_MAX, maxA = -CGFLOAT_MAX, minB = CGFLOAT_MAX, maxB = -CGFLOAT_MAX;
    for (int k = 0; k < 4; k++) {
        CGFloat pa = a->corner[k].x * nx + a->corner[k].y * ny;
        CGFloat pb = b->corner[k].x * nx + b->corner[k].y * ny;
        minA = MIN(minA, pa);
        maxA = MAX(maxA, pa);
        minB = MIN(minB, pb);
        maxB = MAX(maxB, pb);
    }
    return maxA < minB || maxB < minA;
}

static BOOL RevenantSKPolygonsOverlap(const RevenantSKPolygon *a, const RevenantSKPolygon *b)
{
    for (int i = 0; i < 4; i++) {
        if (RevenantSKSeparatesOnEdge(a, i, a, b) || RevenantSKSeparatesOnEdge(b, i, a, b)) {
            return NO;
        }
    }
    return YES;
}

BOOL RevenantSKCameraContainsNode(SKCameraNode *camera, SKNode *node)
{
    SKScene *scene = camera.scene;
    if (scene == nil || node == nil || node.scene != scene) {
        return NO;
    }
    RevenantSKPolygon own;
    if (!RevenantSKOwnPolygon(node, &own)) {
        return NO;
    }
    RevenantSKPolygon visible = RevenantSKVisiblePolygon(camera, scene);
    return RevenantSKPolygonsOverlap(&visible, &own);
}

static void RevenantSKCollectContained(SKCameraNode *camera, SKNode *parent, NSMutableSet *set)
{
    for (SKNode *child in parent.children) {
        if (RevenantSKCameraContainsNode(camera, child)) {
            [set addObject:child];
        }
        RevenantSKCollectContained(camera, child, set);
    }
}

NSSet *RevenantSKCameraContainedNodes(SKCameraNode *camera)
{
    NSMutableSet *set = [NSMutableSet set];
    SKScene *scene = camera.scene;
    if (scene != nil) {
        RevenantSKCollectContained(camera, scene, set);
    }
    return set;
}

CGPoint RevenantSKScenePointInView(SKScene *scene, CGSize viewSize, CGPoint point)
{
    return CGPointApplyAffineTransform(point, RevenantSKSceneTransform(scene, viewSize));
}

CGPoint RevenantSKViewPointInScene(SKScene *scene, CGSize viewSize, CGPoint point)
{
    return CGPointApplyAffineTransform(point, CGAffineTransformInvert(RevenantSKSceneTransform(scene, viewSize)));
}
