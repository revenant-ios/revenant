#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <SpriteKit/SpriteKit.h>

static unsigned char revenant_pattern(int x, int y, int channel, int block)
{
    int bx = x / block, by = y / block;
    if (channel == 0) return (unsigned char)((bx * 23 + by * 7) & 255);
    if (channel == 1) return (unsigned char)((bx * 5 + by * 41) & 255);
    return (unsigned char)(90 + ((bx + by) % 4) * 30);
}

static void write_sheet(NSString *path, int side, int block)
{
    unsigned char *bytes = calloc((size_t)side * side * 4, 1);
    for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
        unsigned char *p = bytes + ((size_t)y * side + x) * 4;
        p[0] = revenant_pattern(x, y, 0, block);
        p[1] = revenant_pattern(x, y, 1, block);
        p[2] = revenant_pattern(x, y, 2, block);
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

static NSDictionary *frame(NSString *name, NSString *rect, NSString *offset, NSString *source, BOOL rotated)
{
    return @{@"name": name, @"textureRect": rect, @"spriteOffset": offset, @"spriteSourceSize": source, @"textureRotated": @(rotated), @"aliases": @[], @"isFullyOpaque": @NO};
}

static NSDictionary *image(NSString *path, NSString *size, NSArray *subimages)
{
    return @{@"path": path, @"size": size, @"subimages": subimages};
}

static void write_atlas(NSString *folder, NSString *name, NSArray *images)
{
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": images};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]] atomically:YES];
}

static void generate(NSString *dir)
{
    NSString *frames = [dir stringByAppendingPathComponent:@"frames2x.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:frames withIntermediateDirectories:YES attributes:nil error:NULL];
    write_sheet([frames stringByAppendingPathComponent:@"frames.1@2x.png"], 32, 2);
    write_atlas(frames, @"frames2x", @[image(@"frames.1@2x.png", @"{32, 32}", @[
        frame(@"plain@2x.png", @"{{0, 0}, {16, 8}}", @"{0, 0}", @"{16, 8}", NO),
        frame(@"trim@2x.png", @"{{16, 0}, {12, 8}}", @"{6, 6}", @"{24, 20}", NO),
        frame(@"rot@2x.png", @"{{0, 16}, {8, 12}}", @"{2, 4}", @"{20, 20}", YES),
    ])]);
    NSString *ladder = [dir stringByAppendingPathComponent:@"ladder.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:ladder withIntermediateDirectories:YES attributes:nil error:NULL];
    write_sheet([ladder stringByAppendingPathComponent:@"ladder.1@2x.png"], 32, 2);
    write_sheet([ladder stringByAppendingPathComponent:@"ladder.1.png"], 32, 2);
    write_sheet([ladder stringByAppendingPathComponent:@"ladder.1@3x.png"], 48, 2);
    write_atlas(ladder, @"ladder", @[
        image(@"ladder.1@2x.png", @"{32, 32}", @[
            frame(@"k@2x~iphone.png", @"{{0, 0}, {20, 20}}", @"{0, 0}", @"{40, 40}", NO),
            frame(@"k@2x.png", @"{{0, 20}, {10, 10}}", @"{0, 0}", @"{20, 20}", NO),
            frame(@"k@2x~ipad.png", @"{{10, 20}, {10, 10}}", @"{0, 0}", @"{60, 60}", NO),
        ]),
        image(@"ladder.1.png", @"{32, 32}", @[
            frame(@"g.png", @"{{0, 0}, {16, 16}}", @"{0, 0}", @"{32, 32}", NO),
        ]),
        image(@"ladder.1@3x.png", @"{48, 48}", @[
            frame(@"f@3x.png", @"{{0, 0}, {24, 24}}", @"{0, 0}", @"{48, 48}", NO),
            frame(@"g@3x.png", @"{{24, 0}, {24, 24}}", @"{0, 0}", @"{48, 48}", NO),
        ]),
    ]);
}

static void line(const char *label, SKTexture *t)
{
    printf("%s size %g %g rect %.4f %.4f %.4f %.4f\n", label, t.size.width, t.size.height, t.textureRect.origin.x, t.textureRect.origin.y, t.textureRect.size.width, t.textureRect.size.height);
}

static void metadata(void)
{
    for (NSString *atlasName in @[@"frames2x", @"ladder"]) {
        SKTextureAtlas *atlas = [SKTextureAtlas atlasNamed:atlasName];
        for (NSString *name in [atlas.textureNames sortedArrayUsingSelector:@selector(compare:)]) {
            line([[NSString stringWithFormat:@"%@ %@", atlasName, name] UTF8String], [atlas textureNamed:name]);
        }
    }
    SKTextureAtlas *ladder = [SKTextureAtlas atlasNamed:@"ladder"];
    for (NSString *name in @[@"f", @"g", @"k", @"k@2x", @"k@2x.png", @"k@2x~iphone.png", @"k@2x~ipad.png", @"f@3x.png", @"g@3x.png"]) {
        line([[NSString stringWithFormat:@"select %@", name] UTF8String], [ladder textureNamed:name]);
    }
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
    line(label, texture);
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
        SKTextureAtlas *atlas = [SKTextureAtlas atlasNamed:@"frames2x"];
        for (NSString *name in @[@"plain", @"trim", @"rot"]) {
            draw([atlas textureNamed:name], [name UTF8String]);
        }
    }
    return 0;
}
