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

static BOOL near_pixels(NSData *a, NSData *b)
{
    if (a.length != b.length)
        return NO;
    const uint8_t *p = a.bytes, *q = b.bytes;
    for (NSUInteger i = 0; i < a.length; i++)
        if (abs((int)p[i] - (int)q[i]) > 1)
            return NO;
    return YES;
}

static void check_vector(CUICatalog *coreui, RevenantAssetCatalog *reader, NSString *name, uint16_t scale)
{
    NSString *label = [NSString stringWithFormat:@"%@ vector at %ux", name, scale];
    RevenantAssetRendition *rendition = [reader renditionNamed:name variant:variant(scale) layout:RevenantAssetLayoutVector];
    revenant_check(rendition != nil, [[label stringByAppendingString:@" is found in the catalogue"] UTF8String], @"no vector rendition");
    if (!rendition)
        return;
    NSString *reason = nil;
    CGImageRef image = RevenantAssetCreateVectorImage(rendition, scale, &reason);
    revenant_check(image != NULL, [[label stringByAppendingString:@" is drawn"] UTF8String], [NSString stringWithFormat:@"the PDF is refused: %@", reason ?: @"malformed"]);
    if (!image)
        return;
    NSData *ours = canonical(image);
    BOOL same = NO;
    for (id lookup in coreui_images(coreui, name, scale)) {
        CGImageRef theirs = [(CUINamedImage *)lookup image];
        if (theirs && [(CUINamedImage *)lookup isVectorBased] && near_pixels(canonical(theirs), ours))
            same = YES;
    }
    revenant_check(same, [[label stringByAppendingString:@" matches the raster CoreUI holds for it, to one step"] UTF8String], @"the PDF drawing differs from the raster by more than one step");
    CGImageRelease(image);
}

static BOOL native_gray_equal(CGImageRef theirs, CGImageRef ours)
{
    size_t w = CGImageGetWidth(ours), h = CGImageGetHeight(ours);
    if (CGImageGetWidth(theirs) != w || CGImageGetHeight(theirs) != h)
        return NO;
    NSMutableData *pixels = [NSMutableData dataWithLength:w * h * 4];
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, w, h, 8, w * 4, CGImageGetColorSpace(ours), kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGContextDrawImage(context, CGRectMake(0, 0, w, h), ours);
    CGContextRelease(context);
    NSData *native = (__bridge_transfer NSData *)CGDataProviderCopyData(CGImageGetDataProvider(theirs));
    size_t stride = CGImageGetBytesPerRow(theirs);
    const uint8_t *n = native.bytes, *o = pixels.bytes;
    for (size_t y = 0; y < h; y++)
        for (size_t x = 0; x < w; x++)
            if (o[(y * w + x) * 4] != n[y * stride + x * 2] || o[(y * w + x) * 4 + 3] != n[y * stride + x * 2 + 1])
                return NO;
    return YES;
}

