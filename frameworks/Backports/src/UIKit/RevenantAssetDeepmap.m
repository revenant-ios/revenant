#import "RevenantAssetDeepmap.h"
#import "RevenantAssetStream.h"
#import <string.h>

static size_t RevenantDeepmapMinimum(size_t a, size_t b)
{
    return a < b ? a : b;
}

static size_t RevenantDeepmapMaximum(size_t a, size_t b)
{
    return a > b ? a : b;
}

static void RevenantDeepmapToBGRA(NSMutableData *pixels)
{
    uint8_t *p = pixels.mutableBytes;
    for (size_t i = 0; i + 3 < pixels.length; i += 4) {
        uint8_t red = p[i];
        p[i] = p[i + 2];
        p[i + 2] = red;
    }
}

static const size_t RevenantDeepmapMaximumBytes = 256 << 20;
static const uint32_t RevenantDeepmapMaximumChunks = 65536;
static const uint32_t RevenantDeepmapTile = 256;

typedef struct {
    uint8_t method;
    uint8_t scale;
    uint8_t format;
    uint8_t storedFormat;
    uint32_t width;
    uint32_t height;
    uint16_t paletteType;
    RevenantSpan palette;
} RevenantDeepmapHeader;

static int16_t RevenantDeepmapPredictedValue(int value)
{
    return (int16_t)value;
}

static uint8_t RevenantDeepmapClamp(int value)
{
    return (uint8_t)(value < 0 ? 0 : (value > 255 ? 255 : value));
}

static int RevenantDeepmapAbs(int value)
{
    return value < 0 ? -value : value;
}

static NSData *RevenantDeepmapCompressed(RevenantSpan data, size_t limit, NSString *_Nullable *_Nullable unsupported)
{
    if (!RevenantAssetIsAppleStream(data)) {
        RevenantAssetRefuse(unsupported, @"deepmap data without Apple block framing");
        return nil;
    }
    return RevenantAssetDecodeAppleStreams(data, limit);
}

static BOOL RevenantDeepmapReadChunks(RevenantSpan data, NSMutableArray<NSData *> *chunks)
{
    size_t cursor = 0;
    while (data.length - cursor >= 4) {
        uint32_t length = 0;
        RevenantReadLE32(data, cursor, &length);
        cursor += 4;
        if (length == 0 || length > data.length - cursor || chunks.count >= RevenantDeepmapMaximumChunks)
            return NO;
        [chunks addObject:[NSData dataWithBytes:data.bytes + cursor length:length]];
        cursor += length;
    }
    return cursor == data.length && chunks.count > 0;
}

static void RevenantDeepmapRaw(uint8_t *dst, size_t dstLength, const uint8_t *src, uint8_t format)
{
    for (size_t i = 0, j = 0; i < dstLength; i += 4, j += format) {
        dst[i + 3] = 255;
        if (format <= 2) {
            dst[i] = dst[i + 1] = dst[i + 2] = src[j];
            if (format == 2)
                dst[i + 3] = src[j + 1];
        } else {
            dst[i] = src[j + 2];
            dst[i + 1] = src[j + 1];
            dst[i + 2] = src[j];
            if (format == 4)
                dst[i + 3] = src[j + 3];
        }
    }
}

