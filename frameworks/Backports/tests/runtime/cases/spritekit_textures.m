#import "../app/revenant_check.h"
#import <CoreGraphics/CoreGraphics.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>

@interface RevenantSKGLRenderer : NSObject
- (instancetype)initWithContext:(EAGLContext *)context;
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

static BOOL revenant_verdict_textures(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static CGImageRef revenant_wide_image(size_t width, size_t height)
{
    unsigned char *bytes = calloc(width * height * 4, 1);
    for (size_t row = 0; row < height; row++) {
        for (size_t column = 0; column < width; column++) {
            unsigned char *pixel = bytes + (row * width + column) * 4;
            pixel[0] = column & 255;
            pixel[1] = (column >> 8) & 255;
            pixel[2] = 200;
            pixel[3] = 255;
        }
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
    return image;
}

REVENANT_CASE(spritekit_textures)
{
    BOOL flip = (BOOL)negative;
    UIImage *image = [UIImage imageWithCGImage:revenant_wide_image(64, 32) scale:2 orientation:UIImageOrientationUp];
    SKTexture *retina = [SKTexture textureWithImage:image];
    BOOL inPoints = retina != nil && fabs(retina.size.width - 32) < 0.001 && fabs(retina.size.height - 16) < 0.001;
    revenant_expect_true(@"a 2x image's texture is sized in points", revenant_verdict_textures(inPoints, flip),
                         retina == nil ? @"no texture" : [NSString stringWithFormat:@"%g by %g", retina.size.width, retina.size.height]);

    EAGLContext *context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    revenant_expect_true(@"the OpenGL ES 2 context exists", context != nil, @"no context");
    if (context == nil) {
        return;
    }
    EAGLContext *previous = [EAGLContext currentContext];
    [EAGLContext setCurrentContext:context];
    GLint maximum = 0;
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &maximum);
    printf("SPRITEKIT_TEXTURES GL_MAX_TEXTURE_SIZE %d\n", maximum);

    GLuint framebuffer = 0, renderbuffer = 0;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glGenRenderbuffers(1, &renderbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, 100, 100);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);

    size_t wide = (size_t)maximum + 40;
    CGImageRef wideImage = revenant_wide_image(wide, 2);
    SKTexture *texture = [SKTexture textureWithCGImage:wideImage];
    CGImageRelease(wideImage);
    texture.filteringMode = SKTextureFilteringNearest;
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(100, 100)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithTexture:texture size:CGSizeMake(wide, 100)];
    sprite.anchorPoint = CGPointMake(0, 0);
    sprite.position = CGPointMake(-(CGFloat)(maximum - 60), 0);
    [scene addChild:sprite];

    Class rendererClass = NSClassFromString(@"RevenantSKGLRenderer");
    id renderer = rendererClass != nil ? [[rendererClass alloc] initWithContext:context] : nil;
    revenant_expect_true(@"the batch renderer exists", renderer != nil, @"RevenantSKGLRenderer is not in the process");
    if (renderer == nil) {
        [EAGLContext setCurrentContext:previous];
        return;
    }
    glViewport(0, 0, 100, 100);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    [(RevenantSKGLRenderer *)renderer drawScene:scene viewSize:CGSizeMake(100, 100)];
    glFinish();
    unsigned char pixels[100 * 100 * 4];
    glReadPixels(0, 0, 100, 100, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    NSUInteger mismatches = 0;
    NSString *first = @"";
    for (NSUInteger x = 0; x < 100; x++) {
        NSUInteger column = (NSUInteger)(maximum - 60) + x;
        const unsigned char *pixel = pixels + (50 * 100 + x) * 4;
        BOOL matches = abs(pixel[0] - (int)(column & 255)) <= 2 && abs(pixel[1] - (int)((column >> 8) & 255)) <= 2;
        if (!matches) {
            if (mismatches == 0) {
                first = [NSString stringWithFormat:@"column %lu reads %d %d", (unsigned long)column, pixel[0], pixel[1]];
            }
            mismatches++;
        }
    }
    revenant_expect_true(@"a texture wider than the GL limit draws across its tile seam",
                         revenant_verdict_textures(mismatches == 0, flip),
                         [NSString stringWithFormat:@"%lu of 100 columns differ, first: %@", (unsigned long)mismatches, first]);

    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &renderbuffer);
    glDeleteFramebuffers(1, &framebuffer);
    [EAGLContext setCurrentContext:previous];
}