static void check_encoded(CUICatalog *coreui, RevenantAssetCatalog *reader, NSString *name, uint16_t scale, uint32_t encoding)
{
    NSString *label = [NSString stringWithFormat:@"%@ at %ux", name, scale];
    RevenantAssetRendition *rendition = [reader renditionNamed:name variant:variant(scale) layout:RevenantAssetLayoutAny];
    revenant_check(rendition != nil, [[label stringByAppendingString:@" is found in the catalogue"] UTF8String], @"no rendition");
    if (!rendition)
        return;
    RevenantSpan payload = [rendition payload];
    uint32_t held = 0;
    if (payload.length >= 16 && !memcmp(payload.bytes, "MLEC", 4))
        held = payload.bytes[8] | payload.bytes[9] << 8 | payload.bytes[10] << 16 | payload.bytes[11] << 24;
    revenant_check(held == encoding, [[label stringByAppendingFormat:@" is stored with encoding %u", encoding] UTF8String], [NSString stringWithFormat:@"the rendition is stored with encoding %u", held]);
    NSString *reason = nil;
    CGImageRef image = RevenantAssetCreateImage(reader, rendition, &reason);
    revenant_check(image != NULL, [[label stringByAppendingString:@" decodes"] UTF8String], [NSString stringWithFormat:@"the decoder refuses it: %@", reason ?: @"malformed"]);
    if (!image)
        return;
    BOOL same = NO;
    for (id lookup in coreui_images(coreui, name, scale)) {
        CGImageRef theirs = [(CUINamedImage *)lookup image];
        NSString *appearance = [(CUINamedImage *)lookup appearance];
        if (!theirs || (appearance && ![@[@"UIAppearanceAny", @"NSAppearanceNameSystem", @"NSAppearanceNameAqua"] containsObject:appearance]))
            continue;
        if (CGImageGetBitsPerPixel(theirs) == 16 ? native_gray_equal(theirs, image) : [canonical(theirs) isEqualToData:canonical(image)])
            same = YES;
    }
    revenant_check(same, [[label stringByAppendingString:@" has the pixels CoreUI has"] UTF8String], @"CoreUI has different pixels");
    CGImageRelease(image);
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
        for (NSString *name in @[@"Pattern", @"Gray", @"Photo", @"Nine", @"Horizontal", @"AlignedNine"]) {
            RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant(2) layout:RevenantAssetLayoutAny];
            CGImageRef image = rendition ? RevenantAssetCreateImage(catalog, rendition, NULL) : NULL;
            if (image)
                CGImageRelease(image);
            RevenantAssetResizing resizing;
            if (rendition)
                (void)RevenantAssetResizingOf(rendition, &resizing, NULL);
        }
    }
    for (NSUInteger offset = 0; offset < bytes.length; offset += 5) {
        uint8_t original = ((uint8_t *)mutated.mutableBytes)[offset];
        ((uint8_t *)mutated.mutableBytes)[offset] = original ^ 0xFF;
        NSString *path = [folder stringByAppendingPathComponent:[NSString stringWithFormat:@"flip-%lu.car", (unsigned long)offset]];
        [mutated writeToFile:path atomically:NO];
        RevenantAssetCatalog *catalog = [RevenantAssetCatalog catalogAtPath:path];
        for (NSString *name in @[@"Pattern", @"Gray", @"Photo", @"Nine", @"Horizontal", @"AlignedNine"]) {
            RevenantAssetRendition *rendition = [catalog renditionNamed:name variant:variant(1) layout:RevenantAssetLayoutAny];
            CGImageRef image = rendition ? RevenantAssetCreateImage(catalog, rendition, NULL) : NULL;
            if (image)
                CGImageRelease(image);
            RevenantAssetResizing resizing;
            if (rendition)
                (void)RevenantAssetResizingOf(rendition, &resizing, NULL);
        }
        ((uint8_t *)mutated.mutableBytes)[offset] = original;
    }
}

static BOOL same_insets(OracleEdgeInsets oracle, RevenantAssetInsets ours)
{
    return fabs(oracle.top - ours.top) < 1e-9 && fabs(oracle.left - ours.left) < 1e-9 && fabs(oracle.bottom - ours.bottom) < 1e-9 && fabs(oracle.right - ours.right) < 1e-9;
}

