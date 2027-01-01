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

static BOOL revenant_verdict_labels(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static SKScene *revenant_label_scene(void)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    CGPathRef path = CGPathCreateWithRect(CGRectMake(20, 20, 40, 40), NULL);
    SKShapeNode *shape = [SKShapeNode shapeNodeWithPath:path];
    CGPathRelease(path);
    shape.fillColor = [UIColor redColor];
    shape.strokeColor = [UIColor whiteColor];
    shape.lineWidth = 4;
    shape.glowWidth = 10;
    [scene addChild:shape];
    SKLabelNode *label = [SKLabelNode labelNodeWithText:@"Hg"];
    label.fontName = @"Helvetica";
    label.fontSize = 20;
    label.fontColor = [UIColor whiteColor];
    label.horizontalAlignmentMode = SKLabelHorizontalAlignmentModeLeft;
    label.verticalAlignmentMode = SKLabelVerticalAlignmentModeBaseline;
    label.position = CGPointMake(65, 30);
    [scene addChild:label];
    return scene;
}

static unsigned char *revenant_render(id renderer, SKScene *scene, GLsizei size)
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

static unsigned char revenant_red(const unsigned char *pixels, GLsizei size, GLsizei x, GLsizei y)
{
    return pixels[((size_t)y * size + x) * 4];
}

static NSUInteger revenant_ink(const unsigned char *pixels, GLsizei size, GLsizei left)
{
    NSUInteger count = 0;
    for (GLsizei y = 0; y < size; y++) {
        for (GLsizei x = left; x < size; x++) {
            const unsigned char *pixel = pixels + ((size_t)y * size + x) * 4;
            if (pixel[0] > 128 && pixel[1] > 128 && pixel[2] > 128) {
                count++;
            }
        }
    }
    return count;
}

REVENANT_CASE(spritekit_labels)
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
    SKScene *scene = revenant_label_scene();
    unsigned char *one = revenant_render(renderer, scene, 100);
    unsigned char *two = revenant_render(renderer, scene, 200);

    BOOL filled = revenant_red(one, 100, 40, 40) > 200 && one[(40 * 100 + 40) * 4 + 1] < 20;
    revenant_expect_true(@"the shape's fill is drawn red at its centre", revenant_verdict_labels(filled, flip),
                         [NSString stringWithFormat:@"red %d", revenant_red(one, 100, 40, 40)]);

    BOOL stroked = one[(40 * 100 + 20) * 4] > 200 && one[(40 * 100 + 20) * 4 + 1] > 200 && one[(40 * 100 + 20) * 4 + 2] > 200;
    revenant_expect_true(@"the stroke is drawn white on its centre line", revenant_verdict_labels(stroked, flip),
                         [NSString stringWithFormat:@"pixel %d %d %d", one[(40 * 100 + 20) * 4], one[(40 * 100 + 20) * 4 + 1], one[(40 * 100 + 20) * 4 + 2]]);

    int near = one[(40 * 100 + 14) * 4], middle = one[(40 * 100 + 10) * 4], far = one[(40 * 100 + 3) * 4];
    BOOL glows = near > middle && middle > 0 && far == 0;
    revenant_expect_true(@"the glow falls off from the stroke and ends before the edge of its width", revenant_verdict_labels(glows, flip),
                         [NSString stringWithFormat:@"near %d middle %d far %d", near, middle, far]);

    NSUInteger inkOne = revenant_ink(one, 100, 75);
    NSUInteger inkTwo = revenant_ink(two, 200, 150);
    double ratio = inkOne > 0 ? (double)inkTwo / (double)inkOne : 0;
    printf("SPRITEKIT_LABELS ink at 1x %lu, at 2x %lu, ratio %.2f\n", (unsigned long)inkOne, (unsigned long)inkTwo, ratio);
    BOOL density = ratio > 3.0 && ratio < 5.0;
    revenant_expect_true(@"the label is rasterised at the view's pixel density (ink area about four times at 2x)", revenant_verdict_labels(density, flip),
                         [NSString stringWithFormat:@"ink %lu and %lu, ratio %.2f", (unsigned long)inkOne, (unsigned long)inkTwo, ratio]);

    free(one);
    free(two);
    [EAGLContext setCurrentContext:previous];
}
