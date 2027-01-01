#import "../app/revenant_check.h"
#import <CoreGraphics/CoreGraphics.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>
#import "../../../src/SpriteKit/RevenantSKDraw.h"

@interface RevenantSKGLRenderer : NSObject
- (instancetype)initWithContext:(EAGLContext *)context;
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

static SKTexture *revenant_checker_texture(void)
{
    static unsigned char bytes[3 * 3 * 4];
    unsigned char colours[9][3] = {{255, 0, 0}, {0, 255, 0}, {0, 0, 255}, {255, 255, 0}, {255, 0, 255}, {0, 255, 255}, {255, 128, 0}, {128, 0, 255}, {255, 255, 255}};
    for (int i = 0; i < 9; i++) {
        bytes[i * 4] = colours[i][0];
        bytes[i * 4 + 1] = colours[i][1];
        bytes[i * 4 + 2] = colours[i][2];
        bytes[i * 4 + 3] = 255;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, 3, 3, 8, 12, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    SKTexture *texture = [SKTexture textureWithCGImage:image];
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    texture.filteringMode = SKTextureFilteringNearest;
    return texture;
}

static SKSpriteNode *revenant_box(UIColor *colour, CGFloat size, CGFloat x, CGFloat y, CGFloat z)
{
    SKSpriteNode *node = [SKSpriteNode spriteNodeWithColor:colour size:CGSizeMake(size, size)];
    node.anchorPoint = CGPointMake(0, 0);
    node.position = CGPointMake(x, y);
    node.zPosition = z;
    return node;
}

REVENANT_CASE(spritekit_batches)
{
    BOOL flip = (BOOL)negative;
    EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    revenant_expect_true(@"the OpenGL ES 2 context exists", context != nil, @"no context");
    if (context == nil) {
        return;
    }
    [EAGLContext setCurrentContext:context];

    GLuint framebuffer = 0;
    GLuint renderbuffer = 0;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glGenRenderbuffers(1, &renderbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, 100, 100);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
    GLenum stageRenderbuffer = glGetError();
    revenant_expect_true(@"the offscreen framebuffer is complete", glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, @"incomplete");

    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.backgroundColor = [UIColor blackColor];
    scene.anchorPoint = CGPointMake(0, 0);
    [scene addChild:revenant_box([UIColor blueColor], 40, 10, 10, 5)];
    [scene addChild:revenant_box([UIColor redColor], 40, 20, 20, 0)];
    SKSpriteNode *green = revenant_box([UIColor greenColor], 30, 40, 5, 0);
    green.alpha = 0.5;
    [scene addChild:green];
    SKSpriteNode *textured = [SKSpriteNode spriteNodeWithTexture:revenant_checker_texture() size:CGSizeMake(30, 30)];
    textured.anchorPoint = CGPointMake(0, 0);
    textured.position = CGPointMake(60, 60);
    [scene addChild:textured];

    GLenum stageScene = glGetError();
    Class rendererClass = NSClassFromString(@"RevenantSKGLRenderer");
    id renderer = rendererClass != nil ? [[rendererClass alloc] initWithContext:context] : nil;
    GLenum stageInit = glGetError();
    revenant_expect_true(@"the batch renderer exists", renderer != nil, @"RevenantSKGLRenderer is not in the process");
    if (renderer == nil) {
        return;
    }
    glViewport(0, 0, 100, 100);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    GLenum stageClear = glGetError();
    BOOL drawn = [(RevenantSKGLRenderer *)renderer drawScene:scene viewSize:CGSizeMake(100, 100)];
    revenant_expect_true(@"the renderer draws the scene", drawn, @"the shader program is missing");
    glFinish();
    RevenantSKDrawList list = {0};
    GLint maximumTexture = 0;
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maximumTexture);
    RevenantSKDrawListBuild(&list, scene, CGSizeMake(100, 100), maximumTexture);
    NSString *diagnostic = [NSString stringWithFormat:@"vertices %lu runs %lu gl renderbuffer %x scene %x init %x clear %x draw %x", (unsigned long)list.vertexCount, (unsigned long)list.runCount, stageRenderbuffer, stageScene, stageInit, stageClear, glGetError()];
    RevenantSKDrawListFree(&list);

    struct {
        int x, y;
        unsigned char r, g, b;
        const char *what;
    } probes[] = {
        {30, 30, 0, 0, 255, "blue over red at z 5"},
        {55, 55, 255, 0, 0, "red alone"},
        {65, 10, 0, 127, 0, "green at half alpha"},
        {5, 95, 0, 0, 0, "background"},
        {62, 62, 255, 128, 0, "checker texel (0,0)"},
        {70, 62, 128, 0, 255, "checker texel (1,0)"},
        {85, 62, 255, 255, 255, "checker texel (2,0)"},
        {62, 70, 255, 255, 0, "checker texel (0,1)"},
        {70, 70, 255, 0, 255, "checker texel (1,1)"},
        {85, 70, 0, 255, 255, "checker texel (2,1)"},
        {62, 85, 255, 0, 0, "checker texel (0,2)"},
        {70, 85, 0, 255, 0, "checker texel (1,2)"},
        {85, 85, 0, 0, 255, "checker texel (2,2)"},
    };
    for (unsigned int index = 0; index < sizeof(probes) / sizeof(probes[0]); index++) {
        unsigned char pixel[4] = {0, 0, 0, 0};
        glReadPixels(probes[index].x, probes[index].y, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, pixel);
        BOOL matches = abs(pixel[0] - probes[index].r) <= 2 && abs(pixel[1] - probes[index].g) <= 2 && abs(pixel[2] - probes[index].b) <= 2;
        NSString *check = [NSString stringWithFormat:@"%s at (%d,%d) reads %d %d %d", probes[index].what, probes[index].x, probes[index].y, probes[index].r, probes[index].g, probes[index].b];
        revenant_expect_true(check, matches != flip, [NSString stringWithFormat:@"found %d %d %d; %@", pixel[0], pixel[1], pixel[2], diagnostic]);
    }

    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &renderbuffer);
    glDeleteFramebuffers(1, &framebuffer);
    [EAGLContext setCurrentContext:nil];
}
