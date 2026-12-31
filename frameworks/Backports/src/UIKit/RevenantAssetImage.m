#import "RevenantAssetImage.h"
#import "RevenantAssetStream.h"
#import "RevenantAssetDeepmap.h"
#import <ImageIO/ImageIO.h>
#import <compression.h>
#import <math.h>
#import <stdlib.h>
#import <string.h>

static const size_t RevenantMaximumBytes = 256 << 20;
static const size_t RevenantBitmapHeaderLength = 16;
static const size_t RevenantChunkHeaderLength = 20;
static const uint32_t RevenantMaximumChunks = 65536;
static const uint32_t RevenantBitmapChunksFollow = 1;
static const uint32_t RevenantBitmapOpaque = 2;
static const uint32_t RevenantLayoutInternalLink = 1003;
static const uint32_t RevenantResourceSlices = 1001;
static const uint32_t RevenantResourceMetrics = 1003;
static const uint32_t RevenantResourceOrientation = 1006;
static const uint32_t RevenantResourceRowBytes = 1007;
static const uint32_t RevenantResourceInternalLink = 1010;
static const uint32_t RevenantPaletteMagic = 0xcafef00d;
static const size_t RevenantPaletteHeaderLength = 10;
static const uint32_t RevenantPaletteMaximumColors = 4096;

static size_t RevenantPixelBytes(NSString *format)
{
    if ([format isEqualToString:@"ARGB"])
        return 4;
    if ([format isEqualToString:@"GA8 "] || [format isEqualToString:@"RGB5"])
        return 2;
    if ([format isEqualToString:@"GRAY"])
        return 1;
    return 0;
}

static uint32_t RevenantRLEEncoding(NSString *format)
{
    if ([format isEqualToString:@"ARGB"])
        return 4;
    if ([format isEqualToString:@"GRAY"])
        return 1;
    return 3;
}

static BOOL RevenantParseBitmap(RevenantSpan payload, uint32_t *flags, uint32_t *encoding, NSMutableArray<NSData *> *datas, NSMutableArray<NSNumber *> *rows)
{
    uint32_t length = 0;
    if (payload.length < RevenantBitmapHeaderLength || memcmp(payload.bytes, "MLEC", 4) || !RevenantReadLE32(payload, 4, flags) ||
        !RevenantReadLE32(payload, 8, encoding) || !RevenantReadLE32(payload, 12, &length))
        return NO;
    if (!(*flags & RevenantBitmapChunksFollow)) {
        if (length != payload.length - RevenantBitmapHeaderLength)
            return NO;
        [datas addObject:[NSData dataWithBytes:payload.bytes + RevenantBitmapHeaderLength length:length]];
        [rows addObject:@0];
        return YES;
    }
    if (length == 0 || length > RevenantMaximumChunks || (size_t)length * RevenantChunkHeaderLength > payload.length - RevenantBitmapHeaderLength)
        return NO;
    size_t cursor = RevenantBitmapHeaderLength;
    for (uint32_t index = 0; index < length; index++) {
        uint32_t chunkRows = 0, chunkLength = 0;
        if (payload.length - cursor < RevenantChunkHeaderLength || memcmp(payload.bytes + cursor, "KCBC", 4))
            return NO;
        if (!RevenantReadLE32(payload, cursor + 12, &chunkRows) || !RevenantReadLE32(payload, cursor + 16, &chunkLength))
            return NO;
        RevenantSpan data = RevenantSubspan(payload, cursor + RevenantChunkHeaderLength, chunkLength);
        if (!data.bytes && chunkLength)
            return NO;
        [datas addObject:[NSData dataWithBytes:data.bytes length:data.length]];
        [rows addObject:@(chunkRows)];
        cursor += RevenantChunkHeaderLength + chunkLength;
    }
    return cursor == payload.length;
}

