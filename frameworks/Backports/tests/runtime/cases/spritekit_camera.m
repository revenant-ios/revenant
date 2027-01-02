#import "../app/revenant_check.h"
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>

@interface RevenantSKGLRenderer : NSObject
- (instancetype)initWithContext:(EAGLContext *)context;
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

static BOOL revenant_verdict_camera(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static SKSpriteNode *revenant_camera_box(CGFloat x, CGFloat y, CGFloat size)
{
    SKSpriteNode *box = [SKSpriteNode spriteNodeWithColor:[UIColor redColor] size:CGSizeMake(size, size)];
    box.anchorPoint = CGPointMake(0, 0);
    box.position = CGPointMake(x, y);
    return box;
}

static unsigned char *revenant_camera_render(id renderer, SKScene *scene, GLsizei size)
{
    GLuint framebuffer = 0, renderbuffer = 0;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glGenRenderbuffers(1, &renderbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, size, size);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
    glViewport(0, 0, size, size);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    [(RevenantSKGLRenderer *)renderer drawScene:scene viewSize:CGSizeMake(size, size)];
    glFinish();
    unsigned char *pixels = malloc((size_t)size * size * 4);
    glReadPixels(0, 0, size, size, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &renderbuffer);
    glDeleteFramebuffers(1, &framebuffer);
    return pixels;
}

static NSUInteger revenant_camera_red_count(const unsigned char *pixels, GLsizei size)
{
    NSUInteger count = 0;
    for (GLsizei y = 0; y < size; y++) {
        for (GLsizei x = 0; x < size; x++) {
            const unsigned char *p = pixels + ((size_t)y * size + x) * 4;
            if (p[0] > 200 && p[1] < 50 && p[2] < 50) {
                count++;
            }
        }
    }
    return count;
}

REVENANT_CASE(spritekit_camera)
{
    BOOL flip = (BOOL)negative;

    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    SKCameraNode *camera = [SKCameraNode node];
    camera.position = CGPointMake(50, 50);
    scene.camera = camera;
    [scene addChild:camera];
    SKSpriteNode *inside = revenant_camera_box(20, 20, 10);
    SKSpriteNode *outside = revenant_camera_box(150, 150, 10);
    SKSpriteNode *hud = revenant_camera_box(-10, -10, 4);
    [scene addChild:inside];
    [scene addChild:outside];
    [camera addChild:hud];
    BOOL contained = [camera containsNode:inside] && ![camera containsNode:outside] && [camera containsNode:hud];
    revenant_expect_true(@"the camera contains the nodes in its visible area and its children", revenant_verdict_camera(contained, flip),
                         [NSString stringWithFormat:@"inside %d outside %d hud %d", [camera containsNode:inside], [camera containsNode:outside], [camera containsNode:hud]]);
    NSSet *set = camera.containedNodeSet;
    BOOL setMatches = set.count == 2 && [set containsObject:inside] && [set containsObject:hud] && ![set containsObject:outside];
    revenant_expect_true(@"containedNodeSet lists the contained nodes", revenant_verdict_camera(setMatches, flip),
                         [NSString stringWithFormat:@"%lu nodes", (unsigned long)set.count]);

    SKSpriteNode *diamond = revenant_camera_box(-6, -6, 10);
    diamond.anchorPoint = CGPointMake(0.5, 0.5);
    diamond.zRotation = M_PI / 4;
    [scene addChild:diamond];
    CGRect frame = diamond.frame;
    BOOL framed = fabs(frame.origin.x + 13.0711) < 0.01 && fabs(frame.origin.y + 13.0711) < 0.01 && fabs(frame.size.width - 14.1421) < 0.01 && fabs(frame.size.height - 14.1421) < 0.01;
    revenant_expect_true(@"a rotated sprite's frame is the bounding box of its quad, as the framework reports", revenant_verdict_camera(framed, flip),
                         [NSString stringWithFormat:@"frame %g %g %g %g", frame.origin.x, frame.origin.y, frame.size.width, frame.size.height]);

    EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    revenant_expect_true(@"the OpenGL ES 2 context exists", context != nil, @"no context");
    if (context == nil) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:context];
    Class rendererClass = NSClassFromString(@"RevenantSKGLRenderer");
    id renderer = rendererClass != nil ? [[rendererClass alloc] initWithContext:context] : nil;
    revenant_expect_true(@"the batch renderer exists", renderer != nil, @"RevenantSKGLRenderer is not in the process");
    if (renderer == nil) {
        [EAGLContext setCurrentContext:previous];
        return;
    }

    SKScene *zoomed = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    zoomed.scaleMode = SKSceneScaleModeFill;
    zoomed.anchorPoint = CGPointMake(0, 0);
    zoomed.backgroundColor = [UIColor blackColor];
    SKCameraNode *zoom = [SKCameraNode node];
    zoom.position = CGPointMake(50, 50);
    zoom.xScale = 2;
    zoom.yScale = 2;
    zoomed.camera = zoom;
    [zoomed addChild:zoom];
    [zoomed addChild:revenant_camera_box(40, 40, 20)];
    unsigned char *pixels = revenant_camera_render(renderer, zoomed, 100);
    NSUInteger red = revenant_camera_red_count(pixels, 100);
    free(pixels);
    revenant_expect_true(@"a camera at scale 2 draws a box of half its size at the centre", revenant_verdict_camera(red >= 95 && red <= 105, flip),
                         [NSString stringWithFormat:@"%lu red pixels, want about 100", (unsigned long)red]);

    SKScene *hudScene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    hudScene.scaleMode = SKSceneScaleModeFill;
    hudScene.anchorPoint = CGPointMake(0, 0);
    hudScene.backgroundColor = [UIColor blackColor];
    SKCameraNode *panned = [SKCameraNode node];
    panned.position = CGPointMake(300, 300);
    panned.xScale = 4;
    panned.yScale = 4;
    hudScene.camera = panned;
    [hudScene addChild:panned];
    [panned addChild:revenant_camera_box(0, 0, 10)];
    unsigned char *hudPixels = revenant_camera_render(renderer, hudScene, 100);
    NSUInteger hudRed = revenant_camera_red_count(hudPixels, 100);
    free(hudPixels);
    revenant_expect_true(@"a child of a zoomed camera keeps its size on the screen", revenant_verdict_camera(hudRed >= 95 && hudRed <= 105, flip),
                         [NSString stringWithFormat:@"%lu red pixels, want about 100", (unsigned long)hudRed]);

    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 100, 100)];
    SKView *view = [[SKView alloc] initWithFrame:window.bounds];
    [window addSubview:view];
    [window makeKeyAndVisible];
    SKScene *viewed = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    viewed.scaleMode = SKSceneScaleModeFill;
    viewed.anchorPoint = CGPointMake(0, 0);
    SKCameraNode *viewCamera = [SKCameraNode node];
    viewCamera.position = CGPointZero;
    viewed.camera = viewCamera;
    [viewed addChild:viewCamera];
    [view presentScene:viewed];
    CGPoint shown = [viewed convertPointToView:CGPointMake(10, 20)];
    CGPoint back = [viewed convertPointFromView:shown];
    BOOL converts = fabs(shown.x - 60) < 0.001 && fabs(shown.y - 30) < 0.001 && fabs(back.x - 10) < 0.001 && fabs(back.y - 20) < 0.001;
    revenant_expect_true(@"convertPointToView: applies the camera, with UIKit's top-left origin", revenant_verdict_camera(converts, flip),
                         [NSString stringWithFormat:@"view %g %g, back %g %g", shown.x, shown.y, back.x, back.y]);
    [view removeFromSuperview];
    window.hidden = YES;

    [EAGLContext setCurrentContext:previous];
}
