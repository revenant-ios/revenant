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

static BOOL revenant_verdict_crop(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static SKSpriteNode *revenant_crop_box(UIColor *colour, CGFloat x, CGFloat y, CGFloat size)
{
    SKSpriteNode *box = [SKSpriteNode spriteNodeWithColor:colour size:CGSizeMake(size, size)];
    box.anchorPoint = CGPointMake(0, 0);
    box.position = CGPointMake(x, y);
    return box;
}

static SKScene *revenant_crop_scene(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    return scene;
}

static unsigned char *revenant_crop_render(id renderer, SKScene *scene, GLsizei size)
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

static unsigned char revenant_crop_red(const unsigned char *pixels, GLsizei size, GLsizei x, GLsizei y)
{
    return pixels[((size_t)y * size + x) * 4];
}

REVENANT_CASE(spritekit_crop)
{
    BOOL flip = (BOOL)negative;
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

    SKScene *masked = revenant_crop_scene();
    SKCropNode *crop = [SKCropNode node];
    crop.maskNode = revenant_crop_box([UIColor whiteColor], 25, 25, 50);
    [crop addChild:revenant_crop_box([UIColor redColor], 0, 0, 100)];
    [masked addChild:crop];
    unsigned char *one = revenant_crop_render(renderer, masked, 100);
    BOOL inside = revenant_crop_red(one, 100, 50, 50) > 200;
    BOOL outside = revenant_crop_red(one, 100, 10, 10) < 20;
    revenant_expect_true(@"the children show inside the mask and not outside it", revenant_verdict_crop(inside && outside, flip),
                         [NSString stringWithFormat:@"inside %d outside %d", revenant_crop_red(one, 100, 50, 50), revenant_crop_red(one, 100, 10, 10)]);
    free(one);

    SKScene *thin = revenant_crop_scene();
    SKCropNode *faint = [SKCropNode node];
    SKSpriteNode *faintMask = [SKSpriteNode spriteNodeWithColor:[UIColor colorWithWhite:1 alpha:0.04] size:CGSizeMake(50, 50)];
    faintMask.anchorPoint = CGPointMake(0, 0);
    faintMask.position = CGPointMake(25, 25);
    faint.maskNode = faintMask;
    [faint addChild:revenant_crop_box([UIColor redColor], 0, 0, 100)];
    [thin addChild:faint];
    unsigned char *faintPixels = revenant_crop_render(renderer, thin, 100);
    revenant_expect_true(@"a mask with alpha 0.04 hides its children (threshold 0.05)", revenant_verdict_crop(revenant_crop_red(faintPixels, 100, 50, 50) < 20, flip),
                         [NSString stringWithFormat:@"red %d", revenant_crop_red(faintPixels, 100, 50, 50)]);
    free(faintPixels);

    SKScene *nested = revenant_crop_scene();
    SKCropNode *outer = [SKCropNode node];
    outer.maskNode = revenant_crop_box([UIColor whiteColor], 20, 20, 60);
    SKCropNode *innerCrop = [SKCropNode node];
    innerCrop.maskNode = revenant_crop_box([UIColor whiteColor], 40, 40, 60);
    [innerCrop addChild:revenant_crop_box([UIColor redColor], 0, 0, 100)];
    [outer addChild:innerCrop];
    [nested addChild:outer];
    unsigned char *nestedPixels = revenant_crop_render(renderer, nested, 100);
    BOOL overlap = revenant_crop_red(nestedPixels, 100, 45, 45) > 200;
    BOOL onlyOuter = revenant_crop_red(nestedPixels, 100, 25, 25) < 20;
    revenant_expect_true(@"nested crops show only where both masks are", revenant_verdict_crop(overlap && onlyOuter, flip),
                         [NSString stringWithFormat:@"overlap %d outer only %d", revenant_crop_red(nestedPixels, 100, 45, 45), revenant_crop_red(nestedPixels, 100, 25, 25)]);
    free(nestedPixels);

    SKScene *plain = revenant_crop_scene();
    SKCropNode *unmasked = [SKCropNode node];
    [unmasked addChild:revenant_crop_box([UIColor redColor], 0, 0, 100)];
    [plain addChild:unmasked];
    unsigned char *plainPixels = revenant_crop_render(renderer, plain, 100);
    revenant_expect_true(@"a crop with no mask draws its children", revenant_verdict_crop(revenant_crop_red(plainPixels, 100, 5, 5) > 200, flip),
                         [NSString stringWithFormat:@"red %d", revenant_crop_red(plainPixels, 100, 5, 5)]);
    free(plainPixels);

    GLuint probe = 0, probeBuffer = 0;
    glGenFramebuffers(1, &probe);
    glBindFramebuffer(GL_FRAMEBUFFER, probe);
    glGenRenderbuffers(1, &probeBuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, probeBuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, 64, 64);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, probeBuffer);
    glViewport(3, 4, 64, 64);
    [(RevenantSKGLRenderer *)renderer drawScene:masked viewSize:CGSizeMake(64, 64)];
    glFinish();
    GLint after[4] = {0, 0, 0, 0};
    glGetIntegerv(GL_VIEWPORT, after);
    GLint bound = 0;
    glGetIntegerv(GL_FRAMEBUFFER_BINDING, &bound);
    BOOL complete = glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
    BOOL restored = after[0] == 3 && after[1] == 4 && after[2] == 64 && after[3] == 64 && bound == (GLint)probe && complete;
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &probeBuffer);
    glDeleteFramebuffers(1, &probe);
    revenant_expect_true(@"a masked frame restores the framebuffer and the viewport", revenant_verdict_crop(restored, flip),
                         [NSString stringWithFormat:@"viewport %d %d %d %d bound %d complete %d", after[0], after[1], after[2], after[3], bound, complete]);

    [EAGLContext setCurrentContext:previous];
}