static NSData *RevenantPaletteBGRA(RevenantSpan input, uint32_t width, uint32_t rows, BOOL opaque)
{
    NSData *decoded = nil;
    RevenantSpan data = input;
    if (RevenantAssetIsAppleStream(input)) {
        size_t limit = RevenantPaletteHeaderLength + RevenantPaletteMaximumColors * 4 + ((width * 2 + 1) & ~(size_t)1) * rows;
        if (limit > RevenantMaximumBytes)
            limit = RevenantMaximumBytes;
        decoded = RevenantAssetDecodeAppleStreams(input, limit);
        if (!decoded)
            return nil;
        data = (RevenantSpan){decoded.bytes, decoded.length};
    }
    uint32_t magic = 0, version = 0;
    uint16_t count = 0;
    if (!RevenantReadLE32(data, 0, &magic) || magic != RevenantPaletteMagic || !RevenantReadLE32(data, 4, &version) || version > 1 ||
        !RevenantReadLE16(data, 8, &count) || count == 0 || count > RevenantPaletteMaximumColors || data.length - RevenantPaletteHeaderLength < (size_t)count * 4)
        return nil;
    unsigned indexBits = 1;
    while (count > 1u << indexBits)
        indexBits *= 2;
    size_t rowBytes = ((width * indexBits + 15) / 16) * 2;
    RevenantSpan colors = RevenantSubspan(data, RevenantPaletteHeaderLength, (size_t)count * 4);
    RevenantSpan indices = RevenantSubspan(data, RevenantPaletteHeaderLength + (size_t)count * 4, data.length - RevenantPaletteHeaderLength - (size_t)count * 4);
    if (indices.length != rowBytes * rows)
        return nil;
    NSMutableData *pixels = [NSMutableData dataWithLength:(size_t)width * rows * 4];
    uint8_t *out = pixels.mutableBytes;
    for (uint32_t y = 0; y < rows; y++)
        for (uint32_t x = 0; x < width; x++) {
            size_t bit = (size_t)x * indexBits;
            uint16_t word = 0;
            RevenantReadLE16(indices, y * rowBytes + (bit / 16) * 2, &word);
            unsigned index = (word >> (16 - indexBits - bit % 16)) & ((1u << indexBits) - 1);
            if (index >= count)
                return nil;
            const uint8_t *entry = colors.bytes + index * 4;
            uint8_t *dst = out + ((size_t)y * width + x) * 4;
            dst[0] = entry[3];
            dst[1] = entry[2];
            dst[2] = entry[1];
            dst[3] = opaque ? 255 : entry[0];
        }
    return pixels;
}

static NSData *RevenantDecodeRLE(RevenantSpan data, uint32_t width, uint32_t rows, size_t stride, NSString *format)
{
    size_t bpp = RevenantPixelBytes(format);
    uint32_t encoding = RevenantRLEEncoding(format), stored = 0, storedWidth = 0, storedRows = 0;
    if (data.length < 12 || data.length > RevenantMaximumBytes || rows > (data.length - 12) / 4)
        return nil;
    if (!RevenantReadLE32(data, 0, &stored) || stored != encoding || !RevenantReadLE32(data, 4, &storedWidth) || !RevenantReadLE32(data, 8, &storedRows) ||
        storedWidth != width || storedRows != rows)
        return nil;
    NSMutableData *out = [NSMutableData dataWithLength:stride * rows];
    uint8_t *base = out.mutableBytes;
    size_t headerSize = 12 + 4 * (size_t)rows;
    for (uint32_t y = 0; y < rows; y++) {
        uint32_t start = 0;
        if (!RevenantReadLE32(data, 12 + 4 * (size_t)y, &start) || start < headerSize || start >= data.length)
            return nil;
        RevenantSpan row = RevenantSubspan(data, start, data.length - start);
        size_t cursor = 0;
        for (uint32_t x = 0; x < width;) {
            uint32_t control = 0;
            if (!RevenantReadLE32(row, cursor, &control))
                return nil;
            cursor += 4;
            uint32_t count = control & 0xffffff;
            if (count == 0 || count > width - x)
                return nil;
            uint8_t *dst = base + y * stride + (size_t)x * bpp;
            if (control >> 24 == 0) {
                if (row.length - cursor < count * bpp)
                    return nil;
                memcpy(dst, row.bytes + cursor, count * bpp);
                cursor += count * bpp;
            } else if (control >> 24 == 0x80) {
                if (row.length - cursor < bpp)
                    return nil;
                for (uint32_t i = 0; i < count; i++)
                    memcpy(dst + i * bpp, row.bytes + cursor, bpp);
                cursor += bpp;
            } else {
                return nil;
            }
            x += count;
        }
    }
    return out;
}

