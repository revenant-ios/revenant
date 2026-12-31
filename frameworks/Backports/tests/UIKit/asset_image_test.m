#import <Foundation/Foundation.h>
#import "RevenantAssetImage.h"
#import "check.h"
#import "asset_catalog_support.h"

static RevenantAssetVariant variant(uint16_t scale)
{
    return (RevenantAssetVariant){.idiom = 1, .scale = scale, .appearance = 0, .gamut = 0, .horizontalSizeClass = 0, .verticalSizeClass = 0};
}

static NSData *canonical(CGImageRef image)
{
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    CGColorSpaceRef space = CGImageGetColorSpace(image) ?: CGColorSpaceCreateDeviceRGB();
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return pixels;
}

static NSMutableArray *coreui_images(CUICatalog *catalog, NSString *name, double scale)
{
    NSMutableArray *found = [NSMutableArray array];
    for (id lookup in asset_catalog_lookups(catalog, name))
        if ([lookup isKindOfClass:NSClassFromString(@"CUINamedImage")] && [(CUINamedImage *)lookup scale] == scale)
            [found addObject:lookup];
    return found;
}

static void check_refused(RevenantAssetCatalog *reader, NSString *name, uint16_t scale)
{
    NSString *label = [NSString stringWithFormat:@"%@ at %ux", name, scale];
    RevenantAssetRendition *rendition = [reader renditionNamed:name variant:variant(scale) layout:RevenantAssetLayoutAny];
    NSString *reason = nil;
    CGImageRef image = rendition ? RevenantAssetCreateImage(reader, rendition, &reason) : NULL;
    if (image)
        CGImageRelease(image);
    revenant_check(image == NULL && reason.length > 0, [[label stringByAppendingString:@" is refused with a reason, not drawn wrongly"] UTF8String], @"the decoder draws it or gives no reason");
}

static void check_image(CUICatalog *coreui, RevenantAssetCatalog *reader, NSString *name, uint16_t scale, BOOL template)
{
    NSString *label = [NSString stringWithFormat:@"%@ at %ux", name, scale];
    RevenantAssetRendition *rendition = [reader renditionNamed:name variant:variant(scale) layout:RevenantAssetLayoutAny];
    revenant_check(rendition != nil, [[label stringByAppendingString:@" is found in the catalogue"] UTF8String], @"no rendition");
    if (!rendition)
        return;
    NSString *reason = nil;
    CGImageRef image = RevenantAssetCreateImage(reader, rendition, &reason);
    revenant_check(image != NULL, [[label stringByAppendingString:@" decodes"] UTF8String], [NSString stringWithFormat:@"the decoder refuses it: %@", reason ?: @"malformed"]);
    if (!image)
        return;
    NSData *ours = canonical(image);
    BOOL same = NO, sizes = NO, flags = NO;
    for (CUINamedImage *lookup in coreui_images(coreui, name, scale / 1.0)) {
        CGImageRef theirs = [lookup image];
        if (!theirs)
            continue;
        if ([canonical(theirs) isEqualToData:ours]) {
            same = YES;
            sizes = CGImageGetWidth(theirs) == CGImageGetWidth(image) && CGImageGetHeight(theirs) == CGImageGetHeight(image);
            flags = [lookup isTemplate] == template;
        }
    }
    revenant_check(same, [[label stringByAppendingString:@" has the pixels CoreUI has"] UTF8String], @"no CoreUI rendition of that name and scale has these pixels");
    revenant_check(sizes, [[label stringByAppendingString:@" has the size CoreUI has"] UTF8String], @"the size differs");
    revenant_check(flags, [[label stringByAppendingString:@" is a template exactly when CoreUI says"] UTF8String], @"the template mode differs");
    revenant_check((rendition.flags & RevenantAssetFlagTemplate) != 0 == template, [[label stringByAppendingString:@" carries the template flag"] UTF8String], @"the flag is wrong");
    CGImageRelease(image);
}

static void damage(NSString *car, NSString *folder)
{
    NSData *bytes = [NSData dataWithContentsOfFile:car];
    NSMutableData *mutated = [bytes mutableCopy];
    NSUInteger index = 0;
    for (NSUInteger length = 0; length < bytes.length; length += length < 1024 ? 1 : 97) {
        NSString *path = [folder stringByAppendingPathComponent:[NSString stringWithFormat:@"cut-%lu.car", (unsigned long)index++]];
        [[bytes subdataWithRange:NSMakeRange(0, length)] writeToFile:path atomically:NO];
        RevenantAssetCatalog *catalog = [RevenantAssetCatalog catalogAtPath:path];
        for (NSString *name in @[@"Pattern", @"Gray", @"Photo"]) {
            RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant(2) layout:RevenantAssetLayoutAny];
            CGImageRef image = rendition ? RevenantAssetCreateImage(catalog, rendition, NULL) : NULL;
            if (image)
                CGImageRelease(image);
        }
    }
    for (NSUInteger offset = 0; offset < bytes.length; offset += 5) {
        uint8_t original = ((uint8_t *)mutated.mutableBytes)[offset];
        ((uint8_t *)mutated.mutableBytes)[offset] = original ^ 0xFF;
        NSString *path = [folder stringByAppendingPathComponent:[NSString stringWithFormat:@"flip-%lu.car", (unsigned long)offset]];
        [mutated writeToFile:path atomically:NO];
        RevenantAssetCatalog *catalog = [RevenantAssetCatalog catalogAtPath:path];
        for (NSString *name in @[@"Pattern", @"Gray", @"Photo"]) {
            RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant(1) layout:RevenantAssetLayoutAny];
            CGImageRef image = rendition ? RevenantAssetCreateImage(catalog, rendition, NULL) : NULL;
            if (image)
                CGImageRelease(image);
        }
        ((uint8_t *)mutated.mutableBytes)[offset] = original;
    }
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc != 3) {
            fprintf(stderr, "usage: asset_image_test WORK FIXTURE\n");
            return 2;
        }
        NSString *work = @(argv[1]);
        NSString *source = @(argv[2]);
        NSString *output = [work stringByAppendingPathComponent:@"compiled"];
        BOOL compiled = asset_catalog_compile(source, output, @"12.0");
        revenant_check(compiled, "the image fixture compiles with actool", @"actool failed or wrote no Assets.car; DEVELOPER_DIR must name an Xcode");
        if (!compiled)
            return revenant_finish();
        NSString *car = [output stringByAppendingPathComponent:@"Assets.car"];
        RevenantAssetCatalog *reader = [RevenantAssetCatalog catalogAtPath:car];
        CUICatalog *coreui = asset_catalog_coreui(car);
        revenant_check(reader != nil && coreui != nil, "the reader and CoreUI open the image catalogue", @"one of them refuses the catalogue");
        if (!reader || !coreui)
            return revenant_finish();

        check_image(coreui, reader, @"Pattern", 1, NO);
        check_image(coreui, reader, @"Pattern", 2, NO);
        check_image(coreui, reader, @"Photo", 1, NO);
        check_refused(reader, @"Gray", 1);
        check_image(coreui, reader, @"Template", 1, YES);

        NSString *folder = [work stringByAppendingPathComponent:@"damaged-images"];
        [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        damage(car, folder);
        revenant_check(YES, "damaged and truncated catalogues never crash the decoder", @"");
        [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
    }
    return revenant_finish();
}
