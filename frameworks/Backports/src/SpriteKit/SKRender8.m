#import "RevenantSKDraw.h"
#include <stdlib.h>
#include <string.h>
#include <math.h>
#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
typedef UIColor RevenantSKDrawColor;
#else
#import <AppKit/AppKit.h>
typedef NSColor RevenantSKDrawColor;
#endif

static void RevenantSKColorComponents(RevenantSKDrawColor *color, CGFloat *rgba)
{
    rgba[0] = 1;
    rgba[1] = 1;
    rgba[2] = 1;
    rgba[3] = 0;
    if (color == nil) {
        return;
    }
#if TARGET_OS_IPHONE
    [color getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
#else
    NSColor *rgb = [color colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
    if (rgb != nil) {
        rgba[0] = rgb.redComponent;
        rgba[1] = rgb.greenComponent;
        rgba[2] = rgb.blueComponent;
        rgba[3] = rgb.alphaComponent;
    }
#endif
}

static unsigned char RevenantSKByte(CGFloat value)
{
    if (value <= 0) {
        return 0;
    }
    if (value >= 1) {
        return 255;
    }
    return (unsigned char)(value * 255 + 0.5);
}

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
    CGFloat tx = offsetX + scene.anchorPoint.x * width * sx;
    CGFloat ty = offsetY + scene.anchorPoint.y * height * sy;
    return CGAffineTransformMake(sx, 0, 0, sy, tx, ty);
}

static void RevenantSKEnsure(void **buffer, NSUInteger *capacity, NSUInteger needed, NSUInteger size)
{
    if (needed <= *capacity) {
        return;
    }
    NSUInteger next = *capacity ? *capacity : 64;
    while (next < needed) {
        next *= 2;
    }
    void *grown = realloc(*buffer, next * size);
    if (grown == NULL) {
        abort();
    }
    *buffer = grown;
    *capacity = next;
}

static NSUInteger RevenantSKAxisTiles(size_t length, NSUInteger maximum)
{
    if (maximum == 0 || length <= maximum) {
        return 1;
    }
    size_t step = maximum - 2;
    return (length + step - 1) / step;
}

static void RevenantSKAxisSpan(size_t length, NSUInteger maximum, NSUInteger index, size_t *core0, size_t *core1, size_t *extent0, size_t *extent1)
{
    if (RevenantSKAxisTiles(length, maximum) == 1) {
        *core0 = *extent0 = 0;
        *core1 = *extent1 = length;
        return;
    }
    size_t step = maximum - 2;
    *core0 = index * step;
    *core1 = MIN(length, *core0 + step);
    *extent0 = *core0 > 0 ? *core0 - 1 : 0;
    *extent1 = *core1 < length ? *core1 + 1 : length;
}

static NSUInteger RevenantSKAxisIndex(size_t length, NSUInteger maximum, CGFloat fraction)
{
    NSUInteger count = RevenantSKAxisTiles(length, maximum);
    if (count == 1) {
        return 0;
    }
    size_t pixel = (size_t)MAX(fraction * length, 0);
    NSUInteger index = pixel / (maximum - 2);
    return MIN(index, count - 1);
}

NSUInteger RevenantSKTileCount(size_t width, size_t height, NSUInteger maximum)
{
    return RevenantSKAxisTiles(width, maximum) * RevenantSKAxisTiles(height, maximum);
}

RevenantSKTile RevenantSKTileFor(size_t width, size_t height, NSUInteger maximum, NSUInteger index)
{
    NSUInteger columns = RevenantSKAxisTiles(width, maximum);
    NSUInteger column = index % columns;
    NSUInteger row = index / columns;
    RevenantSKTile tile;
    RevenantSKAxisSpan(width, maximum, column, &tile.coreX0, &tile.coreX1, &tile.extentX0, &tile.extentX1);
    RevenantSKAxisSpan(height, maximum, row, &tile.coreY0, &tile.coreY1, &tile.extentY0, &tile.extentY1);
    return tile;
}

static RevenantSKVertex RevenantSKMakeVertex(CGPoint point, CGPoint uv, CGAffineTransform toView, const unsigned char *colour)
{
    CGPoint p = CGPointApplyAffineTransform(point, toView);
    RevenantSKVertex vertex;
    vertex.x = (float)p.x;
    vertex.y = (float)p.y;
    vertex.u = (float)uv.x;
    vertex.v = (float)uv.y;
    vertex.r = colour[0];
    vertex.g = colour[1];
    vertex.b = colour[2];
    vertex.a = colour[3];
    return vertex;
}

static void RevenantSKPushQuad(RevenantSKDrawList *list, CGPoint p[4], CGPoint uv[4], CGAffineTransform toView, const unsigned char *colour, SKTexture *texture, CGImageRef image, SKBlendMode blend, CGFloat z, NSUInteger tile)
{
    RevenantSKEnsure((void **)&list->quads, &list->quadCapacity, list->quadCount + 1, sizeof(RevenantSKQuad));
    RevenantSKQuad *quad = &list->quads[list->quadCount++];
    quad->z = (float)z;
    quad->sequence = list->sequence++;
    quad->texture = texture;
    quad->image = image;
    quad->blendMode = blend;
    quad->tile = tile;
    quad->vertices[0] = RevenantSKMakeVertex(p[0], uv[0], toView, colour);
    quad->vertices[1] = RevenantSKMakeVertex(p[1], uv[1], toView, colour);
    quad->vertices[2] = RevenantSKMakeVertex(p[2], uv[2], toView, colour);
    quad->vertices[3] = RevenantSKMakeVertex(p[0], uv[0], toView, colour);
    quad->vertices[4] = RevenantSKMakeVertex(p[2], uv[2], toView, colour);
    quad->vertices[5] = RevenantSKMakeVertex(p[3], uv[3], toView, colour);
}

static CGPoint RevenantSKBilinear(CGPoint corner[2][2], CGFloat a, CGFloat b)
{
    CGFloat w00 = (1 - a) * (1 - b), w10 = a * (1 - b), w01 = (1 - a) * b, w11 = a * b;
    return CGPointMake(w00 * corner[0][0].x + w10 * corner[1][0].x + w01 * corner[0][1].x + w11 * corner[1][1].x,
                       w00 * corner[0][0].y + w10 * corner[1][0].y + w01 * corner[0][1].y + w11 * corner[1][1].y);
}

static void RevenantSKAddQuad(RevenantSKDrawList *list, CGPoint p[4], CGPoint uv[4], CGAffineTransform toView, const unsigned char *colour, SKTexture *texture, CGImageRef image, SKBlendMode blend, CGFloat z)
{
    CGImageRef source = image != NULL ? image : RevenantSKTextureImage(texture);
    size_t width = source != NULL ? CGImageGetWidth(source) : 0;
    size_t height = source != NULL ? CGImageGetHeight(source) : 0;
    if (RevenantSKTileCount(width, height, list->maximumTexture) <= 1) {
        RevenantSKPushQuad(list, p, uv, toView, colour, texture, image, blend, z, 0);
        return;
    }
    CGFloat umin = uv[0].x, umax = uv[0].x, vmin = uv[0].y, vmax = uv[0].y;
    for (int k = 1; k < 4; k++) {
        umin = MIN(umin, uv[k].x);
        umax = MAX(umax, uv[k].x);
        vmin = MIN(vmin, uv[k].y);
        vmax = MAX(vmax, uv[k].y);
    }
    if (umax <= umin || vmax <= vmin) {
        NSUInteger column = RevenantSKAxisIndex(width, list->maximumTexture, umin);
        NSUInteger row = RevenantSKAxisIndex(height, list->maximumTexture, vmin);
        NSUInteger columns = RevenantSKAxisTiles(width, list->maximumTexture);
        RevenantSKPushQuad(list, p, uv, toView, colour, texture, image, blend, z, row * columns + column);
        return;
    }
    CGPoint corner[2][2];
    CGFloat midU = (umin + umax) / 2, midV = (vmin + vmax) / 2;
    for (int k = 0; k < 4; k++) {
        corner[uv[k].x > midU][uv[k].y > midV] = p[k];
    }
    NSUInteger columns = RevenantSKAxisTiles(width, list->maximumTexture);
    NSUInteger rows = RevenantSKAxisTiles(height, list->maximumTexture);
    for (NSUInteger row = 0; row < rows; row++) {
        for (NSUInteger column = 0; column < columns; column++) {
            NSUInteger index = row * columns + column;
            RevenantSKTile tile = RevenantSKTileFor(width, height, list->maximumTexture, index);
            CGFloat a0 = MAX(umin, (CGFloat)tile.coreX0 / width), a1 = MIN(umax, (CGFloat)tile.coreX1 / width);
            CGFloat b0 = MAX(vmin, (CGFloat)tile.coreY0 / height), b1 = MIN(vmax, (CGFloat)tile.coreY1 / height);
            if (a1 <= a0 || b1 <= b0) {
                continue;
            }
            CGPoint sp[4] = {
                RevenantSKBilinear(corner, (a0 - umin) / (umax - umin), (b0 - vmin) / (vmax - vmin)),
                RevenantSKBilinear(corner, (a0 - umin) / (umax - umin), (b1 - vmin) / (vmax - vmin)),
                RevenantSKBilinear(corner, (a1 - umin) / (umax - umin), (b1 - vmin) / (vmax - vmin)),
                RevenantSKBilinear(corner, (a1 - umin) / (umax - umin), (b0 - vmin) / (vmax - vmin)),
            };
            CGPoint suv[4] = {CGPointMake(a0, b0), CGPointMake(a0, b1), CGPointMake(a1, b1), CGPointMake(a1, b0)};
            RevenantSKPushQuad(list, sp, suv, toView, colour, texture, image, blend, z, index);
        }
    }
}

static void RevenantSKEmitSprite(RevenantSKDrawList *list, SKSpriteNode *sprite, CGAffineTransform abs, CGFloat alpha, CGFloat z, CGAffineTransform toView)
{
    CGFloat scaleX = sprite.xScale != 0 ? sprite.xScale : 1;
    CGFloat scaleY = sprite.yScale != 0 ? sprite.yScale : 1;
    CGFloat width = sprite.size.width / scaleX;
    CGFloat height = sprite.size.height / scaleY;
    CGPoint anchor = sprite.anchorPoint;
    CGFloat x0 = -anchor.x * width;
    CGFloat y0 = -anchor.y * height;
    SKTexture *texture = sprite.texture;
    CGFloat colour[4];
    RevenantSKColorComponents(sprite.color, colour);
    CGFloat total = alpha;
    CGFloat mix[3];
    if (texture == nil) {
        total = alpha * colour[3];
        mix[0] = colour[0];
        mix[1] = colour[1];
        mix[2] = colour[2];
    } else {
        CGFloat factor = sprite.colorBlendFactor;
        mix[0] = (1 - factor) + factor * colour[0];
        mix[1] = (1 - factor) + factor * colour[1];
        mix[2] = (1 - factor) + factor * colour[2];
    }
    unsigned char bytes[4] = {RevenantSKByte(mix[0] * total), RevenantSKByte(mix[1] * total), RevenantSKByte(mix[2] * total), RevenantSKByte(total)};
    CGRect rect = texture != nil ? texture.textureRect : CGRectMake(0, 0, 1, 1);
    CGRect centre = sprite.centerRect;
    CGAffineTransform spriteToView = CGAffineTransformConcat(abs, toView);
    if (centre.origin.x == 0 && centre.origin.y == 0 && centre.size.width == 1 && centre.size.height == 1) {
        CGPoint p[4] = {CGPointMake(x0, y0), CGPointMake(x0, y0 + height), CGPointMake(x0 + width, y0 + height), CGPointMake(x0 + width, y0)};
        CGPoint uv[4] = {
            CGPointMake(rect.origin.x, 1 - rect.origin.y),
            CGPointMake(rect.origin.x, 1 - (rect.origin.y + rect.size.height)),
            CGPointMake(rect.origin.x + rect.size.width, 1 - (rect.origin.y + rect.size.height)),
            CGPointMake(rect.origin.x + rect.size.width, 1 - rect.origin.y),
        };
        RevenantSKAddQuad(list, p, uv, spriteToView, bytes, texture, NULL, sprite.blendMode, z);
        return;
    }
    CGSize textureSize = texture != nil ? texture.size : CGSizeMake(width, height);
    BOOL natural = sprite.xScale == 1 && sprite.yScale == 1;
    CGFloat unitX = natural ? textureSize.width : width / scaleX;
    CGFloat unitY = natural ? textureSize.height : height / scaleY;
    CGFloat cornerLeft = centre.origin.x * unitX;
    CGFloat cornerRight = (1 - centre.origin.x - centre.size.width) * unitX;
    CGFloat cornerBottom = centre.origin.y * unitY;
    CGFloat cornerTop = (1 - centre.origin.y - centre.size.height) * unitY;
    CGFloat px[4] = {x0, x0 + cornerLeft, x0 + width - cornerRight, x0 + width};
    CGFloat py[4] = {y0, y0 + cornerBottom, y0 + height - cornerTop, y0 + height};
    CGFloat fx[4] = {0, centre.origin.x, centre.origin.x + centre.size.width, 1};
    CGFloat fy[4] = {0, centre.origin.y, centre.origin.y + centre.size.height, 1};
    CGFloat tu[4], tv[4];
    for (int i = 0; i < 4; i++) {
        tu[i] = rect.origin.x + fx[i] * rect.size.width;
        tv[i] = rect.origin.y + fy[i] * rect.size.height;
    }
    for (int cy = 0; cy < 3; cy++) {
        for (int cx = 0; cx < 3; cx++) {
            CGPoint p[4] = {
                CGPointMake(px[cx], py[cy]),
                CGPointMake(px[cx], py[cy + 1]),
                CGPointMake(px[cx + 1], py[cy + 1]),
                CGPointMake(px[cx + 1], py[cy]),
            };
            CGPoint uv[4] = {
                CGPointMake(tu[cx], 1 - tv[cy]),
                CGPointMake(tu[cx], 1 - tv[cy + 1]),
                CGPointMake(tu[cx + 1], 1 - tv[cy + 1]),
                CGPointMake(tu[cx + 1], 1 - tv[cy]),
            };
            RevenantSKAddQuad(list, p, uv, spriteToView, bytes, texture, NULL, sprite.blendMode, z);
        }
    }
}

static void RevenantSKEmitRaster(RevenantSKDrawList *list, SKNode *node, CGAffineTransform abs, CGFloat alpha, CGFloat z, CGAffineTransform toView)
{
    CGAffineTransform full = CGAffineTransformConcat(abs, toView);
    CGFloat pixelsX = hypot(full.a, full.b);
    CGFloat pixelsY = hypot(full.c, full.d);
    RevenantSKRasterCache *cache = RevenantSKRasterFor(node, pixelsX, pixelsY);
    if (cache.texture == nil) {
        return;
    }
    CGPoint origin = CGPointApplyAffineTransform(CGPointZero, full);
    CGAffineTransform snapped = CGAffineTransformConcat(full, CGAffineTransformMakeTranslation(round(origin.x) - origin.x, round(origin.y) - origin.y));
    CGRect r = cache.rect;
    CGFloat minX = CGRectGetMinX(r), maxX = CGRectGetMaxX(r), minY = CGRectGetMinY(r), maxY = CGRectGetMaxY(r);
    CGPoint p[4] = {CGPointMake(minX, minY), CGPointMake(minX, maxY), CGPointMake(maxX, maxY), CGPointMake(maxX, minY)};
    CGPoint uv[4] = {CGPointMake(0, 1), CGPointMake(0, 0), CGPointMake(1, 0), CGPointMake(1, 1)};
    unsigned char bytes[4] = {RevenantSKByte(alpha), RevenantSKByte(alpha), RevenantSKByte(alpha), RevenantSKByte(alpha)};
    SKBlendMode blend = SKBlendModeAlpha;
    if ([node isKindOfClass:[SKLabelNode class]]) {
        blend = ((SKLabelNode *)node).blendMode;
    } else {
        blend = ((SKShapeNode *)node).blendMode;
    }
    RevenantSKAddQuad(list, p, uv, snapped, bytes, cache.texture, cache.image, blend, z);
}

static void RevenantSKVisit(RevenantSKDrawList *list, SKNode *node, CGAffineTransform parent, CGFloat alpha, CGFloat z, CGAffineTransform toView)
{
    if (node.hidden) {
        return;
    }
    CGFloat nodeAlpha = alpha * node.alpha;
    if (nodeAlpha <= 0) {
        return;
    }
    CGFloat cosine = cos(node.zRotation);
    CGFloat sine = sin(node.zRotation);
    CGAffineTransform local = CGAffineTransformMake(node.xScale * cosine, node.xScale * sine,
                                                   -node.yScale * sine, node.yScale * cosine,
                                                   node.position.x, node.position.y);
    CGAffineTransform abs = CGAffineTransformConcat(local, parent);
    CGFloat nodeZ = z + node.zPosition;
    if ([node isKindOfClass:[SKSpriteNode class]]) {
        RevenantSKEmitSprite(list, (SKSpriteNode *)node, abs, nodeAlpha, nodeZ, toView);
    }
    else if ([node isKindOfClass:[SKLabelNode class]] || [node isKindOfClass:[SKShapeNode class]]) {
        RevenantSKEmitRaster(list, node, abs, nodeAlpha, nodeZ, toView);
    }
    for (SKNode *child in node.children) {
        RevenantSKVisit(list, child, abs, nodeAlpha, nodeZ, toView);
    }
}

static int RevenantSKCompareQuads(const void *a, const void *b)
{
    const RevenantSKQuad *qa = *(RevenantSKQuad *const *)a;
    const RevenantSKQuad *qb = *(RevenantSKQuad *const *)b;
    if (qa->z != qb->z) {
        return qa->z < qb->z ? -1 : 1;
    }
    if (qa->sequence != qb->sequence) {
        return qa->sequence < qb->sequence ? -1 : 1;
    }
    return 0;
}

void RevenantSKDrawListBuild(RevenantSKDrawList *list, SKScene *scene, CGSize viewSize, NSUInteger maximumTexture)
{
    list->quadCount = 0;
    list->sequence = 0;
    list->vertexCount = 0;
    list->runCount = 0;
    list->maximumTexture = maximumTexture;
    CGAffineTransform toView = RevenantSKSceneTransform(scene, viewSize);
    for (SKNode *child in scene.children) {
        RevenantSKVisit(list, child, CGAffineTransformIdentity, 1, 0, toView);
    }
    RevenantSKEnsure((void **)&list->sorted, &list->sortedCapacity, list->quadCount, sizeof(RevenantSKQuad *));
    for (NSUInteger i = 0; i < list->quadCount; i++) {
        list->sorted[i] = &list->quads[i];
    }
    qsort(list->sorted, list->quadCount, sizeof(RevenantSKQuad *), RevenantSKCompareQuads);
    RevenantSKEnsure((void **)&list->vertices, &list->vertexCapacity, list->quadCount * 6, sizeof(RevenantSKVertex));
    RevenantSKEnsure((void **)&list->runs, &list->runCapacity, list->quadCount, sizeof(RevenantSKRun));
    for (NSUInteger i = 0; i < list->quadCount; i++) {
        RevenantSKQuad *quad = list->sorted[i];
        memcpy(&list->vertices[list->vertexCount], quad->vertices, sizeof(quad->vertices));
        RevenantSKRun *last = list->runCount > 0 ? &list->runs[list->runCount - 1] : NULL;
        if (last != NULL && last->texture == quad->texture && last->image == quad->image && last->blendMode == quad->blendMode && last->tile == quad->tile) {
            last->count += 6;
        } else {
            RevenantSKRun next;
            next.texture = quad->texture;
            next.image = quad->image;
            next.blendMode = quad->blendMode;
            next.tile = quad->tile;
            next.first = list->vertexCount;
            next.count = 6;
            list->runs[list->runCount++] = next;
        }
        list->vertexCount += 6;
    }
}

void RevenantSKDrawListFree(RevenantSKDrawList *list)
{
    free(list->vertices);
    free(list->runs);
    free(list->quads);
    free(list->sorted);
    memset(list, 0, sizeof(*list));
}
