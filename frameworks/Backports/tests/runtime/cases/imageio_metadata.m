#import "../app/revenant_check.h"
#import "imageio_sample.h"
#import "imageio_depth.h"
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <string.h>

static NSData *revenant_imageio_sample(void)
{
    return [NSData dataWithBytes:revenant_imageio_sample_jpeg length:revenant_imageio_sample_jpeg_length];
}

static NSData *revenant_imageio_depth(void)
{
    return [NSData dataWithBytes:revenant_imageio_depth_jpeg length:revenant_imageio_depth_jpeg_length];
}

static NSData *revenant_imageio_xmp_packet(NSData *jpeg)
{
    static const char signature[] = "http://ns.adobe.com/xap/1.0/";
    const uint8_t *bytes = jpeg.bytes;
    NSUInteger length = jpeg.length;
    for (NSUInteger index = 2; index + 4 < length; index++) {
        if (bytes[index] != 0xFF || bytes[index + 1] != 0xE1)
            continue;
        NSUInteger segment = ((NSUInteger)bytes[index + 2] << 8) | bytes[index + 3];
        NSUInteger payload = index + 4;
        if (segment >= 2 + sizeof signature && payload + sizeof signature <= length && memcmp(bytes + payload, signature, sizeof signature - 1) == 0)
            return [NSData dataWithBytes:bytes + payload + sizeof signature length:segment - 2 - sizeof signature];
    }
    return nil;
}

static NSString *revenant_imageio_string(CGImageMetadataRef metadata, NSString *path)
{
    CFStringRef value = CGImageMetadataCopyStringValueWithPath(metadata, NULL, (__bridge CFStringRef)path);
    return (__bridge_transfer NSString *)value;
}

static NSData *revenant_imageio_pixels(CGImageRef image)
{
    size_t width = CGImageGetWidth(image);
    size_t height = CGImageGetHeight(image);
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return pixels;
}

static CGImageRef revenant_imageio_image(void)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, 16, 12, 8, 0, space, kCGImageAlphaPremultipliedLast);
    CGContextSetRGBFillColor(context, 0.2, 0.6, 0.9, 1);
    CGContextFillRect(context, CGRectMake(0, 0, 8, 12));
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return image;
}

static NSDictionary *revenant_imageio_properties(NSData *data)
{
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    NSDictionary *properties = (__bridge_transfer NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source, 0, NULL);
    CFRelease(source);
    return properties ?: @{};
}

