#import "../app/revenant_check.h"
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <UIKit/UIKit.h>

REVENANT_CASE(coregraphics_image_type)
{
    BOOL flip = (BOOL)negative;
    void (^expect)(NSString *, CGImageRef, NSString *) = ^(NSString *what, CGImageRef image, NSString *type) {
        NSString *found = image ? (__bridge NSString *)CGImageGetUTType(image) : @"no image";
        revenant_expect_true(what, (found == type || [found isEqualToString:type]) != flip, [NSString stringWithFormat:@"%@, expected %@", found, type]);
        CGImageRelease(image);
    };
    UIGraphicsBeginImageContext(CGSizeMake(16, 16));
    UIImage *drawn = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    expect(@"a drawn image has no type", CGImageRetain(drawn.CGImage), nil);
    NSDictionary *encoded = @{@"public.png": UIImagePNGRepresentation(drawn), @"public.jpeg": UIImageJPEGRepresentation(drawn, 0.8)};
    NSDictionary *smaller = @{(__bridge id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (__bridge id)kCGImageSourceThumbnailMaxPixelSize: @8};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    for (NSString *type in encoded) {
        CFDataRef data = (__bridge CFDataRef)encoded[type];
        CGImageSourceRef source = CGImageSourceCreateWithData(data, NULL);
        CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
        expect(@"a thumbnail has no type", CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)smaller), nil);
        CFRelease(source);
        expect(@"a copy has the type of its image", CGImageCreateCopy(image), type);
        expect(@"a copy in another colour space has the type of its image", CGImageCreateCopyWithColorSpace(image, space), type);
        expect(@"a part of an image has no type", CGImageCreateWithImageInRect(image, CGRectMake(0, 0, 4, 4)), nil);
        expect(@"an image has the type of its source, which may be gone", image, type);
        CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
        BOOL png = [type isEqualToString:@"public.png"];
        expect(@"an image made from a provider has the type of the function", png ? CGImageCreateWithPNGDataProvider(provider, NULL, true, kCGRenderingIntentDefault)
                                                                                  : CGImageCreateWithJPEGDataProvider(provider, NULL, true, kCGRenderingIntentDefault), type);
        CGDataProviderRelease(provider);
    }
    CGColorSpaceRelease(space);
}
