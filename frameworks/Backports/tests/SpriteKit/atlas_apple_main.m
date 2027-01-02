#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <ImageIO/ImageIO.h>
#import <SpriteKit/SpriteKit.h>

static const size_t SHEET = 16;

static unsigned char pattern(int x, int y, int channel)
{
    switch (channel) {
        case 0: return (unsigned char)(x * 50 + 20);
        case 1: return (unsigned char)(y * 30 + 10);
        case 2: return 100;
        default: return 255;
    }
}

static void write_sheet(NSString *path)
{
    unsigned char *bytes = calloc(SHEET * SHEET * 4, 1);
    for (int y = 0; y < 4; y++) for (int x = 0; x < 8; x++) {
        unsigned char *p = bytes + ((size_t)y * SHEET + x) * 4;
        for (int c = 0; c < 4; c++) p[c] = pattern(x, y, c);
    }
    for (int iy = 0; iy < 6; iy++) for (int ix = 0; ix < 4; ix++) {
        int sx = 5 - iy, sy = ix;
        unsigned char *p = bytes + ((size_t)(8 + sy) * SHEET + sx) * 4;
        for (int c = 0; c < 4; c++) p[c] = pattern(ix, iy, c);
    }
    for (int y = 0; y < 4; y++) for (int x = 0; x < 6; x++) {
        unsigned char *p = bytes + ((size_t)y * SHEET + 8 + x) * 4;
        for (int c = 0; c < 4; c++) p[c] = pattern(x, y + 3, c);
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, SHEET, SHEET, 8, SHEET * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, (__bridge CFStringRef)@"public.png", 1, NULL);
    CGImageDestinationAddImage(dest, image, NULL);
    CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
}

static NSDictionary *frame(NSString *name, NSString *rect, NSString *offset, NSString *source, BOOL rotated)
{
    return @{@"name": name, @"textureRect": rect, @"spriteOffset": offset, @"spriteSourceSize": source, @"textureRotated": @(rotated), @"aliases": @[], @"isFullyOpaque": @NO};
}

static void generate(NSString *dir)
{
    NSString *folder = [dir stringByAppendingPathComponent:@"frames.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    write_sheet([folder stringByAppendingPathComponent:@"frames.1.png"]);
    NSArray *subimages = @[
        frame(@"plain.png", @"{{0, 0}, {8, 4}}", @"{0, 0}", @"{8, 4}", NO),
        frame(@"trim.png", @"{{8, 0}, {6, 4}}", @"{3, 2}", @"{12, 10}", NO),
        frame(@"rot.png", @"{{0, 8}, {6, 4}}", @"{1, 2}", @"{10, 10}", YES),
    ];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": @"frames.1.png", @"size": @"{16, 16}", @"subimages": subimages}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:@"frames.plist"] atomically:YES];
}

static void draw(SKTexture *texture, const char *label)
{
    SKScene *s = [SKScene sceneWithSize:CGSizeMake(30, 30)];
    s.scaleMode = SKSceneScaleModeFill;
    s.anchorPoint = CGPointMake(0, 0);
    s.backgroundColor = [NSColor blackColor];
    SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:texture];
    n.anchorPoint = CGPointMake(0, 0);
    n.position = CGPointMake(10, 10);
    [s addChild:n];
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
    renderer.scene = s;
    [renderer updateAtTime:0];
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:30 height:30 mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead; d.storageMode = MTLStorageModeShared;
    id<MTLTexture> t = [device newTextureWithDescriptor:d];
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
    p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = MTLLoadActionClear; p.colorAttachments[0].storeAction = MTLStoreActionStore; p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLCommandBuffer> b = [[device newCommandQueue] commandBuffer];
    [renderer renderWithViewport:CGRectMake(0, 0, 30, 30) commandBuffer:b renderPassDescriptor:p]; [b commit]; [b waitUntilCompleted];
    unsigned char *bytes = malloc(30 * 30 * 4);
    [t getBytes:bytes bytesPerRow:120 fromRegion:MTLRegionMake2D(0, 0, 30, 30) mipmapLevel:0];
    printf("%s size %g %g rect %.4f %.4f %.4f %.4f\n", label, texture.size.width, texture.size.height, texture.textureRect.origin.x, texture.textureRect.origin.y, texture.textureRect.size.width, texture.textureRect.size.height);
    for (int row = 0; row < 30; row++) {
        int yup = 29 - row;
        if (yup < 10 || yup >= 10 + 12) continue;
        printf("%s row %2d:", label, yup - 10);
        for (int col = 10; col < 10 + 12; col++) {
            unsigned char *q = bytes + (row * 30 + col) * 4;
            printf(" %3d,%3d", q[0], q[1]);
        }
        printf("\n");
    }
    free(bytes);
}

static void metadata(void)
{
    SKTextureAtlas *atlas = [SKTextureAtlas atlasNamed:@"frames"];
    printf("atlas names %lu\n", (unsigned long)atlas.textureNames.count);
    for (NSString *name in atlas.textureNames) {
        SKTexture *t = [atlas textureNamed:name];
        printf("%s size %g %g rect %.4f %.4f %.4f %.4f\n", [name UTF8String], t.size.width, t.size.height, t.textureRect.origin.x, t.textureRect.origin.y, t.textureRect.size.width, t.textureRect.size.height);
    }
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        NSString *mode = [NSString stringWithUTF8String:argv[1]];
        if ([mode isEqualToString:@"generate"]) {
            generate([NSString stringWithUTF8String:argv[2]]);
            return 0;
        }
        if ([mode isEqualToString:@"metadata"]) {
            metadata();
            return 0;
        }
        SKTextureAtlas *atlas = [SKTextureAtlas atlasNamed:@"frames"];
        for (NSString *name in [atlas.textureNames sortedArrayUsingSelector:@selector(compare:)]) {
            draw([atlas textureNamed:name], [name UTF8String]);
        }
    }
    return 0;
}