static void RevenantFormatToBGRA(NSString *format, const uint8_t *src, size_t stride, uint32_t width, uint32_t height, BOOL opaque, uint8_t *dst)
{
    size_t bpp = RevenantPixelBytes(format);
    for (uint32_t y = 0; y < height; y++)
        for (uint32_t x = 0; x < width; x++) {
            const uint8_t *s = src + y * stride + (size_t)x * bpp;
            uint8_t *d = dst + ((size_t)y * width + x) * 4;
            if ([format isEqualToString:@"ARGB"]) {
                d[0] = s[0];
                d[1] = s[1];
                d[2] = s[2];
                d[3] = opaque ? 255 : s[3];
            } else if ([format isEqualToString:@"GA8 "]) {
                d[0] = d[1] = d[2] = s[0];
                d[3] = opaque ? 255 : s[1];
            } else if ([format isEqualToString:@"GRAY"]) {
                d[0] = d[1] = d[2] = s[0];
                d[3] = 255;
            } else {
                uint16_t v = (uint16_t)(s[0] | s[1] << 8);
                uint8_t r = (v >> 10) & 31, g = (v >> 5) & 31, b = v & 31;
                d[0] = b << 3 | b >> 2;
                d[1] = g << 3 | g >> 2;
                d[2] = r << 3 | r >> 2;
                d[3] = 255;
            }
        }
}

static NSData *RevenantBitmapPixels(RevenantSpan payload, NSString *format, uint32_t width, uint32_t height, uint32_t rowBytes, NSString *_Nullable *_Nullable unsupported)
{
    uint32_t flags = 0, encoding = 0;
    NSMutableArray<NSData *> *datas = [NSMutableArray array];
    NSMutableArray<NSNumber *> *rows = [NSMutableArray array];
    if (!RevenantParseBitmap(payload, &flags, &encoding, datas, rows))
        return nil;
    size_t bpp = RevenantPixelBytes(format);
    if (!bpp || width == 0 || height == 0 || width > RevenantMaximumBytes / 4 || (size_t)width * height > RevenantMaximumBytes / 4)
        return nil;
    size_t stride = rowBytes ? rowBytes : (size_t)width * bpp;
    if (stride < (size_t)width * bpp || stride > RevenantMaximumBytes / height)
        return nil;
    BOOL opaque = flags & RevenantBitmapOpaque;
    size_t needed = stride * (height - 1) + (size_t)width * bpp;
    size_t capacity = stride * height;
    NSMutableData *raw = [NSMutableData data];
    NSMutableData *converted = [NSMutableData dataWithLength:(size_t)width * height * 4];
    uint8_t *bgra = converted.mutableBytes;
    uint32_t done = 0;
    for (NSUInteger index = 0; index < datas.count; index++) {
        NSData *data = datas[index];
        uint32_t chunkRows = rows[index].unsignedIntValue;
        if (chunkRows == 0 && datas.count == 1)
            chunkRows = height;
        if (chunkRows == 0 || chunkRows > height - done)
            return nil;
        RevenantSpan span = {data.bytes, data.length};
        switch (encoding) {
            case RevenantEncodingUncompressed:
                if (data.length > capacity - raw.length)
                    return nil;
                [raw appendData:data];
                break;
            case RevenantEncodingRLE: {
                NSData *decoded = RevenantDecodeRLE(span, width, chunkRows, stride, format);
                if (!decoded)
                    return nil;
                [raw appendData:decoded];
                break;
            }
            case RevenantEncodingZIP:
            case RevenantEncodingLZFSE:
            case RevenantEncodingLZVN: {
                size_t limit = capacity - raw.length;
                if (encoding == RevenantEncodingLZVN && datas.count > 1) {
                    if ((size_t)chunkRows * stride > limit)
                        return nil;
                    limit = (size_t)chunkRows * stride;
                }
                NSData *decoded = RevenantAssetDecompress(encoding, span, limit, unsupported);
                if (!decoded)
                    return nil;
                [raw appendData:decoded];
                break;
            }
            case RevenantEncodingDeepmapLegacy:
            case RevenantEncodingDeepmap2: {
                RevenantSpan span = {data.bytes, data.length};
                NSData *decoded = encoding == RevenantEncodingDeepmap2 ? RevenantAssetDecodeDeepmap2(span, width, chunkRows, format, opaque, unsupported)
                                                                      : RevenantAssetDecodeDeepmapLegacy(span, width, chunkRows, format, opaque, unsupported);
                if (!decoded || decoded.length != (size_t)chunkRows * width * 4)
                    return nil;
                memcpy(bgra + (size_t)done * width * 4, decoded.bytes, decoded.length);
                break;
            }
            case RevenantEncodingPalette: {
                if (![format isEqualToString:@"ARGB"])
                    return nil;
                NSData *decoded = RevenantPaletteBGRA(span, width, chunkRows, opaque);
                if (!decoded)
                    return nil;
                if (decoded.length != (size_t)chunkRows * width * 4)
                    return nil;
                memcpy(bgra + (size_t)done * width * 4, decoded.bytes, decoded.length);
                break;
            }
            default:
                RevenantAssetRefuse(unsupported, [NSString stringWithFormat:@"bitmap encoding %u", encoding]);
                return nil;
        }
        done += chunkRows;
    }
    if (encoding == RevenantEncodingPalette || encoding == RevenantEncodingDeepmapLegacy || encoding == RevenantEncodingDeepmap2)
        return done == height ? converted : nil;
    if (encoding == RevenantEncodingRLE && done != height)
        return nil;
    if (raw.length < needed)
        return nil;
    RevenantFormatToBGRA(format, raw.bytes, stride, width, height, opaque, bgra);
    return converted;
}

