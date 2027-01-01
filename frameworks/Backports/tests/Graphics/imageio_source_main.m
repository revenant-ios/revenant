#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

static void line(NSString *text)
{
    printf("%s\n", text.UTF8String);
    fflush(stdout);
}

static CGImageRef sampleImage(void)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 8, 6, 8, 0, space, kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(context, 1, 0, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 6));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return image;
}

static NSString *writeSample(NSString *directory, NSString *name, NSString *type)
{
    NSString *path = [directory stringByAppendingPathComponent:name];
    CGImageRef image = sampleImage();
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], (__bridge CFStringRef)type, 1, NULL);
    CGImageDestinationAddImage(destination, image, NULL);
    CGImageDestinationFinalize(destination);
    CFRelease(destination);
    CGImageRelease(image);
    return path;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSString *directory = [NSString stringWithUTF8String:argv[1]];
        NSArray *samples = @[@[@"sample.jpg", @"public.jpeg"], @[@"sample.png", @"public.png"], @[@"sample.tiff", @"public.tiff"], @[@"sample.gif", @"com.compuserve.gif"]];
        for (NSArray *sample in samples) {
            NSString *path = writeSample(directory, sample[0], sample[1]);
            CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
            CFDictionaryRef depth = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDepth);
            CFDictionaryRef gain = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap);
            CFDictionaryRef missing = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 9, kCGImageAuxiliaryDataTypeDepth);
            line([NSString stringWithFormat:@"%@ primary %zu depth %@ gain %@ outside %@", sample[0], CGImageSourceGetPrimaryImageIndex(source),
                  depth ? @"dictionary" : @"NULL", gain ? @"dictionary" : @"NULL", missing ? @"dictionary" : @"NULL"]);
            if (depth) CFRelease(depth);
            if (gain) CFRelease(gain);
            if (missing) CFRelease(missing);
            CFRelease(source);
        }
        line([NSString stringWithFormat:@"null primary %zu", CGImageSourceGetPrimaryImageIndex(NULL)]);
        line([NSString stringWithFormat:@"first set %d", (int)CGImageSourceSetAllowableTypes((__bridge CFArrayRef)@[@"public.png"])]);
        line([NSString stringWithFormat:@"second set %d", (int)CGImageSourceSetAllowableTypes((__bridge CFArrayRef)@[@"public.jpeg"])]);
    }
    return 0;
}
