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

static const unsigned char revenant_2x_red[3][12][12] = {{{21,44,67,90,113,136,159,182,0,0,0,0},{14,37,60,83,106,129,152,175,0,0,0,0},{7,30,53,76,99,122,145,168,0,0,0,0},{0,23,46,69,92,115,138,161,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,205,228,251,18,41,64,0,0,0},{0,0,0,198,221,244,11,34,57,0,0,0},{0,0,0,191,214,237,4,27,50,0,0,0},{0,0,0,184,207,230,253,20,43,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,56,63,70,77,84,91,0,0,0,0,0},{0,79,86,93,100,107,114,0,0,0,0,0},{0,102,109,116,123,130,137,0,0,0,0,0},{0,125,132,139,146,153,160,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}}};
static const unsigned char revenant_2x_green[3][12][12] = {{{123,128,133,138,143,148,153,158,0,0,0,0},{82,87,92,97,102,107,112,117,0,0,0,0},{41,46,51,56,61,66,71,76,0,0,0,0},{0,5,10,15,20,25,30,35,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,163,168,173,178,183,188,0,0,0},{0,0,0,122,127,132,137,142,147,0,0,0},{0,0,0,81,86,91,96,101,106,0,0,0},{0,0,0,40,45,50,55,60,65,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}},{{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,72,113,154,195,236,21,0,0,0,0,0},{0,77,118,159,200,241,26,0,0,0,0,0},{0,82,123,164,205,246,31,0,0,0,0,0},{0,87,128,169,210,251,36,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0},{0,0,0,0,0,0,0,0,0,0,0,0}}};

static unsigned char revenant_2x_pattern(int x, int y, int channel)
{
    int bx = x / 2, by = y / 2;
    if (channel == 0) return (unsigned char)((bx * 23 + by * 7) & 255);
    if (channel == 1) return (unsigned char)((bx * 5 + by * 41) & 255);
    return (unsigned char)(90 + ((bx + by) % 4) * 30);
}

static void revenant_2x_write_sheet(NSString *path)
{
    const int side = 32;
    unsigned char *bytes = calloc(side * side * 4, 1);
    for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
        unsigned char *p = bytes + ((size_t)y * side + x) * 4;
        p[0] = revenant_2x_pattern(x, y, 0);
        p[1] = revenant_2x_pattern(x, y, 1);
        p[2] = revenant_2x_pattern(x, y, 2);
        p[3] = 255;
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

static NSDictionary *revenant_2x_frame(NSString *name, NSString *rect, NSString *offset, NSString *source, BOOL rotated)
{
    return @{@"name": name, @"textureRect": rect, @"spriteOffset": offset, @"spriteSourceSize": source, @"textureRotated": @(rotated), @"aliases": @[], @"isFullyOpaque": @NO};
}

static unsigned char *revenant_2x_render(id renderer, SKTexture *texture)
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

static BOOL revenant_2x_verdict(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static BOOL revenant_2x_matches(const unsigned char *pixels, int frame, NSUInteger *worst)
{
    BOOL ok = YES;
    int largest = 0;
    for (int row = 0; row < 12; row++) {
        for (int col = 0; col < 12; col++) {
            const unsigned char *p = pixels + ((size_t)(10 + row) * 30 + (10 + col)) * 4;
            int dr = abs((int)p[0] - (int)revenant_2x_red[frame][row][col]);
            int dg = abs((int)p[1] - (int)revenant_2x_green[frame][row][col]);
            if (dr > largest) largest = dr;
            if (dg > largest) largest = dg;
            if (dr > 2 || dg > 2) ok = NO;
        }
    }
    *worst = largest;
    return ok;
}

static BOOL revenant_2x_size(SKTexture *texture, CGFloat width, CGFloat height)
{
    return texture != nil && fabs(texture.size.width - width) < 0.001 && fabs(texture.size.height - height) < 0.001;
}

REVENANT_CASE(spritekit_atlas_2x)
{
    BOOL flip = (BOOL)negative;
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-atlas-2x/frames2x.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    revenant_2x_write_sheet([folder stringByAppendingPathComponent:@"frames.1@2x.png"]);
    NSArray *subimages = @[
        revenant_2x_frame(@"plain@2x.png", @"{{0, 0}, {16, 8}}", @"{0, 0}", @"{16, 8}", NO),
        revenant_2x_frame(@"trim@2x.png", @"{{16, 0}, {12, 8}}", @"{6, 6}", @"{24, 20}", NO),
        revenant_2x_frame(@"rot@2x.png", @"{{0, 16}, {8, 12}}", @"{2, 4}", @"{20, 20}", YES),
    ];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": @"frames.1@2x.png", @"size": @"{32, 32}", @"subimages": subimages}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:@"frames2x.plist"] atomically:YES];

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
    SKTextureAtlas *atlas = [SKTextureAtlas revenant_atlasInFolder:folder name:@"frames2x"];
    NSArray *names = [atlas.textureNames sortedArrayUsingSelector:@selector(compare:)];
    BOOL named = [names isEqualToArray:@[@"plain@2x.png", @"rot@2x.png", @"trim@2x.png"]];
    revenant_expect_true(@"the atlas lists its three @2x frames", revenant_2x_verdict(named, flip),
                         [NSString stringWithFormat:@"names %@", names]);
    SKTexture *plain = [atlas textureNamed:@"plain"];
    SKTexture *trim = [atlas textureNamed:@"trim"];
    SKTexture *rot = [atlas textureNamed:@"rot"];
    BOOL sizes = revenant_2x_size(plain, 8, 4) && revenant_2x_size(trim, 12, 10) && revenant_2x_size(rot, 10, 10);
    revenant_expect_true(@"the @2x frames have their sizes in points, as SpriteKit has them", revenant_2x_verdict(sizes, flip),
                         [NSString stringWithFormat:@"plain %g %g trim %g %g rot %g %g", plain.size.width, plain.size.height, trim.size.width, trim.size.height, rot.size.width, rot.size.height]);
    SKTexture *textures[3] = {plain, trim, rot};
    NSArray *labels = @[@"plain@2x.png", @"trim@2x.png", @"rot@2x.png"];
    for (int frame = 0; frame < 3 && named; frame++) {
        unsigned char *pixels = revenant_2x_render(renderer, textures[frame]);
        NSUInteger worst = 0;
        BOOL ok = revenant_2x_matches(pixels, frame, &worst);
        free(pixels);
        revenant_expect_true([NSString stringWithFormat:@"the frame %@ draws as Apple's SpriteKit does", labels[frame]], revenant_2x_verdict(ok, flip),
                             [NSString stringWithFormat:@"largest difference %lu", (unsigned long)worst]);
    }
    [EAGLContext setCurrentContext:previous];
    [[NSFileManager defaultManager] removeItemAtPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-atlas-2x"] error:NULL];
}
