#import <Foundation/Foundation.h>
#import <math.h>
#import "asset_catalog_items.h"
#import "asset_catalog_support.h"

static unsigned long long fnv1a(const uint8_t *bytes, size_t length)
{
    unsigned long long hash = 1469598103934665603ULL;
    for (size_t index = 0; index < length; index++) {
        hash ^= bytes[index];
        hash *= 1099511628211ULL;
    }
    return hash;
}

static NSData *premultiplied(CGImageRef image, size_t *width, size_t *height)
{
    *width = CGImageGetWidth(image);
    *height = CGImageGetHeight(image);
    if (CGImageGetBitsPerPixel(image) == 16 && CGColorSpaceGetNumberOfComponents(CGImageGetColorSpace(image)) == 1) {
        NSData *native = (__bridge_transfer NSData *)CGDataProviderCopyData(CGImageGetDataProvider(image));
        size_t stride = CGImageGetBytesPerRow(image);
        NSMutableData *out = [NSMutableData dataWithLength:*width * *height * 4];
        uint8_t *o = out.mutableBytes;
        const uint8_t *n = native.bytes;
        for (size_t y = 0; y < *height; y++)
            for (size_t x = 0; x < *width; x++) {
                uint8_t gray = n[y * stride + x * 2], alpha = n[y * stride + x * 2 + 1];
                uint8_t *pixel = o + (y * *width + x) * 4;
                pixel[0] = pixel[1] = pixel[2] = gray;
                pixel[3] = alpha;
            }
        return out;
    }
    NSMutableData *out = [NSMutableData dataWithLength:*width * *height * 4];
    CGContextRef context = CGBitmapContextCreate(out.mutableBytes, *width, *height, 8, *width * 4, CGImageGetColorSpace(image), kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGContextDrawImage(context, CGRectMake(0, 0, *width, *height), image);
    CGContextRelease(context);
    return out;
}

static CUICatalog *catalogFor(const char *car, NSString *folder)
{
    return asset_catalog_coreui([folder stringByAppendingPathComponent:@(car)]);
}

static BOOL lightAppearance(NSString *appearance)
{
    return !appearance || [@[@"UIAppearanceAny", @"NSAppearanceNameSystem", @"NSAppearanceNameAqua"] containsObject:appearance];
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) {
            fprintf(stderr, "usage: asset_catalog_expected FOLDER-OF-CARS OUTPUT-HEADER\n");
            return 2;
        }
        NSString *folder = @(argv[1]);
        NSString *output = @(argv[2]);
        NSMutableString *header = [NSMutableString string];
        NSMutableString *widths = [NSMutableString string];
        NSMutableString *heights = [NSMutableString string];
        NSUInteger count = sizeof RevenantProbeImages / sizeof RevenantProbeImages[0];
        [header appendString:@"static const unsigned long long RevenantProbeImageChecksum[] = {"];
        for (NSUInteger index = 0; index < count; index++) {
            const RevenantProbeImage *item = &RevenantProbeImages[index];
            CUICatalog *catalog = catalogFor(item->car, folder);
            CGImageRef best = NULL;
            for (id lookup in asset_catalog_lookups(catalog, @(item->name))) {
                if (![lookup isKindOfClass:NSClassFromString(@"CUINamedImage")])
                    continue;
                if ((unsigned)[(CUINamedImage *)lookup scale] != item->scale || !lightAppearance([(CUINamedImage *)lookup appearance]))
                    continue;
                CGImageRef image = [(CUINamedImage *)lookup image];
                if (image) {
                    best = image;
                    break;
                }
            }
            if (!best) {
                fprintf(stderr, "no CoreUI image for %s@%u in %s\n", item->name, item->scale, item->car);
                return 1;
            }
            size_t width = 0, height = 0;
            NSData *pixels = premultiplied(best, &width, &height);
            [header appendFormat:@"%s%lluull", index ? ", " : "", fnv1a(pixels.bytes, pixels.length)];
            [widths appendFormat:@"%s%zu", index ? ", " : "", width];
            [heights appendFormat:@"%s%zu", index ? ", " : "", height];
        }
        [header appendString:@"};\nstatic const unsigned RevenantProbeImageWidth[] = {"];
        [header appendString:widths];
        [header appendString:@"};\nstatic const unsigned RevenantProbeImageHeight[] = {"];
        [header appendString:heights];
        [header appendString:@"};\n"];
        NSUInteger colours = sizeof RevenantProbeColours / sizeof RevenantProbeColours[0];
        [header appendString:@"static const double RevenantProbeColourValue[][4] = {"];
        for (NSUInteger index = 0; index < colours; index++) {
            const RevenantProbeColour *item = &RevenantProbeColours[index];
            CUICatalog *catalog = catalogFor(item->car, folder);
            BOOL found = NO;
            double components[4] = {0, 0, 0, 0};
            for (id lookup in asset_catalog_lookups(catalog, @(item->name))) {
                if (![lookup isKindOfClass:NSClassFromString(@"CUINamedColor")] || (unsigned)[lookup idiom] != item->idiom || !lightAppearance([lookup appearance]))
                    continue;
                CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
                CGColorRef converted = CGColorCreateCopyByMatchingToColorSpace(space, kCGRenderingIntentDefault, [(CUINamedColor *)lookup cgColor], NULL);
                const CGFloat *c = CGColorGetComponents(converted);
                for (int k = 0; k < 4; k++) {
                    double v = c[k];
                    components[k] = v < 0 ? 0 : (v > 1 ? 1 : v);
                }
                CGColorRelease(converted);
                CGColorSpaceRelease(space);
                found = YES;
                break;
            }
            if (!found) {
                fprintf(stderr, "no CoreUI colour %s for idiom %u\n", item->name, item->idiom);
                return 1;
            }
            [header appendFormat:@"%s{%.17g, %.17g, %.17g, %.17g}", index ? ", " : "", components[0], components[1], components[2], components[3]];
        }
        [header appendString:@"};\n"];
        [header writeToFile:output atomically:NO encoding:NSUTF8StringEncoding error:NULL];
        printf("wrote %lu image and %lu colour expectations\n", (unsigned long)count, (unsigned long)colours);
    }
    return 0;
}
