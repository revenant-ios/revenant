#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <math.h>
#import "asset_catalog_items.h"
#import "asset_catalog_expected.h"
#import "RevenantAssetCatalog.h"
#import "RevenantAssetImage.h"
#import "RevenantAssetColor.h"
#import "RevenantAssetLookup.h"

static int probeOk;
static int probeFailed;

static void report(BOOL ok, NSString *line)
{
    if (ok)
        probeOk++;
    else
        probeFailed++;
    printf("%s %s\n", ok ? "ok" : "FAIL", line.UTF8String);
    fflush(stdout);
}

static double milliseconds(CFAbsoluteTime since)
{
    return (CFAbsoluteTimeGetCurrent() - since) * 1000.0;
}

static unsigned long long fnv1a(const uint8_t *bytes, size_t length)
{
    unsigned long long hash = 1469598103934665603ULL;
    for (size_t index = 0; index < length; index++) {
        hash ^= bytes[index];
        hash *= 1099511628211ULL;
    }
    return hash;
}

static unsigned long long checksumOf(CGImageRef image, size_t *width, size_t *height)
{
    *width = CGImageGetWidth(image);
    *height = CGImageGetHeight(image);
    NSMutableData *pixels = [NSMutableData dataWithLength:*width * *height * 4];
    CGColorSpaceRef space = CGImageGetColorSpace(image) ?: CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, *width, *height, 8, *width * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGContextDrawImage(context, CGRectMake(0, 0, *width, *height), image);
    CGContextRelease(context);
    return fnv1a(pixels.bytes, pixels.length);
}

static double residentMegabytes(void)
{
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS)
        return -1;
    return info.resident_size / (1024.0 * 1024.0);
}