static BOOL RevenantDeepmapPredict(uint8_t *dst, RevenantSpan data, uint8_t format, uint8_t scale, uint32_t width, uint32_t sourceRows, uint32_t rows)
{
    size_t components = format >= 3 ? 3 : 1;
    size_t count = (size_t)width * sourceRows;
    size_t alphaSize = format == 2 || format == 4 ? count : 0;
    if (data.length < alphaSize + sourceRows + 2 * count * components)
        return NO;
    const uint8_t *predictors = data.bytes + alphaSize;
    const uint8_t *high = data.bytes + alphaSize + sourceRows;
    const uint8_t *low = high + count * components;
    int16_t *previous = calloc(width * components, sizeof(int16_t));
    int16_t *current = calloc(width * components, sizeof(int16_t));
    BOOL ok = previous && current;
    for (uint32_t y = 0; ok && y < rows; y++) {
        uint8_t predictor = predictors[y];
        if (predictor > 4) {
            ok = NO;
            break;
        }
        for (uint32_t x = 0; x < width; x++) {
            size_t base = (size_t)x * components;
            BOOL useLeft = NO;
            if (predictor == 1 && x > 0) {
                int left = current[base - components], up = previous[base], upperLeft = previous[base - components];
                useLeft = RevenantDeepmapAbs(up - upperLeft) <= RevenantDeepmapAbs(left - upperLeft);
            }
            for (size_t c = 0; c < components; c++) {
                size_t i = base + c;
                size_t index = (size_t)y * width * components + i;
                uint16_t encoded = (uint16_t)(low[index] | high[index] << 8);
                int value = encoded >> 1;
                if (encoded & 1)
                    value = -value;
                int up = previous[i], left = 0;
                if (x > 0)
                    left = current[i - components];
                switch (predictor) {
                    case 1:
                        value += useLeft ? left : up;
                        break;
                    case 2:
                        value += left;
                        break;
                    case 3:
                        value += up;
                        break;
                    case 4:
                        value += x == 0 ? up : (left + up + 1) / 2;
                        break;
                }
                current[i] = RevenantDeepmapPredictedValue(value);
            }
            size_t pixel = ((size_t)y * width + x) * 4;
            uint8_t gray = (uint8_t)current[base];
            dst[pixel] = dst[pixel + 1] = dst[pixel + 2] = gray;
            dst[pixel + 3] = 255;
            if (components == 3) {
                int co = current[base + 1], cg = current[base + 2];
                if (scale != 0) {
                    co *= 2;
                    cg *= 2;
                }
                int temp = current[base] - cg / 2;
                dst[pixel] = RevenantDeepmapClamp(temp - co / 2);
                dst[pixel + 1] = RevenantDeepmapClamp(temp + cg);
                dst[pixel + 2] = RevenantDeepmapClamp(temp + co - co / 2);
            }
            if (alphaSize)
                dst[pixel + 3] = data.bytes[(size_t)y * width + x];
        }
        int16_t *swap = previous;
        previous = current;
        current = swap;
    }
    free(previous);
    free(current);
    return ok;
}

static BOOL RevenantDeepmapPalette(uint8_t *dst, RevenantDeepmapHeader h, RevenantSpan payload, size_t count)
{
    size_t expected = h.paletteType == 3 ? count * 2 : count;
    NSMutableArray<NSData *> *chunks = [NSMutableArray array];
    NSMutableData *decoded = [NSMutableData data];
    if (!RevenantDeepmapReadChunks(payload, chunks)) {
        [chunks removeAllObjects];
        [chunks addObject:[NSData dataWithBytes:payload.bytes length:payload.length]];
    }
    for (NSData *chunk in chunks) {
        if (decoded.length == expected)
            return NO;
        NSData *part = RevenantDeepmapCompressed((RevenantSpan){chunk.bytes, chunk.length}, expected - decoded.length, NULL);
        if (!part)
            return NO;
        [decoded appendData:part];
    }
    if (decoded.length != expected)
        return NO;
    const uint8_t *indices = decoded.bytes + (h.paletteType == 3 ? count : 0);
    for (size_t i = 0; i < count; i++) {
        size_t entry = (size_t)indices[i] * 4;
        if (entry + 4 > h.palette.length)
            return NO;
        const uint8_t *p = h.palette.bytes + entry;
        uint8_t alpha = h.paletteType == 3 ? ((const uint8_t *)decoded.bytes)[i] : p[3];
        dst[i * 4] = p[2];
        dst[i * 4 + 1] = p[1];
        dst[i * 4 + 2] = p[0];
        dst[i * 4 + 3] = alpha;
    }
    return YES;
}

