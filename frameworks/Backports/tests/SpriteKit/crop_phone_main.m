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

static double now_ms(void)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return tv.tv_sec * 1000.0 + tv.tv_usec / 1000.0;
}

static SKSpriteNode *box(UIColor *colour, CGFloat x, CGFloat y, CGFloat size)
{
    SKSpriteNode *node = [SKSpriteNode spriteNodeWithColor:colour size:CGSizeMake(size, size)];
    node.anchorPoint = CGPointMake(0, 0);
    node.position = CGPointMake(x, y);
    return node;
}

static SKScene *scene_with(BOOL masked)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(SCREEN_W / 2, SCREEN_H / 2)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    SKCropNode *node = [SKCropNode node];
    if (masked) {
        node.maskNode = box([UIColor whiteColor], 25, 25, 50);
    }
    [node addChild:box([UIColor redColor], 0, 0, 100)];
    [scene addChild:node];
    return scene;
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

static NSUInteger differing(const unsigned char *a, const unsigned char *b)
{
    NSUInteger count = 0;
    for (NSUInteger i = 0; i < (NSUInteger)SCREEN_W * SCREEN_H; i++) {
        if (memcmp(a + i * 4, b + i * 4, 4) != 0) {
            count++;
        }
    }
    return count;
}

static NSUInteger red_outside_mask(const unsigned char *a)
{
    NSUInteger count = 0;
    for (int y = 0; y < SCREEN_H; y++) {
        for (int x = 0; x < 40; x++) {
            const unsigned char *p = a + ((size_t)y * SCREEN_W + x) * 4;
            if (p[0] > 200 && p[1] < 50) {
                count++;
            }
        }
    }
    return count;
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
        SKScene *masked = scene_with(YES);
        SKScene *unmasked = scene_with(NO);
        GLuint targets[3] = {make_target(YES, NO), make_target(NO, NO), make_target(NO, YES)};
        const char *names[3] = {"offscreen passes", "stencil, attached by the renderer", "stencil, packed buffer of the framebuffer"};
        unsigned char *pixels[3];
        for (int t = 0; t < 3; t++) {
            glBindFramebuffer(GL_FRAMEBUFFER, targets[t]);
            printf("CROPPHONE %s: framebuffer status 0x%x\n", names[t], glCheckFramebufferStatus(GL_FRAMEBUFFER));
            printf("CROPPHONE %s: ms per frame, crop %.3f, children without the mask %.3f\n", names[t],
                   measure(renderer, masked), measure(renderer, unmasked));
            glBindFramebuffer(GL_FRAMEBUFFER, targets[t]);
            pixels[t] = frame(renderer, masked);
            printf("CROPPHONE %s: red pixels left of the mask %lu\n", names[t], (unsigned long)red_outside_mask(pixels[t]));
        }
        NSUInteger attachedDiff = differing(pixels[0], pixels[1]);
        NSUInteger packedDiff = differing(pixels[0], pixels[2]);
        printf("CROPPHONE stencil (attached) against offscreen: %lu of %d pixels differ\n", (unsigned long)attachedDiff, SCREEN_W * SCREEN_H);
        printf("CROPPHONE stencil (packed) against offscreen: %lu of %d pixels differ\n", (unsigned long)packedDiff, SCREEN_W * SCREEN_H);
        glBindFramebuffer(GL_FRAMEBUFFER, targets[0]);
        unsigned char *none = frame(renderer, unmasked);
        NSUInteger control = differing(pixels[0], none);
        printf("CROPPHONE negative control, children without the mask against offscreen: %lu pixels differ\n", (unsigned long)control);
        if (attachedDiff != 0 || packedDiff != 0 || red_outside_mask(pixels[0]) != 0 || control == 0) {
            status = 1;
        }
        free(none);
        for (int t = 0; t < 3; t++) {
            free(pixels[t]);
        }
        [EAGLContext setCurrentContext:nil];
    }
    printf("CROPPHONE %s\n", status == 0 ? "passed" : "failed");
    return status;
}
