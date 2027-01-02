#import "../app/revenant_check.h"
#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <ImageIO/ImageIO.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>

@interface RevenantSKGLRenderer : NSObject
- (instancetype)initWithContext:(EAGLContext *)context;
- (BOOL)drawScene:(SKScene *)scene viewSize:(CGSize)viewSize;
@end

@interface SKTextureAtlas (RevenantFolder)
+ (instancetype)revenant_atlasInFolder:(NSString *)folder name:(NSString *)name;
@end

static const unsigned char revenant_apple_red[3][12][12] = {{{20,70,120,170,220,14,64,114,0,0,0,0},{20,70,120,170,220,14,64,114,0,0,0,0},{20,70,120,170,220,14,64,114,0,0,0,0},{20,70,120,170,220,14,64,114,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,20,70,120,170,220,14,0,0,0},{0,0,0,20,70,120,170,220,14,0,0,0},{0,0,0,20,70,120,170,220,14,0,0,0},{0,0,0,20,70,120,170,220,14,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,20,70,120,170,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}}};
static const unsigned char revenant_apple_green[3][12][12] = {{{100,100,100,100,100,100,100,100,0,0,0,0},{70,70,70,70,70,70,70,70,0,0,0,0},{40,40,40,40,40,40,40,40,0,0,0,0},{10,10,10,10,10,10,10,10,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,190,190,190,190,190,190,0,0,0},{0,0,0,160,160,160,160,160,160,0,0,0},{0,0,0,130,130,130,130,130,130,0,0,0},{0,0,0,100,100,100,100,100,100,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,160,160,160,160,0,0,0,0,0,0,0},{0,130,130,130,130,0,0,0,0,0,0,0},{0,100,100,100,100,0,0,0,0,0,0,0},{0,70,70,70,70,0,0,0,0,0,0,0},{0,40,40,40,40,0,0,0,0,0,0,0},{0,10,10,10,10,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}}};

static void revenant_atlas_write_sheet(NSString *path)
{
    const int side = 16;
    unsigned char *bytes = calloc(side * side * 4, 1);
    for (int y = 0; y < 4; y++) for (int x = 0; x < 8; x++) {
        unsigned char *p = bytes + ((size_t)y * side + x) * 4;
        p[0] = (unsigned char)(x * 50 + 20); p[1] = (unsigned char)(y * 30 + 10); p[2] = 100; p[3] = 255;
    }
    for (int iy = 0; iy < 6; iy++) for (int ix = 0; ix < 4; ix++) {
        unsigned char *p = bytes + ((size_t)(8 + ix) * side + (5 - iy)) * 4;
        p[0] = (unsigned char)(ix * 50 + 20); p[1] = (unsigned char)(iy * 30 + 10); p[2] = 100; p[3] = 255;
    }
    for (int y = 0; y < 4; y++) for (int x = 0; x < 6; x++) {
        unsigned char *p = bytes + ((size_t)y * side + 8 + x) * 4;
        p[0] = (unsigned char)(x * 50 + 20); p[1] = (unsigned char)((y + 3) * 30 + 10); p[2] = 100; p[3] = 255;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, side, side, 8, side * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], (__bridge CFStringRef)@"public.png", 1, NULL);
    CGImageDestinationAddImage(dest, image, NULL);
    CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
}

static NSDictionary *revenant_atlas_frame(NSString *name, NSString *rect, NSString *offset, NSString *source, BOOL rotated)
{
    return @{@"name": name, @"textureRect": rect, @"spriteOffset": offset, @"spriteSourceSize": source, @"textureRotated": @(rotated), @"aliases": @[], @"isFullyOpaque": @NO};
}