static BOOL RevenantDeepmapReadHeader(RevenantSpan data, NSString *format, RevenantDeepmapHeader *h, RevenantSpan *payload)
{
    if (data.length < 12 || memcmp(data.bytes, "dmp2", 4))
        return NO;
    uint16_t width = 0, height = 0;
    h->method = data.bytes[4];
    h->scale = data.bytes[5];
    h->format = data.bytes[7];
    h->storedFormat = data.bytes[7];
    RevenantReadLE16((RevenantSpan){data.bytes, data.length}, 8, &width);
    RevenantReadLE16((RevenantSpan){data.bytes, data.length}, 10, &height);
    h->width = width;
    h->height = height;
    if ([format isEqualToString:@"ARGB"] || [format isEqualToString:@"RGBW"])
        h->format = 4;
    else if ([format isEqualToString:@"GA8 "])
        h->format = 2;
    if (h->storedFormat == 0x14)
        h->format = 4;
    if (h->format < 1 || h->format > 4 || h->width == 0 || h->height == 0)
        return NO;
    RevenantSpan rest = RevenantSubspan(data, 12, data.length - 12);
    h->palette = (RevenantSpan){NULL, 0};
    if (h->method == 4) {
        uint16_t count = 0;
        if (!RevenantReadLE16(rest, 0, &count) || !RevenantReadLE16(rest, 2, &h->paletteType) || count == 0 || count > 256 || rest.length - 4 < (size_t)count * 4)
            return NO;
        if (h->paletteType != 3 && h->paletteType != 4)
            return NO;
        h->palette = RevenantSubspan(rest, 4, (size_t)count * 4);
        rest = RevenantSubspan(rest, 4 + (size_t)count * 4, rest.length - 4 - (size_t)count * 4);
    }
    *payload = rest;
    return YES;
}

static NSData *RevenantDeepmapDecodeImage(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported);

