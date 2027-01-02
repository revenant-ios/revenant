#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import <AppKit/AppKit.h>
#if defined(REVENANT_CAMERA_BACKPORT)
#import "RevenantSKDraw.h"
#endif

#if defined(REVENANT_CAMERA_BACKPORT)
#define CAMERA_CONTAINS(camera, node) RevenantSKCameraContainsNode(camera, node)
#define CAMERA_CONTAINED(camera) RevenantSKCameraContainedNodes(camera)
#define SCENE_TO_VIEW(scene, view, viewSize, point) RevenantSKScenePointInView(scene, viewSize, point)
#define VIEW_TO_SCENE(scene, view, viewSize, point) RevenantSKViewPointInScene(scene, viewSize, point)
#else
#define CAMERA_CONTAINS(camera, node) [camera containsNode:node]
#define CAMERA_CONTAINED(camera) [camera containedNodeSet]
#define SCENE_TO_VIEW(scene, view, viewSize, point) [scene convertPointToView:point]
#define VIEW_TO_SCENE(scene, view, viewSize, point) [scene convertPointFromView:point]
#endif

static SKSpriteNode *Sprite(CGFloat x, CGFloat y, CGFloat w, CGFloat h, NSString *name)
{
    SKSpriteNode *s = [SKSpriteNode spriteNodeWithColor:[NSColor whiteColor] size:CGSizeMake(w, h)];
    s.anchorPoint = CGPointMake(0, 0);
    s.position = CGPointMake(x, y);
    s.name = name;
    return s;
}

static BOOL Contains(SKScene *scene, SKCameraNode *camera, CGFloat x, CGFloat y, CGFloat w, CGFloat h)
{
    SKSpriteNode *n = Sprite(x, y, w, h, @"probe");
    [scene addChild:n];
    BOOL r = CAMERA_CONTAINS(camera, n);
    [n removeFromParent];
    return r;
}

static void Bisect(const char *label, SKScene *scene, SKCameraNode *camera, CGFloat lo, CGFloat hi, BOOL loIn, int axis)
{
    for (int i = 0; i < 48; i++) {
        CGFloat mid = (lo + hi) / 2;
        BOOL in = axis == 0 ? Contains(scene, camera, mid, 40, 0.001, 0.001) : Contains(scene, camera, 40, mid, 0.001, 0.001);
        if (in == loIn) lo = mid; else hi = mid;
    }
    printf("boundary %s %.3f\n", label, (lo + hi) / 2);
}

static SKScene *Scene(CGSize size, SKSceneScaleMode mode, CGPoint anchor)
{
    SKScene *scene = [SKScene sceneWithSize:size];
    scene.scaleMode = mode;
    scene.anchorPoint = anchor;
    return scene;
}

static void Inside(const char *label, SKScene *scene, SKCameraNode *camera, NSArray *nodes)
{
    for (SKNode *node in nodes) {
        printf("contains %s %s %d\n", label, [node.name UTF8String], CAMERA_CONTAINS(camera, node));
    }
}

static void Configure(SKScene *scene, SKCameraNode *camera, CGPoint position, CGFloat xScale, CGFloat yScale, CGFloat rotation, BOOL inScene)
{
    camera.position = position;
    camera.xScale = xScale;
    camera.yScale = yScale;
    camera.zRotation = rotation;
    scene.camera = camera;
    if (inScene && camera.parent == nil) {
        [scene addChild:camera];
    }
}

static void Convert(const char *label, SKScene *scene, CGSize viewSize, NSArray *points)
{
#if !defined(REVENANT_CAMERA_BACKPORT)
    SKView *view = [[SKView alloc] initWithFrame:NSMakeRect(0, 0, viewSize.width, viewSize.height)];
    [view presentScene:scene];
#else
    SKView *view = nil;
#endif
    for (NSValue *value in points) {
        CGPoint p = value.pointValue;
        CGPoint v = SCENE_TO_VIEW(scene, view, viewSize, p);
        CGPoint back = VIEW_TO_SCENE(scene, view, viewSize, v);
        printf("convert %s scene %g %g view %.4f %.4f back %.4f %.4f\n", label, p.x, p.y, v.x, v.y, back.x, back.y);
    }
}

static NSArray *Points(CGFloat a, CGFloat b, CGFloat c, CGFloat d)
{
    return @[[NSValue valueWithPoint:NSMakePoint(a, b)], [NSValue valueWithPoint:NSMakePoint(c, d)], [NSValue valueWithPoint:NSMakePoint(10, 90)]];
}

