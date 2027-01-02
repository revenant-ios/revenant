#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <SpriteKit/SpriteKit.h>

static void write_png(CGContextRef context, NSString *path)
{
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGImageDestinationRef dest = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], (__bridge CFStringRef)@"public.png", 1, NULL);
    CGImageDestinationAddImage(dest, image, NULL);
    CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
}

static void generate(NSString *dir)
{
    NSString *folder = [dir stringByAppendingPathComponent:@"scale.atlasc"];
    [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    const int side = 64;
    unsigned char *bytes = calloc(side * side * 4, 1);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, side, side, 8, side * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 16, 16));
    CGContextSetRGBFillColor(context, 0, 1, 0, 1);
    CGContextFillRect(context, CGRectMake(16, 0, 32, 32));
    CGContextSetRGBFillColor(context, 0, 0, 1, 1);
    CGContextFillRect(context, CGRectMake(48, 0, 8, 8));
    write_png(context, [folder stringByAppendingPathComponent:@"scale.1.png"]);
    NSArray *subimages = @[
        @{@"name": @"foo.png", @"textureRect": @"{{0, 48}, {16, 16}}", @"spriteOffset": @"{0, 0}", @"spriteSourceSize": @"{16, 16}", @"textureRotated": @NO, @"aliases": @[], @"isFullyOpaque": @NO},
        @{@"name": @"foo@2x.png", @"textureRect": @"{{16, 0}, {32, 32}}", @"spriteOffset": @"{0, 0}", @"spriteSourceSize": @"{16, 16}", @"textureRotated": @NO, @"aliases": @[], @"isFullyOpaque": @NO},
        @{@"name": @"a.png", @"textureRect": @"{{48, 0}, {8, 8}}", @"spriteOffset": @"{0, 0}", @"spriteSourceSize": @"{8, 8}", @"textureRotated": @NO, @"aliases": @[@"b.png"], @"isFullyOpaque": @NO},
    ];
    NSDictionary *plist = @{@"format": @"APPL", @"version": @1, @"images": @[@{@"path": @"scale.1.png", @"size": @"{64, 64}", @"subimages": subimages}]};
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    [data writeToFile:[folder stringByAppendingPathComponent:@"scale.plist"] atomically:YES];
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    free(bytes);
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        if (argc > 2 && strcmp(argv[1], "generate") == 0) {
            generate([NSString stringWithUTF8String:argv[2]]);
            return 0;
        }
        SKTextureAtlas *atlas = [SKTextureAtlas atlasNamed:@"scale"];
        printf("names %s\n", [[[atlas.textureNames sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@","] UTF8String]);
    }
    return 0;
}