static CGImageRef RevenantCGImageFromBGRA(NSData *pixels, size_t width, size_t height)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst, provider, NULL, NO, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    return image;
}

static NSData *RevenantDWARBody(RevenantSpan payload)
{
    uint32_t compression = 0, length = 0;
    if (payload.length < 12 || memcmp(payload.bytes, "DWAR", 4) || !RevenantReadLE32(payload, 4, &compression) || !RevenantReadLE32(payload, 8, &length) ||
        length != payload.length - 12)
        return nil;
    RevenantSpan body = RevenantSubspan(payload, 12, length);
    if (compression == 0)
        return [NSData dataWithBytes:body.bytes length:body.length];
    if (compression == RevenantEncodingLZFSE && RevenantAssetIsAppleStream(body))
        return RevenantAssetDecodeAppleStreams(body, RevenantMaximumBytes);
    return nil;
}

static CGImageRef RevenantJPEGImage(RevenantSpan payload)
{
    NSData *data = RevenantDWARBody(payload);
    if (!data)
        return NULL;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    CGImageRef image = source ? CGImageSourceCreateImageAtIndex(source, 0, NULL) : NULL;
    if (source)
        CFRelease(source);
    return image;
}

CGImageRef RevenantAssetCreateVectorImage(RevenantAssetRendition *rendition, CGFloat scale, NSString *_Nullable *_Nullable unsupported)
{
    if (!(scale > 0) || scale > 8) {
        RevenantAssetRefuse(unsupported, @"a vector scale outside 0 to 8");
        return NULL;
    }
    NSData *pdf = RevenantDWARBody(rendition.payload);
    if (!pdf) {
        RevenantAssetRefuse(unsupported, @"a vector payload without DWAR framing");
        return NULL;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pdf);
    CGPDFDocumentRef document = provider ? CGPDFDocumentCreateWithProvider(provider) : NULL;
    CGPDFPageRef page = document ? CGPDFDocumentGetPage(document, 1) : NULL;
    CGImageRef image = NULL;
    if (page) {
        CGRect box = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
        int rotation = CGPDFPageGetRotationAngle(page);
        CGSize size = rotation % 180 ? CGSizeMake(box.size.height, box.size.width) : box.size;
        size_t width = (size_t)ceil(size.width * scale), height = (size_t)ceil(size.height * scale);
        if (width == 0 || height == 0 || width > RevenantMaximumBytes / 4 / height) {
            RevenantAssetRefuse(unsupported, @"a vector page of an unusable size");
        } else {
            NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
            CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width * 4, space, kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
            CGColorSpaceRelease(space);
            if (context) {
                CGAffineTransform transform = CGAffineTransformIdentity;
                switch (((rotation % 360) + 360) % 360) {
                    case 90:
                        transform = CGAffineTransformMake(0, -1, 1, 0, 0, box.size.width);
                        break;
                    case 180:
                        transform = CGAffineTransformMake(-1, 0, 0, -1, box.size.width, box.size.height);
                        break;
                    case 270:
                        transform = CGAffineTransformMake(0, 1, -1, 0, box.size.height, 0);
                        break;
                    default:
                        break;
                }
                transform = CGAffineTransformTranslate(transform, -box.origin.x, -box.origin.y);
                transform = CGAffineTransformConcat(transform, CGAffineTransformMakeScale(scale, scale));
                CGContextConcatCTM(context, transform);
                CGContextDrawPDFPage(context, page);
                CGContextRelease(context);
                image = RevenantCGImageFromBGRA(pixels, width, height);
            }
        }
    } else {
        RevenantAssetRefuse(unsupported, @"a PDF that CoreGraphics does not open");
    }
    if (document)
        CGPDFDocumentRelease(document);
    if (provider)
        CGDataProviderRelease(provider);
    return image;
}