static NSData *RevenantDeepmapDecodeTiles(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported)
{
    NSMutableArray<NSData *> *tiles = [NSMutableArray array];
    NSMutableArray<NSNumber *> *tileColumns = [NSMutableArray array], *tileRows = [NSMutableArray array];
    NSMutableArray<NSNumber *> *tileWidths = [NSMutableArray array], *tileHeights = [NSMutableArray array];
    size_t cursor = 0;
    while (cursor < data.length) {
        uint32_t col = 0, row = 0, rowHint = 0, length = 0;
        if (data.length - cursor < 20 || memcmp(data.bytes + cursor, "KCBC", 4) || tiles.count >= RevenantDeepmapMaximumChunks)
            return nil;
        RevenantReadLE32(data, cursor + 4, &col);
        RevenantReadLE32(data, cursor + 8, &row);
        RevenantReadLE32(data, cursor + 12, &rowHint);
        RevenantReadLE32(data, cursor + 16, &length);
        if (length < 32 || length > data.length - cursor || rowHint > 65535)
            return nil;
        RevenantSpan payload = RevenantSubspan(data, cursor + 20, length - 20);
        if (payload.length >= 28 && !memcmp(payload.bytes + 16, "dmp2", 4)) {
            uint32_t version = 0, low = 0, high = 0;
            RevenantReadLE32(payload, 0, &version);
            RevenantReadLE32(payload, 8, &low);
            RevenantReadLE32(payload, 12, &high);
            if (version != 1 || ((uint64_t)high << 32 | low) != payload.length - 16)
                return nil;
            payload = RevenantSubspan(payload, 16, payload.length - 16);
        }
        RevenantDeepmapHeader h;
        RevenantSpan body;
        if (!RevenantDeepmapReadHeader(payload, format, &h, &body))
            return nil;
        uint32_t tileHeight = rowHint ? rowHint : h.height;
        NSData *pixels = RevenantDeepmapDecodeImage(payload, h.width, tileHeight, format, opaque, unsupported);
        if (!pixels)
            return nil;
        [tiles addObject:pixels];
        [tileColumns addObject:@(col)];
        [tileRows addObject:@(row)];
        [tileWidths addObject:@(h.width)];
        [tileHeights addObject:@(tileHeight)];
        cursor += length;
    }
    if (tiles.count == 0)
        return nil;
    NSMutableDictionary<NSNumber *, NSNumber *> *columnWidth = [NSMutableDictionary dictionary], *rowHeight = [NSMutableDictionary dictionary];
    for (NSUInteger index = 0; index < tiles.count; index++) {
        NSNumber *c = tileColumns[index], *r = tileRows[index];
        if (columnWidth[c] && ![columnWidth[c] isEqualToNumber:tileWidths[index]])
            return nil;
        if (rowHeight[r] && ![rowHeight[r] isEqualToNumber:tileHeights[index]])
            return nil;
        columnWidth[c] = tileWidths[index];
        rowHeight[r] = tileHeights[index];
    }
    if (columnWidth.count * rowHeight.count != tiles.count)
        return nil;
    NSMutableDictionary<NSNumber *, NSNumber *> *xOffset = [NSMutableDictionary dictionary], *yOffset = [NSMutableDictionary dictionary];
    size_t gridWidth = 0, gridHeight = 0;
    for (NSNumber *c in [columnWidth.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        xOffset[c] = @(gridWidth);
        gridWidth += columnWidth[c].unsignedIntegerValue;
    }
    for (NSNumber *r in [rowHeight.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        yOffset[r] = @(gridHeight);
        gridHeight += rowHeight[r].unsignedIntegerValue;
    }
    if ((width && width != gridWidth) || (height && height != gridHeight) || gridWidth == 0 || gridHeight == 0 || gridWidth > RevenantDeepmapMaximumBytes / 4 / gridHeight)
        return nil;
    NSMutableData *grid = [NSMutableData dataWithLength:gridWidth * gridHeight * 4];
    uint8_t *out = grid.mutableBytes;
    for (NSUInteger index = 0; index < tiles.count; index++) {
        NSData *pixels = tiles[index];
        size_t x = xOffset[tileColumns[index]].unsignedIntegerValue, y = yOffset[tileRows[index]].unsignedIntegerValue;
        size_t w = tileWidths[index].unsignedIntegerValue, hgt = tileHeights[index].unsignedIntegerValue;
        for (size_t line = 0; line < hgt; line++)
            memcpy(out + ((y + line) * gridWidth + x) * 4, (const uint8_t *)pixels.bytes + line * w * 4, w * 4);
    }
    return grid;
}

static NSData *RevenantDeepmapDecodeImage(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported)
{
    RevenantDeepmapHeader h;
    RevenantSpan payload;
    if (!RevenantDeepmapReadHeader(data, format, &h, &payload))
        return nil;
    if (width != h.width || height == 0 || (size_t)width * height > RevenantDeepmapMaximumBytes / 4)
        return nil;
    if (h.storedFormat == 0x14) {
        RevenantAssetRefuse(unsupported, @"16-bit deepmap2 pixels");
        return nil;
    }
    if (h.method < 1 || h.method > 4)
        return nil;
    NSMutableData *img = [NSMutableData dataWithLength:(size_t)width * height * 4];
    uint8_t *dst = img.mutableBytes;
    BOOL ok = YES;
    if (h.method == 4) {
        ok = RevenantDeepmapPalette(dst, h, payload, (size_t)width * height);
    } else if (h.method == 1) {
        ok = payload.length == (size_t)width * height * h.format;
        if (ok)
            RevenantDeepmapRaw(dst, img.length, payload.bytes, h.format);
    } else {
        NSMutableArray<NSData *> *chunks = [NSMutableArray array];
        if (!RevenantDeepmapReadChunks(payload, chunks)) {
            [chunks removeAllObjects];
            [chunks addObject:[NSData dataWithBytes:payload.bytes length:payload.length]];
        }
        size_t rowBytes = (size_t)width * h.format;
        uint32_t row = 0;
        for (NSData *chunk in chunks) {
            if (row >= height) {
                ok = NO;
                break;
            }
            if (h.method == 2) {
                size_t components = h.format >= 3 ? 3 : 1;
                rowBytes = 1 + (size_t)width * components * 2;
                if (h.format == 2 || h.format == 4)
                    rowBytes += width;
            }
            uint32_t maxRows = (uint32_t)RevenantDeepmapMaximum(h.height, height - row);
            if (rowBytes > (RevenantDeepmapMaximumBytes - 15) / maxRows) {
                ok = NO;
                break;
            }
            size_t limit = rowBytes * maxRows;
            if (h.method == 2)
                limit = (limit + 15) & ~(size_t)15;
            NSData *decodedData = RevenantDeepmapCompressed((RevenantSpan){chunk.bytes, chunk.length}, limit, unsupported);
            if (!decodedData) {
                ok = NO;
                break;
            }
            size_t decodedLength = decodedData.length;
            size_t sourceRows = rowBytes ? decodedLength / rowBytes : 0;
            if (h.method == 2 && decodedLength % 16 == 0) {
                size_t expectedRows = RevenantDeepmapMinimum(h.height, sourceRows);
                if ((((expectedRows * rowBytes) + 15) & ~(size_t)15) == decodedLength)
                    sourceRows = expectedRows;
                size_t padding = decodedLength - sourceRows * rowBytes;
                if (padding <= 15)
                    decodedLength = sourceRows * rowBytes;
            }
            if (sourceRows == 0 || decodedLength % rowBytes != 0) {
                ok = NO;
                break;
            }
            uint32_t rows = (uint32_t)RevenantDeepmapMinimum(sourceRows, height - row);
            RevenantSpan decoded = {decodedData.bytes, decodedLength};
            if (h.method == 2)
                ok = RevenantDeepmapPredict(dst + (size_t)row * width * 4, decoded, h.format, h.scale, width, (uint32_t)sourceRows, rows);
            else
                RevenantDeepmapRaw(dst + (size_t)row * width * 4, (size_t)rows * width * 4, decoded.bytes, h.format);
            if (!ok)
                break;
            row += rows;
        }
        if (ok && row != height)
            ok = NO;
    }
    if (!ok)
        return nil;
    if (opaque)
        for (size_t i = 3; i < img.length; i += 4)
            dst[i] = 255;
    return img;
}

static NSData *RevenantDeepmapDecodeLegacyImage(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported)
{
    if (data.length < 24 || data.length > RevenantDeepmapMaximumBytes)
        return nil;
    uint32_t version = 0, low = 0, high = 0;
    RevenantReadLE32(data, 0, &version);
    RevenantReadLE32(data, 8, &low);
    RevenantReadLE32(data, 12, &high);
    if (version != 1) {
        RevenantAssetRefuse(unsupported, [NSString stringWithFormat:@"a deepmap wrapper of version %u", version]);
        return nil;
    }
    if (((uint64_t)high << 32 | low) != data.length - 16 || memcmp(data.bytes + 16, "dmap", 4))
        return nil;
    uint8_t method = data.bytes[20], scale = data.bytes[21], stored = data.bytes[23];
    RevenantSpan body = RevenantSubspan(data, 24, data.length - 24);
    if ([format isEqualToString:@"RGBW"] || stored == 20) {
        RevenantAssetRefuse(unsupported, @"16-bit deepmap pixels");
        return nil;
    }
    if (![format isEqualToString:@"ARGB"] && ![format isEqualToString:@"GA8 "] && ![format isEqualToString:@"GRAY"])
        return nil;
    if (stored < 1 || stored > 4 || ([format isEqualToString:@"GA8 "] && stored != 2) || ([format isEqualToString:@"GRAY"] && stored != 1) ||
        ([format isEqualToString:@"ARGB"] && stored != 3 && stored != 4))
        return nil;
    size_t bpp = stored;
    if (width == 0 || height == 0 || (size_t)width * height > RevenantDeepmapMaximumBytes / 4)
        return nil;
    NSMutableData *img = [NSMutableData dataWithLength:(size_t)width * height * 4];
    uint8_t *dst = img.mutableBytes;
    if (method == 1) {
        if (body.length != (size_t)width * height * bpp)
            return nil;
        RevenantDeepmapRaw(dst, img.length, body.bytes, stored);
        if (opaque)
            for (size_t i = 3; i < img.length; i += 4)
                dst[i] = 255;
        return img;
    }
    if (method < 2 || method > 4)
        return nil;
    RevenantDeepmapHeader palette = {0};
    if (method == 4) {
        uint16_t count = 0, zero = 0;
        if (stored != 4 || !RevenantReadLE16(body, 0, &count) || !RevenantReadLE16(body, 2, &zero) || zero != 0 || count == 0 || count > 256 || body.length - 4 < (size_t)count * 4)
            return nil;
        palette.palette = RevenantSubspan(body, 4, (size_t)count * 4);
        body = RevenantSubspan(body, 4 + (size_t)count * 4, body.length - 4 - (size_t)count * 4);
    }
    for (uint32_t y = 0; y < height; y += RevenantDeepmapTile)
        for (uint32_t x = 0; x < width; x += RevenantDeepmapTile) {
            uint32_t w = (uint32_t)RevenantDeepmapMinimum(RevenantDeepmapTile, width - x), h = (uint32_t)RevenantDeepmapMinimum(RevenantDeepmapTile, height - y);
            size_t limit = (size_t)w * h * bpp;
            if (method == 2) {
                size_t components = stored >= 3 ? 3 : 1;
                size_t alpha = stored == 2 || stored == 4 ? (size_t)w * h : 0;
                limit = (alpha + h + (size_t)w * h * components * 2 + 7) & ~(size_t)7;
            } else if (method == 4) {
                limit = (size_t)w * h * 2;
            }
            uint32_t length = 0;
            if (body.length < 4 || !RevenantReadLE32(body, 0, &length))
                return nil;
            body = RevenantSubspan(body, 4, body.length - 4);
            if (length == 0 || length > body.length)
                return nil;
            NSData *decoded = RevenantDeepmapCompressed((RevenantSpan){body.bytes, length}, limit, unsupported);
            if (!decoded || decoded.length != limit)
                return nil;
            body = RevenantSubspan(body, length, body.length - length);
            RevenantSpan tile = {decoded.bytes, decoded.length};
            NSMutableData *pixels = [NSMutableData dataWithLength:(size_t)w * h * 4];
            uint8_t *p = pixels.mutableBytes;
            BOOL ok = YES;
            if (method == 2) {
                size_t first = stored == 2 || stored == 4 ? (size_t)w * h : 0;
                if (tile.bytes[first] != 0 && tile.bytes[first] != 2)
                    return nil;
                ok = RevenantDeepmapPredict(p, tile, stored, scale, w, h, h);
            } else if (method == 3) {
                RevenantDeepmapRaw(p, pixels.length, tile.bytes, stored);
            } else {
                size_t count = (size_t)w * h;
                NSMutableData *argb = [NSMutableData dataWithLength:count * 4];
                uint8_t *a = argb.mutableBytes;
                for (size_t i = 0; i < count && ok; i++) {
                    size_t entry = (size_t)tile.bytes[count + i] * 4;
                    if (entry + 4 > palette.palette.length) {
                        ok = NO;
                        break;
                    }
                    memcpy(a + i * 4, palette.palette.bytes + entry, 4);
                    a[i * 4 + 3] = tile.bytes[i];
                }
                if (ok)
                    RevenantDeepmapRaw(p, pixels.length, a, 4);
            }
            if (!ok)
                return nil;
            if (opaque)
                for (size_t i = 3; i < pixels.length; i += 4)
                    p[i] = 255;
            for (uint32_t line = 0; line < h; line++)
                memcpy(dst + ((size_t)(y + line) * width + x) * 4, p + (size_t)line * w * 4, (size_t)w * 4);
        }
    if (body.length != 0)
        return nil;
    RevenantDeepmapToBGRA(img);
    return img;
}

NSData *RevenantAssetDecodeDeepmap2(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported)
{
    if (data.length < 16)
        return nil;
    uint32_t version = 0, low = 0, high = 0;
    RevenantReadLE32(data, 0, &version);
    RevenantReadLE32(data, 8, &low);
    RevenantReadLE32(data, 12, &high);
    if (version != 1 || ((uint64_t)high << 32 | low) != data.length - 16)
        return nil;
    RevenantSpan body = RevenantSubspan(data, 16, data.length - 16);
    NSMutableData *result = nil;
    if (body.length >= 4 && !memcmp(body.bytes, "KCBC", 4))
        result = [RevenantDeepmapDecodeTiles(body, width, height, format, opaque, unsupported) mutableCopy];
    else
        result = [RevenantDeepmapDecodeImage(body, width, height, format, opaque, unsupported) mutableCopy];
    if (result)
        RevenantDeepmapToBGRA(result);
    return result;
    NSMutableData *pixels = [RevenantDeepmapDecodeImage(body, width, height, format, opaque, unsupported) mutableCopy];
    if (pixels)
        RevenantDeepmapToBGRA(pixels);
    return pixels;
}

NSData *RevenantAssetDecodeDeepmapLegacy(RevenantSpan data, uint32_t width, uint32_t height, NSString *format, BOOL opaque, NSString *_Nullable *_Nullable unsupported)
{
    return RevenantDeepmapDecodeLegacyImage(data, width, height, format, opaque, unsupported);
}