static RevenantAssetCatalog *catalogNamed(NSString *car, NSBundle *bundle)
{
    NSString *path = [bundle.resourcePath stringByAppendingPathComponent:car];
    CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
    RevenantAssetCatalog *catalog = [RevenantAssetCatalog catalogAtPath:path];
    printf("catalogue %s open %.3f ms\n", car.UTF8String, milliseconds(started));
    return catalog;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSBundle *bundle = [NSBundle mainBundle];
        double before = residentMegabytes();
        printf("resident before %.2f MB\n", before);
        RevenantAssetCatalog *first = catalogNamed(@"Assets.car", bundle);
        RevenantAssetCatalog *second = catalogNamed(@"Assets9.car", bundle);
        report(first != nil && second != nil, @"both catalogues open");

        NSMutableSet *timed = [NSMutableSet set];
        NSUInteger imageCount = sizeof RevenantProbeImages / sizeof RevenantProbeImages[0];
        for (NSUInteger index = 0; index < imageCount; index++) {
            const RevenantProbeImage *item = &RevenantProbeImages[index];
            RevenantAssetCatalog *catalog = [@(item->car) isEqualToString:@"Assets9.car"] ? second : first;
            NSString *label = [NSString stringWithFormat:@"image %s@%u (%s)", item->name, item->scale, item->encoding];
            RevenantAssetVariant variant = {.idiom = 1, .scale = (uint16_t)item->scale, .appearance = 0, .gamut = 0, .horizontalSizeClass = 0, .verticalSizeClass = 0};
            RevenantAssetRendition *rendition = [catalog renditionNamed:@(item->name) variant:variant layout:RevenantAssetLayoutAny];
            if (!rendition) {
                report(NO, [label stringByAppendingString:@" is not found"]);
                continue;
            }
            RevenantSpan payload = [rendition payload];
            uint32_t encoding = payload.length >= 16 && !memcmp(payload.bytes, "MLEC", 4) ? payload.bytes[8] | payload.bytes[9] << 8 : 99;
            NSString *key = [NSString stringWithFormat:@"%@/%u", @(item->car), encoding];
            CFAbsoluteTime started = CFAbsoluteTimeGetCurrent();
            NSString *reason = nil;
            CGImageRef image = RevenantAssetCreateImage(catalog, rendition, &reason);
            double elapsed = milliseconds(started);
            if (![timed containsObject:key]) {
                [timed addObject:key];
                printf("first decode %s encoding %u %.3f ms\n", item->car, encoding, elapsed);
            }
            if (!image) {
                report(NO, [label stringByAppendingFormat:@" is refused: %@", reason ?: @"malformed"]);
                continue;
            }
            size_t width = 0, height = 0;
            unsigned long long checksum = checksumOf(image, &width, &height);
            CGImageRelease(image);
            unsigned long long wanted = RevenantProbeImageChecksum[index];
            BOOL sized = width == RevenantProbeImageWidth[index] && height == RevenantProbeImageHeight[index];
            report(checksum == wanted && sized, [label stringByAppendingFormat:@" %llu %zux%zu, want %llu %ux%u", checksum, width, height, wanted, RevenantProbeImageWidth[index], RevenantProbeImageHeight[index]]);
        }

        NSUInteger colourCount = sizeof RevenantProbeColours / sizeof RevenantProbeColours[0];
        for (NSUInteger index = 0; index < colourCount; index++) {
            const RevenantProbeColour *item = &RevenantProbeColours[index];
            RevenantAssetCatalog *catalog = [@(item->car) isEqualToString:@"Assets9.car"] ? second : first;
            RevenantAssetVariant variant = {.idiom = (uint16_t)(item->idiom ? 1 : 0), .scale = 1, .appearance = 0, .gamut = 0, .horizontalSizeClass = 0, .verticalSizeClass = 0};
            RevenantColorValue colour = {0, 0, 0, 0};
            BOOL found = RevenantAssetColorNamed(catalog, @(item->name), variant, &colour, NULL);
            double *want = (double *)RevenantProbeColourValue[index];
            double tolerance = 1.5 / 255.0;
            BOOL same = found && fabs(colour.red - want[0]) <= tolerance && fabs(colour.green - want[1]) <= tolerance &&
                        fabs(colour.blue - want[2]) <= tolerance && fabs(colour.alpha - want[3]) <= tolerance;
            report(same, [NSString stringWithFormat:@"colour %s: %.4f %.4f %.4f %.4f, want %.4f %.4f %.4f %.4f", item->name, colour.red, colour.green, colour.blue, colour.alpha, want[0], want[1], want[2], want[3]]);
        }

        UIImage *pattern = [UIImage imageNamed:@"Pattern"];
        report(pattern != nil && pattern.size.width > 0, [NSString stringWithFormat:@"UIImage imageNamed:Pattern is %.0fx%.0f at scale %.0f", pattern.size.width, pattern.size.height, pattern.scale]);
        UIImage *vector = [UIImage imageNamed:@"Vector"];
        report(vector != nil, [NSString stringWithFormat:@"UIImage imageNamed:Vector is %.0fx%.0f at scale %.0f", vector.size.width, vector.size.height, vector.scale]);
        for (NSString *name in @[@"Pattern", @"Nine", @"Photo.jpg", @"Missing"]) {
            CFAbsoluteTime decoding = CFAbsoluteTimeGetCurrent();
            UIImage *image = [UIImage imageNamed:name];
            double decoded = milliseconds(decoding);
            CFAbsoluteTime repeating = CFAbsoluteTimeGetCurrent();
            UIImage *again = nil;
            for (NSUInteger index = 0; index < 100; index++)
                again = [UIImage imageNamed:name];
            BOOL wanted = ![name isEqualToString:@"Missing"];
            report((image != nil) == wanted && again == image, [NSString stringWithFormat:@"UIImage imageNamed:%@ is %@: first %.3f ms, again %.3f ms",
                                                               name, image ? (again == image ? @"kept" : @"made again") : @"nil", decoded, milliseconds(repeating) / 100]);
        }
        UIColor *brand = [UIColor colorNamed:@"Brand"];
        CGFloat red = 0, green = 0, blue = 0, alpha = 0;
        [brand getRed:&red green:&green blue:&blue alpha:&alpha];
        report(brand != nil && fabs(red - 0.2) < 0.01 && fabs(green - 0.4) < 0.01, [NSString stringWithFormat:@"UIColor colorNamed:Brand is %.3f %.3f %.3f", red, green, blue]);

        double after = residentMegabytes();
        printf("resident after %.2f MB (grew %.2f MB)\n", after, after - before);
        printf("probe items ok %d failed %d\n", probeOk, probeFailed);
        fflush(stdout);
        return probeFailed == 0 ? 0 : 1;
    }
}