int main(void)
{
    @autoreleasepool {
        CGSize square = CGSizeMake(100, 100);
        NSArray *grid = @[
            Sprite(20, 20, 10, 10, @"inside"), Sprite(0, 0, 10, 10, @"corner"), Sprite(-30, -30, 10, 10, @"far below"),
            Sprite(95, 95, 10, 10, @"straddle top right"), Sprite(120, 40, 10, 10, @"right of view"),
            Sprite(-5, 50, 10, 10, @"left straddle"), Sprite(50, 120, 10, 10, @"top out"), Sprite(50, 200, 10, 10, @"top far"),
            Sprite(30, 30, 0, 0, @"zero size"), Sprite(45, 45, 0.5, 60, @"thin tall"),
        ];
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, YES);
            for (SKNode *n in grid) [scene addChild:n];
            printf("set centre 50 50 scale 1: count %lu\n", (unsigned long)CAMERA_CONTAINED(camera).count);
            Inside("centred", scene, camera, grid);
            Bisect("centred left", scene, camera, -200, 40, NO, 0);
            Bisect("centred right", scene, camera, 40, 300, YES, 0);
            Bisect("centred bottom", scene, camera, -200, 40, NO, 1);
            Bisect("centred top", scene, camera, 40, 300, YES, 1);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(20, 30), 1.5, 1.5, 0.3, YES);
            for (SKNode *n in grid) [scene addChild:n];
            Inside("moved rotated zoomed", scene, camera, grid);
            Bisect("rotated zoomed left", scene, camera, -200, 40, NO, 0);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 2, 1, M_PI / 2, YES);
            for (SKNode *n in grid) [scene addChild:n];
            Inside("non-uniform quarter turn", scene, camera, grid);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointMake(0.5, 0.5));
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointZero, 1, 1, 0, YES);
            for (SKNode *n in grid) [scene addChild:n];
            Inside("anchor half camera origin", scene, camera, grid);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, YES);
            SKSpriteNode *hud = Sprite(-40, -40, 10, 10, @"hud at camera corner");
            [camera addChild:hud];
            SKSpriteNode *hudFar = Sprite(200, 200, 10, 10, @"hud far");
            [camera addChild:hudFar];
            for (SKNode *n in grid) [scene addChild:n];
            Inside("hud", scene, camera, @[hud, hudFar]);
            printf("set hud count %lu\n", (unsigned long)CAMERA_CONTAINED(camera).count);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, NO);
            SKSpriteNode *n = Sprite(50, 50, 10, 10, @"camera not in scene");
            [scene addChild:n];
            Inside("camera outside scene", scene, camera, @[n]);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, YES);
            SKNode *parent = [SKNode node];
            parent.position = CGPointMake(30, 30);
            parent.zRotation = 0.7;
            parent.xScale = 1.5;
            parent.yScale = 1.5;
            [scene addChild:parent];
            SKSpriteNode *child = Sprite(10, 0, 10, 10, @"child under parent");
            [parent addChild:child];
            SKSpriteNode *rotated = Sprite(-45, -45, 10, 10, @"diamond at corner");
            rotated.zRotation = M_PI / 4;
            rotated.anchorPoint = CGPointMake(0.5, 0.5);
            [scene addChild:rotated];
            Inside("under parent", scene, camera, @[child, rotated]);
            printf("set parent count %lu\n", (unsigned long)CAMERA_CONTAINED(camera).count);
        }
        {
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, YES);
            SKSpriteNode *hidden = Sprite(50, 50, 10, 10, @"hidden");
            hidden.hidden = YES;
            [scene addChild:hidden];
            SKSpriteNode *transparent = Sprite(50, 50, 10, 10, @"transparent");
            transparent.alpha = 0;
            [scene addChild:transparent];
            SKSpriteNode *detached = Sprite(50, 50, 10, 10, @"detached");
            SKNode *plain = [SKNode node];
            plain.position = CGPointMake(50, 50);
            plain.name = @"plain node";
            [scene addChild:plain];
            Inside("flags", scene, camera, @[hidden, transparent, detached, plain]);
            printf("set flags count %lu\n", (unsigned long)CAMERA_CONTAINED(camera).count);
        }
        {
            CGSize view = CGSizeMake(200, 100);
            SKScene *scene = Scene(square, SKSceneScaleModeAspectFit, CGPointMake(0, 0));
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointMake(50, 50), 1, 1, 0, YES);
            Convert("aspect fit centred", scene, view, Points(0, 0, 100, 100));
            Configure(scene, camera, CGPointMake(20, 30), 2, 2, 0.5, YES);
            Convert("aspect fit moved", scene, view, Points(0, 0, 100, 100));
        }
        {
            CGSize view = CGSizeMake(200, 100);
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointMake(0.5, 0.5));
            SKCameraNode *camera = [SKCameraNode node];
            Configure(scene, camera, CGPointZero, 1, 1, 0, YES);
            Convert("fill anchor half camera zero", scene, view, Points(0, 0, 50, 50));
            Configure(scene, camera, CGPointMake(30, 60), 1.5, 0.5, -0.4, YES);
            Convert("fill moved", scene, view, Points(0, 0, 50, 50));
        }
        {
            CGSize view = CGSizeMake(100, 100);
            SKScene *scene = Scene(square, SKSceneScaleModeFill, CGPointZero);
            Convert("no camera", scene, view, Points(0, 0, 50, 50));
        }
    }
    return 0;
}