REVENANT_CASE(imageio_metadata)
{
    NSData *jpeg = revenant_imageio_sample();
    NSData *packet = revenant_imageio_xmp_packet(jpeg);
    revenant_expect_true(@"the sample JPEG carries an XMP packet in its APP1 segment", (packet != nil) != (BOOL)negative, @"no APP1 XMP segment");

    CGImageMetadataRef parsed = packet ? CGImageMetadataCreateFromXMPData((__bridge CFDataRef)packet) : NULL;
    revenant_expect_true(@"the XMP packet of a JPEG parses", (parsed != NULL) != (BOOL)negative, @"CGImageMetadataCreateFromXMPData returned NULL");
    if (parsed) {
        revenant_expect_string(@"xmp:Rating of the parsed packet", revenant_imageio_string(parsed, @"xmp:Rating") ?: @"nil", negative ? @"5" : @"4");
        CFDataRef written = CGImageMetadataCreateXMPData(parsed, NULL);
        revenant_expect_true(@"the parsed packet writes again", written != NULL, @"CGImageMetadataCreateXMPData returned NULL");
        if (written)
            CFRelease(written);
        CFRelease(parsed);
    }

    NSDictionary *properties = revenant_imageio_properties(jpeg);
    NSDictionary *gps = properties[(__bridge NSString *)kCGImagePropertyGPSDictionary];
    revenant_expect_real(@"GPS latitude of the sample", [gps[(__bridge NSString *)kCGImagePropertyGPSLatitude] doubleValue], negative ? 0 : 37.5, 1e-6);
    revenant_expect_string(@"GPS latitude reference of the sample", gps[(__bridge NSString *)kCGImagePropertyGPSLatitudeRef] ?: @"nil", negative ? @"S" : @"N");
    revenant_expect_string(@"GPS longitude reference of the sample", gps[(__bridge NSString *)kCGImagePropertyGPSLongitudeRef] ?: @"nil", @"W");
    NSDictionary *exif = properties[(__bridge NSString *)kCGImagePropertyExifDictionary];
    revenant_expect_string(@"EXIF DateTimeOriginal of the sample", exif[(__bridge NSString *)kCGImagePropertyExifDateTimeOriginal] ?: @"nil", @"2020:01:02 03:04:05");
    NSDictionary *tiff = properties[(__bridge NSString *)kCGImagePropertyTIFFDictionary];
    revenant_expect_string(@"TIFF Make of the sample", tiff[(__bridge NSString *)kCGImagePropertyTIFFMake] ?: @"nil", @"Acme");
    revenant_expect_string(@"TIFF Model of the sample", tiff[(__bridge NSString *)kCGImagePropertyTIFFModel] ?: @"nil", @"M1");

    CGImageMetadataRef written = CGImageMetadataCreateMutable();
    CGImageMetadataSetValueMatchingImageProperty(written, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel, CFSTR("Written"));
    CGImageRef image = revenant_imageio_image();
    NSMutableData *output = [NSMutableData data];
    CGImageDestinationRef destination = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)output, CFSTR("public.jpeg"), 1, NULL);
    CGImageDestinationAddImageAndMetadata(destination, image, written, NULL);
    BOOL finalized = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    revenant_expect_true(@"AddImageAndMetadata writes a JPEG", finalized && output.length > 0 && !negative, @"CGImageDestinationFinalize failed");
    revenant_expect_string(@"the written TIFF Model reads back", revenant_imageio_properties(output)[(__bridge NSString *)kCGImagePropertyTIFFDictionary][(__bridge NSString *)kCGImagePropertyTIFFModel] ?: @"nil", @"Written");

    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)jpeg, NULL);
    NSMutableData *copy = [NSMutableData data];
    CGImageMetadataRef replacement = CGImageMetadataCreateMutable();
    CGImageMetadataSetValueMatchingImageProperty(replacement, kCGImagePropertyTIFFDictionary, kCGImagePropertyTIFFModel, CFSTR("NewModel"));
    CGImageDestinationRef copier = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)copy, CFSTR("public.jpeg"), 1, NULL);
    BOOL copied = CGImageDestinationCopyImageSource(copier, source, (__bridge CFDictionaryRef)@{
        (__bridge NSString *)kCGImageDestinationMetadata: (__bridge id)replacement,
        (__bridge NSString *)kCGImageDestinationMergeMetadata: @YES,
    }, NULL);
    CFRelease(copier);
    revenant_expect_true(@"CopyImageSource returns true", copied != (BOOL)negative, @"CopyImageSource returned false");
    NSDictionary *copiedTIFF = revenant_imageio_properties(copy)[(__bridge NSString *)kCGImagePropertyTIFFDictionary];
    revenant_expect_string(@"the copied TIFF Model is the replacement", copiedTIFF[(__bridge NSString *)kCGImagePropertyTIFFModel] ?: @"nil", @"NewModel");
    revenant_expect_string(@"the copied TIFF Make is kept by the merge", copiedTIFF[(__bridge NSString *)kCGImagePropertyTIFFMake] ?: @"nil", @"Acme");
    CGImageRef sourceImage = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CGImageSourceRef copiedSource = CGImageSourceCreateWithData((__bridge CFDataRef)copy, NULL);
    CGImageRef copiedImage = CGImageSourceCreateImageAtIndex(copiedSource, 0, NULL);
    BOOL samePixels = sourceImage && copiedImage && [revenant_imageio_pixels(sourceImage) isEqualToData:revenant_imageio_pixels(copiedImage)];
    revenant_expect_true(@"iOS 6 AddImageFromSource re-encodes the copied JPEG, so its pixels differ from the source", (!samePixels) != (BOOL)negative,
                         @"the copied pixels equal the source pixels");
    if (sourceImage)
        CGImageRelease(sourceImage);
    if (copiedImage)
        CGImageRelease(copiedImage);
    CFRelease(copiedSource);
    CFRelease(replacement);
    CFRelease(written);
    CGImageRelease(image);

    NSData *depth = revenant_imageio_depth();
    CGImageSourceRef depthSource = CGImageSourceCreateWithData((__bridge CFDataRef)depth, NULL);
    revenant_expect_integer(@"the depth JPEG opens with one image", CGImageSourceGetCount(depthSource), 1);
    CGImageRef primary = CGImageSourceCreateImageAtIndex(depthSource, CGImageSourceGetPrimaryImageIndex(depthSource), NULL);
    revenant_expect_true(@"the primary image of the depth JPEG decodes", (primary != NULL) != (BOOL)negative, @"CGImageSourceCreateImageAtIndex returned NULL");
    if (primary)
        CGImageRelease(primary);
    CFDictionaryRef auxiliary = CGImageSourceCopyAuxiliaryDataInfoAtIndex(depthSource, 0, CFSTR("kCGImageAuxiliaryDataTypeDepth"));
    revenant_expect_true(@"the depth map is NULL on iOS 6, which does not parse JPEG auxiliary images", (auxiliary == NULL) != (BOOL)negative,
                         @"CopyAuxiliaryDataInfoAtIndex returned a dictionary");
    if (auxiliary)
        CFRelease(auxiliary);
    CFRelease(depthSource);
    CFRelease(source);
}