static void check_resizing(CUICatalog *coreui, RevenantAssetCatalog *reader, NSString *name, uint16_t scale)
{
    NSString *label = [NSString stringWithFormat:@"%@ resizing and alignment at %ux", name, scale];
    RevenantAssetRendition *rendition = [reader renditionNamed:name variant:variant(scale) layout:RevenantAssetLayoutAny];
    revenant_check(rendition != nil, [[label stringByAppendingString:@" finds the rendition"] UTF8String], @"no rendition");
    if (!rendition)
        return;
    CUINamedImage *theirs = nil;
    for (id lookup in coreui_images(coreui, name, scale))
        if (!theirs && [[(CUINamedImage *)lookup appearance] isEqualToString:@"UIAppearanceAny"])
            theirs = lookup;
    revenant_check(theirs != nil, [[label stringByAppendingString:@" is held by CoreUI"] UTF8String], @"CoreUI has no light image");
    if (!theirs)
        return;
    RevenantAssetResizing ours;
    NSString *reason = nil;
    BOOL described = RevenantAssetResizingOf(rendition, &ours, &reason);
    revenant_check(described, [[label stringByAppendingString:@" is read"] UTF8String], [NSString stringWithFormat:@"refused: %@", reason ?: @"malformed"]);
    if (!described)
        return;
    revenant_check(ours.sliced == [theirs hasSliceInformation], [[label stringByAppendingString:@" is sliced as CoreUI slices it"] UTF8String], @"the slicing differs");
    if (ours.sliced) {
        revenant_check((NSInteger)ours.mode == [theirs resizingMode], [[label stringByAppendingString:@" has CoreUI's resizing mode"] UTF8String], @"the resizing mode differs");
        revenant_check(same_insets([theirs edgeInsets], ours.capInsets), [[label stringByAppendingString:@" has CoreUI's cap insets"] UTF8String], @"the cap insets differ");
    }
    revenant_check(ours.aligned == [theirs hasAlignmentInformation], [[label stringByAppendingString:@" has alignment information as CoreUI does"] UTF8String], @"the alignment presence differs");
    if (ours.aligned)
        revenant_check(same_insets([theirs alignmentEdgeInsets], ours.alignmentInsets), [[label stringByAppendingString:@" has CoreUI's alignment insets"] UTF8String], @"the alignment insets differ");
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

        NSString *uncompressed = [work stringByAppendingPathComponent:@"compiled-7.0"];
        if (asset_catalog_compile(source, uncompressed, @"7.0")) {
            NSString *old = [uncompressed stringByAppendingPathComponent:@"Assets.car"];
            RevenantAssetCatalog *old7 = [RevenantAssetCatalog catalogAtPath:old];
            CUICatalog *coreui7 = asset_catalog_coreui(old);
            revenant_check(old7 != nil && coreui7 != nil, "the 7.0 image catalogue opens in the reader and in CoreUI", @"one of them refuses it");
            check_encoded(coreui7, old7, @"Pattern", 1, 0);
            check_encoded(coreui7, old7, @"Vector", 1, 1);
            check_encoded(coreui7, old7, @"Vector", 3, 2);
        } else {
            revenant_check(NO, "the image fixture compiles for iOS 7", @"actool failed at 7.0");
        }
        NSString *lzfse = [work stringByAppendingPathComponent:@"compiled-9.0"];
        if (asset_catalog_compile(source, lzfse, @"9.0")) {
            NSString *car9 = [lzfse stringByAppendingPathComponent:@"Assets.car"];
            RevenantAssetCatalog *reader9 = [RevenantAssetCatalog catalogAtPath:car9];
            CUICatalog *coreui9 = asset_catalog_coreui(car9);
            revenant_check(reader9 != nil && coreui9 != nil, "the 9.0 image catalogue opens in the reader and in CoreUI", @"one of them refuses it");
            check_encoded(coreui9, reader9, @"Vector", 3, 4);
            check_encoded(coreui9, reader9, @"Gray", 1, 1);
        } else {
            revenant_check(NO, "the image fixture compiles for iOS 9", @"actool failed at 9.0");
        }

        check_image(coreui, reader, @"Pattern", 1, NO);
        check_image(coreui, reader, @"Pattern", 2, NO);
        check_image(coreui, reader, @"Photo", 1, NO);
        check_encoded(coreui, reader, @"Gray", 1, 10);
        check_vector(coreui, reader, @"Vector", 1);
        check_vector(coreui, reader, @"Vector", 2);
        check_vector(coreui, reader, @"Vector", 3);
        check_image(coreui, reader, @"Template", 1, YES);
        for (uint16_t scale = 1; scale <= 2; scale++) {
            check_resizing(coreui, reader, @"Nine", scale);
            check_resizing(coreui, reader, @"Tile", scale);
            check_resizing(coreui, reader, @"Horizontal", scale);
            check_resizing(coreui, reader, @"Vertical", scale);
            check_resizing(coreui, reader, @"Aligned", scale);
            check_resizing(coreui, reader, @"AlignedNine", scale);
        }

        NSString *folder = [work stringByAppendingPathComponent:@"damaged-images"];
        [[NSFileManager defaultManager] createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
        damage(car, folder);
        revenant_check(YES, "damaged and truncated catalogues never crash the decoder", @"");
        [[NSFileManager defaultManager] removeItemAtPath:folder error:NULL];
    }
    return revenant_finish();
}
