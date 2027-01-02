#import <Foundation/Foundation.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#import "RevenantSKGL.h"

#define SCREEN_W 640
#define SCREEN_H 960
#define FRAMES 120
#define WARM 10
#define SCENES 6

static double now_ms(void)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return tv.tv_sec * 1000.0 + tv.tv_usec / 1000.0;
}

static SKSpriteNode *box(UIColor *colour, CGFloat x, CGFloat y, CGFloat size, CGFloat z)
{
    SKSpriteNode *node = [SKSpriteNode spriteNodeWithColor:colour size:CGSizeMake(size, size)];
    node.anchorPoint = CGPointMake(0, 0);
    node.position = CGPointMake(x, y);
    node.zPosition = z;
    return node;
}

static SKScene *scene_for(int which)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(SCREEN_W / 2, SCREEN_H / 2)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    SKCropNode *crop = [SKCropNode node];
    switch (which) {
        case 0:
            crop.maskNode = box([UIColor whiteColor], 25, 25, 50, 0);
            [crop addChild:box([UIColor redColor], 0, 0, 100, 0)];
            break;
        case 1:
            crop.maskNode = box([UIColor whiteColor], 25, 25, 50, 0);
            [crop addChild:box([UIColor redColor], 0, 0, 100, 0)];
            ((SKSpriteNode *)crop.children[0]).alpha = 0.5;
            break;
        case 2: {
            crop.maskNode = box([UIColor whiteColor], 10, 10, 80, 0);
            SKCropNode *inner = [SKCropNode node];
            inner.maskNode = box([UIColor whiteColor], 30, 30, 60, 0);
            [inner addChild:box([UIColor redColor], 0, 0, 100, 0)];
            [crop addChild:inner];
            [crop addChild:box([UIColor blueColor], 0, 0, 100, 1)];
            ((SKSpriteNode *)crop.children[1]).alpha = 0.5;
            break;
        }
        case 3:
            crop.maskNode = box([UIColor whiteColor], 20, 20, 80, 0);
            [crop addChild:box([UIColor colorWithRed:0.3 green:0.5 blue:0.7 alpha:1], 0, 0, 100, 0)];
            {
                SKSpriteNode *add = box([UIColor colorWithRed:0.6 green:0.2 blue:0.1 alpha:1], 20, 20, 80, 1);
                add.blendMode = SKBlendModeAdd;
                [crop addChild:add];
                SKSpriteNode *multiply = box([UIColor whiteColor], 40, 40, 60, 2);
                multiply.blendMode = SKBlendModeMultiply;
                [crop addChild:multiply];
                SKSpriteNode *subtract = box([UIColor colorWithRed:0.9 green:0.4 blue:0.2 alpha:1], 30, 30, 70, 3);
                subtract.blendMode = SKBlendModeSubtract;
                [crop addChild:subtract];
                SKSpriteNode *screen = box([UIColor colorWithRed:0.2 green:0.3 blue:0.6 alpha:1], 50, 50, 50, 4);
                screen.blendMode = SKBlendModeScreen;
                [crop addChild:screen];
            }
            break;
        case 4: {
            crop.maskNode = box([UIColor whiteColor], 10, 10, 80, 0);
            SKCropNode *inner = [SKCropNode node];
            inner.maskNode = box([UIColor whiteColor], 30, 30, 60, 0);
            [inner addChild:box([UIColor redColor], 0, 0, 100, 0)];
            SKSpriteNode *alphaChild = box([UIColor greenColor], 0, 0, 100, 1);
            alphaChild.alpha = 0.4;
            [crop addChild:inner];
            [crop addChild:alphaChild];
            break;
        }
        default: {
            SKCropNode *outer = [SKCropNode node];
            outer.maskNode = box([UIColor whiteColor], 10, 10, 80, 0);
            SKCropNode *inner = [SKCropNode node];
            inner.maskNode = box([UIColor whiteColor], 30, 30, 60, 0);
            [inner addChild:box([UIColor redColor], 0, 0, 100, 0)];
            [outer addChild:inner];
            [crop addChild:outer];
            [crop addChild:box([UIColor blueColor], 60, 60, 30, 1)];
            break;
        }
    }
    [scene addChild:crop];
    return scene;
}