static uint32_t RevenantRowBytes(RevenantAssetRendition *rendition)
{
    NSData *row = [rendition resourceWithIdentifier:RevenantResourceRowBytes];
    RevenantSpan span = {row.bytes, row.length};
    uint32_t bytes = 0;
    return RevenantReadLE32(span, 0, &bytes) ? bytes : 0;
}

static CGImageRef RevenantCreateImage(RevenantAssetCatalog *catalog, RevenantAssetRendition *rendition, unsigned depth, NSString *_Nullable *_Nullable unsupported)
{
    if (depth > 4)
        return NULL;
    if (rendition.layout == RevenantLayoutInternalLink) {
        NSData *link = [rendition resourceWithIdentifier:RevenantResourceInternalLink];
        RevenantSpan span = {link.bytes, link.length};
        uint32_t flags = 0, frameX = 0, frameY = 0, frameWidth = 0, frameHeight = 0, length = 0;
        uint16_t layout = 0;
        if (span.length < 30 || memcmp(span.bytes, "KLNI", 4) || !RevenantReadLE32(span, 4, &flags) || !RevenantReadLE32(span, 8, &frameX) ||
            !RevenantReadLE32(span, 12, &frameY) || !RevenantReadLE32(span, 16, &frameWidth) || !RevenantReadLE32(span, 20, &frameHeight) ||
            !RevenantReadLE16(span, 24, &layout) || !RevenantReadLE32(span, 26, &length) || length % 4 || span.length - 30 < length)
            return NULL;
        NSMutableDictionary<NSNumber *, NSNumber *> *attributes = [NSMutableDictionary dictionary];
        for (size_t offset = 30; offset < 30 + length; offset += 4) {
            uint16_t name = 0, value = 0;
            RevenantReadLE16(span, offset, &name);
            RevenantReadLE16(span, offset + 2, &value);
            if (!name && !value)
                break;
            if (attributes[@(name)])
                return NULL;
            attributes[@(name)] = @(value);
        }
        RevenantAssetRendition *target = [catalog renditionWithAttributes:attributes];
        if (!target) {
            RevenantAssetRefuse(unsupported, @"an internal link to a rendition that is not in the catalogue");
            return NULL;
        }
        CGImageRef source = RevenantCreateImage(catalog, target, depth + 1, unsupported);
        if (!source)
            return NULL;
        size_t sourceWidth = CGImageGetWidth(source), sourceHeight = CGImageGetHeight(source);
        if (frameWidth == 0 || frameHeight == 0 || frameX > sourceWidth || frameWidth > sourceWidth - frameX || frameY > sourceHeight || frameHeight > sourceHeight - frameY) {
            CGImageRelease(source);
            RevenantAssetRefuse(unsupported, @"an internal link whose frame lies outside its atlas");
            return NULL;
        }
        CGFloat top = sourceHeight - (frameY + frameHeight);
        CGImageRef cropped = CGImageCreateWithImageInRect(source, CGRectMake(frameX, top, frameWidth, frameHeight));
        CGImageRelease(source);
        return cropped;
    }
    if ([rendition.pixelFormat isEqualToString:@"JPEG"]) {
        CGImageRef image = RevenantJPEGImage(rendition.payload);
        if (!image)
            RevenantAssetRefuse(unsupported, @"a JPEG that ImageIO does not decode");
        return image;
    }
    if (!RevenantPixelBytes(rendition.pixelFormat)) {
        RevenantAssetRefuse(unsupported, [NSString stringWithFormat:@"pixel format %@", rendition.pixelFormat]);
        return NULL;
    }
    NSData *pixels = RevenantBitmapPixels(rendition.payload, rendition.pixelFormat, rendition.width, rendition.height, RevenantRowBytes(rendition), unsupported);
    if (!pixels)
        return NULL;
    return RevenantCGImageFromBGRA(pixels, rendition.width, rendition.height);
}

CGImageRef RevenantAssetCreateImage(RevenantAssetCatalog *catalog, RevenantAssetRendition *rendition, NSString *_Nullable *_Nullable unsupported)
{
    return RevenantCreateImage(catalog, rendition, 0, unsupported);
}

static uint32_t RevenantSliceLayout(RevenantAssetRendition *rendition)
{
    if (rendition.layout != RevenantLayoutInternalLink)
        return rendition.layout;
    NSData *link = [rendition resourceWithIdentifier:RevenantResourceInternalLink];
    RevenantSpan span = {link.bytes, link.length};
    uint16_t layout = 0;
    if (!RevenantReadLE16(span, 24, &layout))
        return 0;
    return layout;
}

