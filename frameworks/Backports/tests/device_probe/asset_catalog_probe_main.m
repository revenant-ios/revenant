#import <UIKit/UIKit.h>

static unsigned long long checksum(CGImageRef image)
{
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    unsigned long long sum = 0;
    const uint8_t *bytes = pixels.bytes;
    for (size_t index = 0; index < pixels.length; index++)
        sum = sum * 131 + bytes[index];
    return sum;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        for (NSString *name in @[@"Pattern", @"Photo", @"Template", @"Vector", @"Gray"]) {
            UIImage *image = [UIImage imageNamed:name];
            if (!image) {
                NSLog(@"probe image %@: nil", name);
                continue;
            }
            NSLog(@"probe image %@: %.0fx%.0f scale %.0f rendering %ld checksum %llu", name, image.size.width, image.size.height, image.scale, (long)image.renderingMode, checksum(image.CGImage));
        }
        for (NSString *name in @[@"Brand", @"Wide", @"Grey", @"Extended", @"Idiomatic"]) {
            UIColor *color = [UIColor colorNamed:name];
            CGFloat red = 0, green = 0, blue = 0, alpha = 0;
            [color getRed:&red green:&green blue:&blue alpha:&alpha];
            NSLog(@"probe colour %@: %.3f %.3f %.3f %.3f", name, red, green, blue, alpha);
        }
        NSDataAsset *asset = [[NSDataAsset alloc] initWithName:@"Greeting" bundle:[NSBundle mainBundle]];
        NSLog(@"probe data Greeting: %lu bytes type %@", (unsigned long)asset.data.length, asset.typeIdentifier);
    }
    return 0;
}