static const char *scene_name(int which)
{
    static const char *names[SCENES] = {
        "mask with a child",
        "mask with a translucent child",
        "nested crops with a translucent child after the inner crop",
        "mask with Add, Multiply, Subtract and Screen children",
        "nested crops with a translucent sibling",
        "three nested crops with a plain sibling"
    };
    return names[which];
}

static GLuint make_target(BOOL depth16, BOOL packed)
{
    GLuint fbo = 0, colour = 0, depth = 0;
    glGenFramebuffers(1, &fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, fbo);
    glGenRenderbuffers(1, &colour);
    glBindRenderbuffer(GL_RENDERBUFFER, colour);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, SCREEN_W, SCREEN_H);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, colour);
    if (depth16) {
        glGenRenderbuffers(1, &depth);
        glBindRenderbuffer(GL_RENDERBUFFER, depth);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT16, SCREEN_W, SCREEN_H);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, depth);
    }
    if (packed) {
        glGenRenderbuffers(1, &depth);
        glBindRenderbuffer(GL_RENDERBUFFER, depth);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8_OES, SCREEN_W, SCREEN_H);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, depth);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_STENCIL_ATTACHMENT, GL_RENDERBUFFER, depth);
    }
    return fbo;
}

static void draw(id renderer, SKScene *scene)
{
    glViewport(0, 0, SCREEN_W, SCREEN_H);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    [renderer drawScene:scene viewSize:CGSizeMake(SCREEN_W, SCREEN_H)];
}

static double measure(id renderer, SKScene *scene)
{
    for (int i = 0; i < WARM; i++) {
        draw(renderer, scene);
    }
    glFinish();
    double start = now_ms();
    for (int i = 0; i < FRAMES; i++) {
        draw(renderer, scene);
        glFinish();
    }
    return (now_ms() - start) / FRAMES;
}

static unsigned char *frame(id renderer, SKScene *scene)
{
    draw(renderer, scene);
    glFinish();
    unsigned char *pixels = malloc((size_t)SCREEN_W * SCREEN_H * 4);
    glReadPixels(0, 0, SCREEN_W, SCREEN_H, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    return pixels;
}

static int largest_difference(const unsigned char *a, const unsigned char *b, NSUInteger *over_one)
{
    int largest = 0;
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < (NSUInteger)SCREEN_W * SCREEN_H * 4; i++) {
        int d = abs((int)a[i] - (int)b[i]);
        if (d > largest) {
            largest = d;
        }
        if (d > 1) {
            count++;
        }
    }
    *over_one = count;
    return largest;
}

static NSUInteger lit(const unsigned char *a)
{
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < (NSUInteger)SCREEN_W * SCREEN_H; i++) {
        if (a[i * 4] || a[i * 4 + 1] || a[i * 4 + 2]) {
            count++;
        }
    }
    return count;
}

