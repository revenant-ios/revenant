#import "RevenantSKDraw.h"
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#import <TargetConditionals.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
typedef UIColor RevenantSKRasterColor;
#else
#import <AppKit/AppKit.h>
typedef NSColor RevenantSKRasterColor;
#endif

static const CGFloat RevenantSKRasterPadding = 2;
static const CGFloat RevenantSKGlowPeak = 0.93;
static char RevenantSKRasterKey;

@implementation RevenantSKRasterCache

- (void)dealloc
{
    if (_path != NULL) {
        CGPathRelease(_path);
    }
    if (_image != NULL) {
        CGImageRelease(_image);
    }
}

- (void)setImageReference:(CGImageRef)image
{
    CGImageRef retained = image != NULL ? CGImageRetain(image) : NULL;
    if (_image != NULL) {
        CGImageRelease(_image);
    }
    _image = retained;
}

- (void)setPathReference:(CGPathRef)path
{
    CGPathRef retained = path != NULL ? CGPathRetain(path) : NULL;
    if (_path != NULL) {
        CGPathRelease(_path);
    }
    _path = retained;
}

@end

static CGColorRef RevenantSKColorRef(RevenantSKRasterColor *colour)
{
#if TARGET_OS_IPHONE
    return colour != nil ? colour.CGColor : NULL;
#else
    NSColor *rgb = colour != nil ? [colour colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] : nil;
    return rgb != nil ? rgb.CGColor : NULL;
#endif
}

static void RevenantSKReleaseRasterBytes(void *info, const void *data, size_t size)
{
    free((void *)data);
}

static CGImageRef RevenantSKImageOwningBytes(unsigned char *bytes, size_t width, size_t height)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, width * height * 4, RevenantSKReleaseRasterBytes);
    CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault, provider, NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    return image;
}

static CTFontRef RevenantSKLabelFont(NSString *name, CGFloat size)
{
    CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)(name ?: @"HelveticaNeue-UltraLight"), size, NULL);
    if (font == NULL) {
        font = CTFontCreateWithName(CFSTR("Helvetica"), size, NULL);
    }
    return font;
}

