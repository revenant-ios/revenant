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

@interface SKTextureAtlas (RevenantPreload)
+ (instancetype)revenant_atlasInFolder:(NSString *)folder name:(NSString *)name;
- (id)revenant_tokenForSheet:(NSString *)path;
@end

@interface RevenantSKImageToken : NSObject
@property (nonatomic, readonly) CGImageRef image;
@end

extern CGImageRef RevenantSKTextureImage(SKTexture *texture);

static BOOL revenant_preload_verdict(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static void revenant_preload_write(NSString *folder, NSString *name, int side)
{
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *sheet = [name stringByAppendingString:@".1.png"];
    unsigned char *bytes = malloc((size_t)side * side * 4);
    for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
        unsigned char *p = bytes + ((size_t)y * side + x) * 4;
        p[0] = (unsigned char)(x * 3 + y);
        p[1] = (unsigned char)(x ^ y);
        p[2] = (unsigned char)((x * y) >> 3);
        p[3] = 255;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, side, side, 8, side * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:sheet]], (__bridge CFStringRef)@"public.png", 1, NULL);
    CGImageDestinationAddImage(dest, image, NULL);
    CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
    NSDictionary *frame = @{@"name": @"big.png", @"textureRect": @"{{0, 0}, {512, 512}}", @"spriteOffset": @"{0, 0}", @"spriteSourceSize": @"{512, 512}", @"textureRotated": @NO, @"aliases": @[], @"isFullyOpaque": @NO};
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": sheet, @"size": @"{512, 512}", @"subimages": @[frame]}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]] atomically:YES];
}

static void revenant_preload_draw(id renderer, SKTexture *texture)
{
    SKScene *scene = [SKScene sceneWithSize:CGSizeMake(30, 30)];
    scene.scaleMode = SKSceneScaleModeFill;
    SKSpriteNode *sprite = [SKSpriteNode spriteNodeWithTexture:texture];
    sprite.anchorPoint = CGPointMake(0, 0);
    sprite.position = CGPointMake(0, 0);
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
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    glDeleteRenderbuffers(1, &renderbuffer);
    glDeleteFramebuffers(1, &framebuffer);
}

REVENANT_CASE(spritekit_atlas_preload)
{
    BOOL flip = (BOOL)negative;
    NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-atlas-preload"];
    NSString *root = [base stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
    NSString *warmFolder = [root stringByAppendingPathComponent:@"warm.atlasc"];
    NSString *coldFolder = [root stringByAppendingPathComponent:@"cold.atlasc"];
    revenant_preload_write(warmFolder, @"warm", 512);
    revenant_preload_write(coldFolder, @"cold", 512);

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

    SKTextureAtlas *warm = [SKTextureAtlas revenant_atlasInFolder:warmFolder name:@"warm"];
    SKTextureAtlas *cold = [SKTextureAtlas revenant_atlasInFolder:coldFolder name:@"cold"];
    NSString *warmSheet = [warmFolder stringByAppendingPathComponent:@"warm.1.png"];

    __block BOOL ran = NO;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [warm preloadWithCompletionHandler:^{
        ran = YES;
        dispatch_semaphore_signal(done);
    }];
    long waited = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 60LL * NSEC_PER_SEC));
    revenant_expect_true(@"the preload calls back", revenant_preload_verdict(waited == 0 && ran, flip),
                         [NSString stringWithFormat:@"ran %d waited %ld", ran, waited]);
    if (waited != 0) {
        [EAGLContext setCurrentContext:previous];
        return;
    }

    __weak id weakSheet = nil;
    @autoreleasepool {
        weakSheet = [warm revenant_tokenForSheet:warmSheet];
    }
    revenant_expect_true(@"the atlas keeps its preloaded sheet while it is in use", revenant_preload_verdict(weakSheet != nil, flip),
                         @"the sheet was released after the preload");

    CFAbsoluteTime warmStart = CFAbsoluteTimeGetCurrent();
    SKTexture *warmTexture = [warm textureNamed:@"big"];
    revenant_preload_draw(renderer, warmTexture);
    double warmSeconds = CFAbsoluteTimeGetCurrent() - warmStart;

    CFAbsoluteTime coldStart = CFAbsoluteTimeGetCurrent();
    SKTexture *coldTexture = [cold textureNamed:@"big"];
    revenant_preload_draw(renderer, coldTexture);
    double coldSeconds = CFAbsoluteTimeGetCurrent() - coldStart;

    BOOL faster = warmSeconds < coldSeconds * 0.5;
    revenant_expect_true([NSString stringWithFormat:@"the first use after the preload is under half a cold first use (%.1f ms against %.1f ms)", warmSeconds * 1000, coldSeconds * 1000], revenant_preload_verdict(faster, flip),
                         @"the first use after the preload is not faster");

    id owned = [warm revenant_tokenForSheet:warmSheet];
    BOOL same = owned != nil && RevenantSKTextureImage(warmTexture) == [(RevenantSKImageToken *)owned image];
    revenant_expect_true(@"the texture uses the preloaded sheet, not a second copy", revenant_preload_verdict(same, flip),
                         @"the texture has another image");

    [EAGLContext setCurrentContext:previous];
    [[NSFileManager defaultManager] removeItemAtPath:base error:NULL];
}
