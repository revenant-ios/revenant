#import "../app/revenant_check.h"
#import <ImageIO/ImageIO.h>
#import <SpriteKit/SpriteKit.h>
#import <UIKit/UIKit.h>

@interface SKTextureAtlas (RevenantFolder)
+ (instancetype)revenant_atlasInFolder:(NSString *)folder name:(NSString *)name;
@end

static BOOL revenant_verdict_more(BOOL ok, BOOL flip)
{
    return ok != flip;
}

static void revenant_more_write_png(CGContextRef context, NSString *path)
{
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], (__bridge CFStringRef)@"public.png", 1, NULL);
    CGImageDestinationAddImage(dest, image, NULL);
    CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
}

static NSDictionary *revenant_more_frame(NSString *name, NSString *rect, NSString *source, NSArray *aliases)
{
    return @{@"name": name, @"textureRect": rect, @"spriteOffset": @"{0, 0}", @"spriteSourceSize": source, @"textureRotated": @NO, @"aliases": aliases, @"isFullyOpaque": @NO};
}

static void revenant_more_write(NSString *folder, NSArray *subimages, NSString *sheetName)
{
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": sheetName, @"size": @"{64, 64}", @"subimages": subimages}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:@"frames.plist"] atomically:YES];
}

static void revenant_more_sheet(NSString *path)
{
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
    const int side = 64;
    unsigned char *bytes = calloc(side * side * 4, 1);
    for (int y = 0; y < side; y++) for (int x = 0; x < side; x++) {
        unsigned char *p = bytes + ((size_t)y * side + x) * 4;
        BOOL inGreen = x >= 16 && x < 48 && y < 32;
        BOOL inBlue = x >= 48 && x < 56 && y < 8;
        BOOL inRed = x < 16 && y < 16;
        p[0] = inRed ? 255 : 0;
        p[1] = inGreen ? 255 : 0;
        p[2] = inBlue ? 255 : 0;
        p[3] = (inRed || inGreen || inBlue) ? 255 : 0;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, side, side, 8, side * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    revenant_more_write_png(context, path);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
}

static BOOL revenant_more_size(SKTexture *t, CGFloat w, CGFloat h)
{
    return t != nil && fabs(t.size.width - w) < 0.001 && fabs(t.size.height - h) < 0.001;
}

static BOOL revenant_more_rect(SKTexture *t, CGFloat x, CGFloat y, CGFloat w, CGFloat h)
{
    return t != nil && fabs(t.textureRect.origin.x - x) < 0.0005 && fabs(t.textureRect.origin.y - y) < 0.0005 && fabs(t.textureRect.size.width - w) < 0.0005 && fabs(t.textureRect.size.height - h) < 0.0005;
}

REVENANT_CASE(spritekit_atlas_more)
{
    BOOL flip = (BOOL)negative;
    NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-atlas-more"];
    NSString *folder = [root stringByAppendingPathComponent:@"scale.atlasc"];
    revenant_more_sheet([folder stringByAppendingPathComponent:@"scale.1.png"]);
    NSArray *frames = @[
        revenant_more_frame(@"foo.png", @"{{0, 48}, {16, 16}}", @"{16, 16}", @[]),
        revenant_more_frame(@"foo@2x.png", @"{{16, 0}, {32, 32}}", @"{16, 16}", @[]),
        revenant_more_frame(@"a.png", @"{{48, 0}, {8, 8}}", @"{8, 8}", @[@"b.png"]),
        @{@"textureRect": @"{{0, 0}, {4, 4}}", @"spriteSourceSize": @"{4, 4}"},
        revenant_more_frame(@"bad.png", @"{{0, 0}, {4, 4}}", @"nope", @[]),
    ];
    revenant_more_write(folder, frames, @"scale.1.png");
    NSString *brokenFolder = [root stringByAppendingPathComponent:@"broken.atlasc"];
    revenant_more_write(brokenFolder, @[revenant_more_frame(@"x.png", @"{{0, 0}, {4, 4}}", @"{4, 4}", @[])], @"absent.png");

    SKTextureAtlas *one = [SKTextureAtlas revenant_atlasInFolder:folder name:@"scale"];
    NSArray *names = [one.textureNames sortedArrayUsingSelector:@selector(compare:)];
    NSArray *expected = @[@"a.png", @"b.png", @"foo.png", @"foo@2x.png"];
    BOOL listed = [names isEqualToArray:expected];
    revenant_expect_true(@"the atlas lists its frames and aliases, and skips the frames that cannot be read", revenant_verdict_more(listed, flip),
                         [NSString stringWithFormat:@"names %@", names]);

    CGFloat scale = [UIScreen mainScreen].scale;
    BOOL retina = scale >= 2;
    SKTexture *foo = [one textureNamed:@"foo"];
    BOOL fooOK = retina ? revenant_more_size(foo, 16, 16) && revenant_more_rect(foo, 0.25, 0.5, 0.5, 0.5)
                        : revenant_more_size(foo, 16, 16) && revenant_more_rect(foo, 0, 0, 0.25, 0.25);
    revenant_expect_true(@"textureNamed foo finds the frame for the screen scale, with its size in points", revenant_verdict_more(fooOK, flip),
                         [NSString stringWithFormat:@"scale %g size %g %g", scale, foo.size.width, foo.size.height]);
    SKTexture *fooPNG = [one textureNamed:@"foo.png"];
    revenant_expect_true(@"textureNamed foo.png finds the 1x frame whatever the scale", revenant_verdict_more(revenant_more_size(fooPNG, 16, 16) && revenant_more_rect(fooPNG, 0, 0, 0.25, 0.25), flip),
                         @"foo.png");
    SKTexture *alias = [one textureNamed:@"b.png"];
    revenant_expect_true(@"an alias finds its frame", revenant_verdict_more(revenant_more_size(alias, 8, 8) && revenant_more_rect(alias, 0.75, 0.875, 0.125, 0.125), flip),
                         @"b.png");

    SKTextureAtlas *broken = [SKTextureAtlas revenant_atlasInFolder:brokenFolder name:@"frames"];
    SKTexture *x = [broken textureNamed:@"x.png"];
    revenant_expect_true(@"a frame whose sheet cannot be loaded gives the 128 point placeholder", revenant_verdict_more(revenant_more_size(x, 128, 128), flip),
                         [NSString stringWithFormat:@"size %g", x.size.width]);

    SKTextureAtlas *again = [SKTextureAtlas revenant_atlasInFolder:folder name:@"scale"];
    revenant_expect_true(@"a second atlas of the same folder gives the same atlas and the same textures", revenant_verdict_more(again == one && [again textureNamed:@"foo.png"] == fooPNG, flip),
                         @"repeated atlasNamed");

    __block BOOL mainThread = YES;
    __block BOOL ran = NO;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [one preloadWithCompletionHandler:^{
        mainThread = [NSThread isMainThread];
        ran = YES;
        dispatch_semaphore_signal(done);
    }];
    long waited = dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5LL * NSEC_PER_SEC));
    revenant_expect_true(@"preloading runs off the main thread and calls back", revenant_verdict_more(waited == 0 && ran && !mainThread, flip),
                         [NSString stringWithFormat:@"ran %d main %d", ran, mainThread]);
    [[NSFileManager defaultManager] removeItemAtPath:root error:NULL];
}