static void RevenantSKRasterizeLabel(RevenantSKRasterCache *cache, SKLabelNode *label)
{
    cache.texture = nil;
    [cache setImageReference:NULL];
    NSString *text = label.text;
    if (text.length == 0) {
        return;
    }
    CTFontRef font = RevenantSKLabelFont(label.fontName, label.fontSize);
    CGFloat ascent = CTFontGetAscent(font);
    CGFloat descent = CTFontGetDescent(font);
    NSDictionary *attributes = @{(__bridge id)kCTFontAttributeName: (__bridge id)font,
                                 (__bridge id)kCTForegroundColorAttributeName: (__bridge id)RevenantSKColorRef(label.fontColor)};
    CFAttributedStringRef attributed = CFAttributedStringCreate(NULL, (__bridge CFStringRef)text, (__bridge CFDictionaryRef)attributes);
    CTLineRef line = CTLineCreateWithAttributedString(attributed);
    CGFloat width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
    size_t pixelWidth = (size_t)ceil(width) + 2 * (size_t)RevenantSKRasterPadding;
    size_t pixelHeight = (size_t)ceil(ascent + descent) + 2 * (size_t)RevenantSKRasterPadding;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    unsigned char *bytes = calloc(pixelWidth * pixelHeight * 4, 1);
    CGContextRef context = CGBitmapContextCreate(bytes, pixelWidth, pixelHeight, 8, pixelWidth * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGColorSpaceRelease(space);
    CGContextSetTextPosition(context, RevenantSKRasterPadding, RevenantSKRasterPadding + descent);
    CTLineDraw(line, context);
    CGContextRelease(context);
    CGImageRef image = RevenantSKImageOwningBytes(bytes, pixelWidth, pixelHeight);
    CGFloat left = 0;
    switch (label.horizontalAlignmentMode) {
        case SKLabelHorizontalAlignmentModeCenter: left = -width / 2; break;
        case SKLabelHorizontalAlignmentModeLeft: left = 0; break;
        case SKLabelHorizontalAlignmentModeRight: left = -width; break;
    }
    CGFloat baseline = 0;
    switch (label.verticalAlignmentMode) {
        case SKLabelVerticalAlignmentModeBaseline: baseline = 0; break;
        case SKLabelVerticalAlignmentModeCenter: baseline = -(ascent - descent) / 2; break;
        case SKLabelVerticalAlignmentModeTop: baseline = -ascent; break;
        case SKLabelVerticalAlignmentModeBottom: baseline = descent; break;
    }
    cache.rect = CGRectMake(left - RevenantSKRasterPadding, baseline - descent - RevenantSKRasterPadding, pixelWidth, pixelHeight);
    cache.texture = [SKTexture textureWithCGImage:image];
    [cache setImageReference:image];
    CGImageRelease(image);
    CFRelease(attributed);
    CFRelease(line);
    CFRelease(font);
}

static void RevenantSKRasterizeShape(RevenantSKRasterCache *cache, SKShapeNode *shape)
{
    cache.texture = nil;
    [cache setImageReference:NULL];
    CGPathRef path = shape.path;
    if (path == NULL) {
        return;
    }
    CGFloat lineWidth = shape.lineWidth;
    CGFloat glow = shape.glowWidth;
    CGRect bounds = CGPathGetPathBoundingBox(path);
    CGFloat margin = ceil(MAX(lineWidth, 0) / 2 + MAX(glow, 0)) + RevenantSKRasterPadding;
    CGRect rect = CGRectInset(bounds, -margin, -margin);
    size_t width = (size_t)ceil(rect.size.width);
    size_t height = (size_t)ceil(rect.size.height);
    if (width == 0 || height == 0) {
        return;
    }
    CGAffineTransform shift = CGAffineTransformMakeTranslation(-rect.origin.x, -rect.origin.y);
    CGFloat shiftedOriginX = rect.origin.x;
    CGFloat shiftedOriginY = rect.origin.y;
    CGPathRef placed = CGPathCreateCopyByTransformingPath(path, &shift);
    unsigned char *pixels = calloc(width * height * 4, 1);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGColorSpaceRelease(space);
    CGContextAddPath(context, placed);
    if (shape.fillColor != nil) {
        CGContextSetFillColorWithColor(context, RevenantSKColorRef(shape.fillColor));
        CGContextFillPath(context);
    }
    if (glow > 0 && lineWidth > 0 && shape.strokeColor != nil) {
        unsigned char *mask = calloc(width * height, 1);
        CGContextRef maskContext = CGBitmapContextCreate(mask, width, height, 8, width, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
        CGContextSetLineWidth(maskContext, lineWidth);
        CGContextSetLineCap(maskContext, shape.lineCap);
        CGContextSetLineJoin(maskContext, shape.lineJoin);
        CGContextSetMiterLimit(maskContext, shape.miterLimit);
        CGContextAddPath(maskContext, placed);
        CGContextStrokePath(maskContext);
        CGContextRelease(maskContext);
        CGFloat strokeRed = 1, strokeGreen = 1, strokeBlue = 1, strokeAlpha = 1;
#if TARGET_OS_IPHONE
        [shape.strokeColor getRed:&strokeRed green:&strokeGreen blue:&strokeBlue alpha:&strokeAlpha];
#else
        NSColor *rgb = [shape.strokeColor colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
        strokeRed = rgb.redComponent;
        strokeGreen = rgb.greenComponent;
        strokeBlue = rgb.blueComponent;
        strokeAlpha = rgb.alphaComponent;
#endif
        int radius = (int)ceil(glow);
        for (size_t y = 0; y < height; y++) {
            for (size_t x = 0; x < width; x++) {
                double best = glow + 1;
                for (int dy = -radius; dy <= radius; dy++) {
                    long sy = (long)y + dy;
                    if (sy < 0 || sy >= (long)height) continue;
                    for (int dx = -radius; dx <= radius; dx++) {
                        long sx = (long)x + dx;
                        if (sx < 0 || sx >= (long)width) continue;
                        if (mask[sy * width + sx] < 128) continue;
                        double distance = sqrt((double)(dx * dx + dy * dy));
                        if (distance < best) best = distance;
                    }
                }
                double edge = best - 0.5;
                if (edge < 0) edge = 0;
                if (best <= glow) {
                    double alpha = RevenantSKGlowPeak * (1 - edge / glow) * strokeAlpha;
                    unsigned char *q = pixels + (y * width + x) * 4;
                    double inverse = 1 - alpha;
                    q[0] = (unsigned char)(strokeRed * alpha * 255 + q[0] * inverse + 0.5);
                    q[1] = (unsigned char)(strokeGreen * alpha * 255 + q[1] * inverse + 0.5);
                    q[2] = (unsigned char)(strokeBlue * alpha * 255 + q[2] * inverse + 0.5);
                    q[3] = (unsigned char)(alpha * 255 + q[3] * inverse + 0.5);
                }
            }
        }
        free(mask);
    }
    if (lineWidth > 0 && shape.strokeColor != nil) {
        CGContextSetStrokeColorWithColor(context, RevenantSKColorRef(shape.strokeColor));
        CGContextSetLineWidth(context, lineWidth);
        CGContextSetLineCap(context, shape.lineCap);
        CGContextSetLineJoin(context, shape.lineJoin);
        CGContextSetMiterLimit(context, shape.miterLimit);
        CGContextAddPath(context, placed);
        CGContextStrokePath(context);
    }
    CGContextRelease(context);
    CGImageRef image = RevenantSKImageOwningBytes(pixels, width, height);
    cache.rect = CGRectMake(shiftedOriginX, shiftedOriginY, width, height);
    cache.texture = [SKTexture textureWithCGImage:image];
    [cache setImageReference:image];
    CGImageRelease(image);
    CGPathRelease(placed);
}

static BOOL RevenantSKRasterMatches(RevenantSKRasterCache *cache, SKNode *node)
{
    if ([node isKindOfClass:[SKLabelNode class]]) {
        SKLabelNode *label = (SKLabelNode *)node;
        return cache.text == label.text && cache.fontName == label.fontName && cache.fontSize == label.fontSize
            && cache.colour == label.fontColor && cache.horizontal == label.horizontalAlignmentMode && cache.vertical == label.verticalAlignmentMode;
    }
    SKShapeNode *shape = (SKShapeNode *)node;
    return cache.path == shape.path && cache.colour == shape.fillColor && cache.other == shape.strokeColor
        && cache.lineWidth == shape.lineWidth && cache.glowWidth == shape.glowWidth && cache.lineCap == shape.lineCap
        && cache.lineJoin == shape.lineJoin && cache.miterLimit == shape.miterLimit;
}

static void RevenantSKRasterStore(RevenantSKRasterCache *cache, SKNode *node)
{
    if ([node isKindOfClass:[SKLabelNode class]]) {
        SKLabelNode *label = (SKLabelNode *)node;
        cache.text = label.text;
        cache.fontName = label.fontName;
        cache.fontSize = label.fontSize;
        cache.colour = label.fontColor;
        cache.horizontal = label.horizontalAlignmentMode;
        cache.vertical = label.verticalAlignmentMode;
        RevenantSKRasterizeLabel(cache, label);
    } else {
        SKShapeNode *shape = (SKShapeNode *)node;
        [cache setPathReference:shape.path];
        cache.colour = shape.fillColor;
        cache.other = shape.strokeColor;
        cache.lineWidth = shape.lineWidth;
        cache.glowWidth = shape.glowWidth;
        cache.lineCap = shape.lineCap;
        cache.lineJoin = shape.lineJoin;
        cache.miterLimit = shape.miterLimit;
        RevenantSKRasterizeShape(cache, shape);
    }
}

RevenantSKRasterCache *RevenantSKRasterFor(SKNode *node)
{
    RevenantSKRasterCache *cache = objc_getAssociatedObject(node, &RevenantSKRasterKey);
    if (cache == nil) {
        cache = [[RevenantSKRasterCache alloc] init];
        objc_setAssociatedObject(node, &RevenantSKRasterKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        RevenantSKRasterStore(cache, node);
    } else if (!RevenantSKRasterMatches(cache, node)) {
        RevenantSKRasterStore(cache, node);
    }
    return cache;
}