static unsigned char *revenant_atlas_render(id renderer, SKTexture *texture)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(30, 30)];
    scene.scaleMode = SKSceneScaleModeFill;
    scene.anchorPoint = CGPointMake(0, 0);
    scene.backgroundColor = [UIColor blackColor];
    SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithTexture:texture];
    sprite.anchorPoint = CGPointMake(0, 0);
    sprite.position = CGPointMake(10, 10);
    [scene addChild:sprite];
    GLuint framebuffer = 0, renderbuffer = 0;
    glGenFramebuffers(1, &framebuffer);
    glBindFramebuffer(GL_FRAMEBUFFER, framebuffer);
    glGenRenderbuffers(1, &renderbuffer);
    glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
    glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8_OES, 30, 30);
    glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, renderbuffer);
    glViewport(0, 0, 30, 30);
    glClearColor(0, 0, 0, 1);
    glClear(GL_COLOR_BUFFER_BIT);
    [(RevenantSKGLRenderer *)renderer drawScene:scene viewSize:CGSizeMake(30, 30)];
    glFinish();
    unsigned char *pixels = malloc(30 * 30 * 4);
    glReadPixels(0, 0, 30, 30, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &renderbuffer);
    glDeleteFramebuffers(1, &framebuffer);
    return pixels;
}

static BOOL revenant_verdict_crop_atlas(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static BOOL revenant_atlas_matches(const unsigned char *pixels, int frame, NSUInteger *worst)
{
    BOOL ok = YES;
    int largest = 0;
    for (int row = 0; row < 12; row++) {
        for (int col = 0; col < 12; col++) {
            const unsigned char *p = pixels + ((size_t)(10 + row) * 30 + (10 + col)) * 4;
            int dr = abs((int)p[0] - (int)revenant_apple_red[frame][row][col]);
            int dg = abs((int)p[1] - (int)revenant_apple_green[frame][row][col]);
            if (dr > largest) largest = dr;
            if (dg > largest) largest = dg;
            if (dr > 2 || dg > 2) ok = NO;
        }
    }
    *worst = largest;
    return ok;
}

REVENANT_CASE(spritekit_atlas)
{
    BOOL flip = (BOOL)negative;
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-atlas-case/frames.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    revenant_atlas_write_sheet([folder stringByAppendingPathComponent:@"frames.1.png"]);
    NSArray *subimages = @[
        revenant_atlas_frame(@"plain.png", @"{{0, 0}, {8, 4}}", @"{0, 0}", @"{8, 4}", NO),
        revenant_atlas_frame(@"trim.png", @"{{8, 0}, {6, 4}}", @"{3, 2}", @"{12, 10}", NO),
        revenant_atlas_frame(@"rot.png", @"{{0, 8}, {6, 4}}", @"{1, 2}", @"{10, 10}", YES),
    ];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": @"frames.1.png", @"size": @"{16, 16}", @"subimages": subimages}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:@"frames.plist"] atomically:YES];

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
    SKTextureAtlas *atlas = [SKTextureAtlas revenant_atlasInFolder:folder name:@"frames"];
    NSArray *names = [atlas.textureNames sortedArrayUsingSelector:@selector(compare:)];
    BOOL named = names.count == 3;
    revenant_expect_true(@"the atlas lists its three frames", revenant_verdict_crop_atlas(named, flip),
                         [NSString stringWithFormat:@"names %lu", (unsigned long)names.count]);
    NSArray *expectedNames = @[@"plain.png", @"rot.png", @"trim.png"];
    for (NSUInteger frame = 0; frame < 3 && named; frame++) {
        NSString *name = expectedNames[frame];
        int index = [name isEqualToString:@"plain.png"] ? 0 : [name isEqualToString:@"trim.png"] ? 1 : 2;
        SKTexture *texture = [atlas textureNamed:name];
        unsigned char *pixels = revenant_atlas_render(renderer, texture);
        NSUInteger worst = 0;
        BOOL ok = revenant_atlas_matches(pixels, index, &worst);
        free(pixels);
        revenant_expect_true([NSString stringWithFormat:@"the frame %@ draws as Apple's SpriteKit does", name], revenant_verdict_crop_atlas(ok, flip),
                             [NSString stringWithFormat:@"largest difference %lu", (unsigned long)worst]);
    }
    [EAGLContext setCurrentContext:previous];
}