static int view_check(void)
{
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    SKView *view = [[SKView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    [window addSubview:view];
    SKScene *scene = scene_for(0);
    [view presentScene:scene];
    EAGLContext *context = [view valueForKey:@"_context"];
    GLuint renderbuffer = (GLuint)[[view valueForKey:@"_renderbuffer"] unsignedIntValue];
    if (context == nil || renderbuffer == 0) {
        printf("CROPPHONE view check: the SKView has no OpenGL ES context or buffer\n");
        return 1;
    }
    [EAGLContext setCurrentContext:context];
    int status = 0;
    for (int frameNumber = 0; frameNumber < 3; frameNumber++) {
        [view performSelector:@selector(revenant_draw)];
        GLint bound = 0;
        glGetIntegerv(GL_RENDERBUFFER_BINDING, &bound);
        printf("CROPPHONE view frame %d: renderbuffer bound for presentation %d, the view's %u\n", frameNumber, bound, renderbuffer);
        if ((GLuint)bound != renderbuffer) {
            status = 1;
        }
    }
    [EAGLContext setCurrentContext:nil];
    return status;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    int status = 0;
    @autoreleasepool {
        EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
        if (!context || ![EAGLContext setCurrentContext:context]) {
            printf("CROPPHONE no OpenGL ES 2 context\n");
            return 1;
        }
        const char *extensions = (const char *)glGetString(GL_EXTENSIONS);
        printf("CROPPHONE renderer %s, packed depth-stencil %s\n", glGetString(GL_RENDERER),
               extensions && strstr(extensions, "GL_OES_packed_depth_stencil") ? "yes" : "no");
        id renderer = [[NSClassFromString(@"RevenantSKGLRenderer") alloc] initWithContext:context];
        if (renderer == nil) {
            printf("CROPPHONE no renderer\n");
            return 1;
        }
        GLuint offscreen = make_target(YES, NO);
        GLuint attached = make_target(NO, NO);
        GLuint packed = make_target(NO, YES);
        for (int s = 0; s < SCENES; s++) {
            SKScene *scene = scene_for(s);
            glBindFramebuffer(GL_FRAMEBUFFER, offscreen);
            unsigned char *reference = frame(renderer, scene);
            glBindFramebuffer(GL_FRAMEBUFFER, attached);
            unsigned char *stencilAttached = frame(renderer, scene);
            glBindFramebuffer(GL_FRAMEBUFFER, packed);
            unsigned char *stencilPacked = frame(renderer, scene);
            NSUInteger overA = 0, overP = 0;
            int diffA = largest_difference(reference, stencilAttached, &overA);
            int diffP = largest_difference(reference, stencilPacked, &overP);
            printf("CROPPHONE scene %d (%s): lit pixels %lu; stencil attached against offscreen: largest %d, %lu pixels over 1; packed: largest %d, %lu pixels over 1\n",
                   s, scene_name(s), (unsigned long)lit(reference), diffA, (unsigned long)overA, diffP, (unsigned long)overP);
            if (diffA > 1 || diffP > 1 || lit(reference) == 0) {
                status = 1;
            }
            free(reference);
            free(stencilAttached);
            free(stencilPacked);
        }
        SKScene *plain = [SKScene sceneWithSize:CGSizeMake(SCREEN_W / 2, SCREEN_H / 2)];
        plain.scaleMode = SKSceneScaleModeFill;
        plain.anchorPoint = CGPointMake(0, 0);
        plain.backgroundColor = [UIColor blackColor];
        [plain addChild:box([UIColor redColor], 20, 20, 60, 0)];
        [plain addChild:box([UIColor blueColor], 60, 60, 60, 1)];
        [plain addChild:box([UIColor greenColor], 100, 40, 40, 2)];
        [plain addChild:box([UIColor whiteColor], 30, 120, 90, 3)];
        glBindFramebuffer(GL_FRAMEBUFFER, attached);
        printf("CROPPHONE scene without a crop ms per frame, stencil attached: %.3f\n", measure(renderer, plain));
        glBindFramebuffer(GL_FRAMEBUFFER, packed);
        printf("CROPPHONE scene without a crop ms per frame, packed buffer: %.3f\n", measure(renderer, plain));
        SKScene *timed = scene_for(0);
        glBindFramebuffer(GL_FRAMEBUFFER, attached);
        printf("CROPPHONE scene 0 ms per frame, stencil attached: %.3f\n", measure(renderer, timed));
        glBindFramebuffer(GL_FRAMEBUFFER, offscreen);
        printf("CROPPHONE scene 0 ms per frame, offscreen: %.3f\n", measure(renderer, timed));
        [EAGLContext setCurrentContext:nil];
    }
    if (view_check() != 0) {
        status = 1;
    }
    printf("CROPPHONE %s\n", status == 0 ? "passed" : "failed");
    return status;
}