static BOOL RevenantSliceShape(uint32_t layout, RevenantAssetResizingMode *mode, BOOL *ninePart, BOOL *vertical)
{
    switch (layout) {
        case 20: *mode = RevenantAssetResizingModeTile; *ninePart = NO; *vertical = NO; return YES;
        case 21: *mode = RevenantAssetResizingModeStretch; *ninePart = NO; *vertical = NO; return YES;
        case 23: *mode = RevenantAssetResizingModeTile; *ninePart = NO; *vertical = YES; return YES;
        case 24: *mode = RevenantAssetResizingModeStretch; *ninePart = NO; *vertical = YES; return YES;
        case 30: *mode = RevenantAssetResizingModeTile; *ninePart = YES; *vertical = NO; return YES;
        case 31: *mode = RevenantAssetResizingModeStretch; *ninePart = YES; *vertical = NO; return YES;
        default: return NO;
    }
}

BOOL RevenantAssetResizingOf(RevenantAssetRendition *rendition, RevenantAssetResizing *resizing, NSString *_Nullable *_Nullable unsupported)
{
    *resizing = (RevenantAssetResizing){0};
    double scale = rendition.scale ? rendition.scale / 100.0 : 1;
    NSData *metrics = [rendition resourceWithIdentifier:RevenantResourceMetrics];
    RevenantSpan metricSpan = {metrics.bytes, metrics.length};
    uint32_t metricCount = 0;
    if (RevenantReadLE32(metricSpan, 0, &metricCount) && metricCount >= 1) {
        uint32_t left = 0, top = 0, right = 0, bottom = 0;
        if (!RevenantReadLE32(metricSpan, 4, &left) || !RevenantReadLE32(metricSpan, 8, &top) || !RevenantReadLE32(metricSpan, 12, &right) || !RevenantReadLE32(metricSpan, 16, &bottom))
            return NO;
        if (left || top || right || bottom) {
            resizing->aligned = YES;
            resizing->alignmentInsets = (RevenantAssetInsets){(int32_t)top / scale, (int32_t)left / scale, (int32_t)bottom / scale, (int32_t)right / scale};
        }
    }
    NSData *slices = [rendition resourceWithIdentifier:RevenantResourceSlices];
    RevenantSpan span = {slices.bytes, slices.length};
    uint32_t count = 0;
    if (!RevenantReadLE32(span, 0, &count) || count == 0 || (size_t)count * 16 > span.length - 4)
        return NO;
    if (count == 1)
        return YES;
    RevenantAssetResizingMode mode = RevenantAssetResizingModeTile;
    BOOL ninePart = NO, vertical = NO;
    uint32_t layout = RevenantSliceLayout(rendition);
    if (!RevenantSliceShape(layout, &mode, &ninePart, &vertical) || count != (ninePart ? 9 : 3)) {
        if (unsupported)
            *unsupported = [NSString stringWithFormat:@"a sliced layout %u with %u slices, which this reader does not decode", layout, count];
        return NO;
    }
    uint32_t centre = ninePart ? 4 : 1;
    uint32_t x = 0, y = 0, w = 0, h = 0;
    size_t at = 4 + 16 * (size_t)centre;
    if (!RevenantReadLE32(span, at, &x) || !RevenantReadLE32(span, at + 4, &y) || !RevenantReadLE32(span, at + 8, &w) || !RevenantReadLE32(span, at + 12, &h))
        return NO;
    double width = rendition.width, height = rendition.height;
    if (x + (double)w > width || y + (double)h > height)
        return NO;
    RevenantAssetInsets insets = {0, 0, 0, 0};
    if (!vertical || ninePart) {
        insets.left = x / scale;
        insets.right = (width - (x + w)) / scale;
    }
    if (vertical || ninePart) {
        insets.bottom = y / scale;
        insets.top = (height - (y + h)) / scale;
    }
    resizing->sliced = YES;
    resizing->mode = mode;
    resizing->capInsets = insets;
    return YES;
}

NSInteger RevenantAssetEXIFOrientation(RevenantAssetRendition *rendition)
{
    NSData *resource = [rendition resourceWithIdentifier:RevenantResourceOrientation];
    RevenantSpan span = {resource.bytes, resource.length};
    uint32_t orientation = 0;
    if (!RevenantReadLE32(span, 0, &orientation) || orientation < 1 || orientation > 8)
        return 1;
    return orientation;
}
