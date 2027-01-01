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
    CGContextSetRGBFillColor(context, 0, 1, 0, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 6));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return image;
}

static void printProperties(NSData *data, NSString *label)
{
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    NSDictionary *properties = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source, 0, NULL);
    CFRelease(source);
    NSDictionary *tiff = properties[(__bridge NSString *)kCGImagePropertyTIFFDictionary] ?: @{};
    NSDictionary *exif = properties[(__bridge NSString *)kCGImagePropertyExifDictionary] ?: @{};
    for (NSString *key in [[tiff allKeys] sortedArrayUsingSelector:@selector(compare:)])
        line([NSString stringWithFormat:@"%@ tiff %@ = %@", label, key, tiff[key]]);
    for (NSString *key in [[exif allKeys] sortedArrayUsingSelector:@selector(compare:)])
        line([NSString stringWithFormat:@"%@ exif %@ = %@", label, key, exif[key]]);
}

static CGImageMetadataRef sampleMetadata(NSString *model)
{
    CGMutableImageMetadataRef metadata = CGImageMetadataCreateMutable();
    CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFMake, CFSTR("Acme"));
    CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel, (__bridge CFStringRef)model);
    CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFSoftware, CFSTR("Soft"));
    CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFImageDescription, CFSTR("Pic"));
    CGImageMetadataSetValueMatchingImageProperty(metadata, kCGImagePropertyExifDictionary, kCGImagePropertyExifDateTimeOriginal, CFSTR("2020:01:02 03:04:05"));
    return metadata;
}

int main(void)
{
    @autoreleasepool {
        CGImageRef image = sampleImage();
        CGImageMetadataRef metadata = sampleMetadata(@"M1");

        NSMutableData *first = [NSMutableData data];
        CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)first, (__bridge CFStringRef)@"public.jpeg", 1, NULL);
        CGImageDestinationAddImageAndMetadata(destination, image, metadata, NULL);
        CGImageDestinationFinalize(destination);
        CFRelease(destination);
        printProperties(first, @"added");

        CGImageMetadataRef replacement = sampleMetadata(@"NewModel");
        NSMutableData *second = [NSMutableData data];
        CGImageDestinationRef copy = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)second, (__bridge CFStringRef)@"public.jpeg", 1, NULL);
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)first, NULL);
        BOOL copied = CGImageDestinationCopyImageSource(copy, source, (__bridge CFDictionaryRef)@{
            (__bridge NSString *)kCGImageDestinationMetadata: (__bridge id)replacement,
            (__bridge NSString *)kCGImageDestinationMergeMetadata: @YES,
        }, NULL);
        line([NSString stringWithFormat:@"copy returned %d", copied]);
        CFRelease(source);
        CFRelease(copy);
        printProperties(second, @"copied");

        CFRelease(replacement);
        CFRelease(metadata);
        CGImageRelease(image);
    }
    return 0;
}
