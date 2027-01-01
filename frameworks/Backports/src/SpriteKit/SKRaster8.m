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

static const size_t RevenantSKRasterPadding = 2;
static const size_t RevenantSKRasterSideLimit = 2040;
static const double RevenantSKRasterFinenessLimit = 4;
static const CGFloat RevenantSKGlowPeak = 0.93;
static const double RevenantSKDistanceInfinity = 1e18;
static char RevenantSKRasterKey;

@implementation RevenantSKRasterCache

@synthesize texture = _texture;
@synthesize rect = _rect;
@synthesize text = _text;
@synthesize fontName = _fontName;
@synthesize fontSize = _fontSize;
@synthesize colour = _colour;
@synthesize other = _other;
@synthesize horizontal = _horizontal;
@synthesize vertical = _vertical;
@synthesize path = _path;
@synthesize image = _image;
@synthesize lineWidth = _lineWidth;
@synthesize glowWidth = _glowWidth;
@synthesize lineCap = _lineCap;
@synthesize lineJoin = _lineJoin;
@synthesize miterLimit = _miterLimit;
@synthesize scaleX = _scaleX;
@synthesize scaleY = _scaleY;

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
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, width * height * 4, RevenantSKReleaseRasterBytes);
    if (provider == NULL) {
        free(bytes);
        return NULL;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault, provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    return image;
}

static CGContextRef RevenantSKBitmapContext(unsigned char *bytes, size_t width, size_t height)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGColorSpaceRelease(space);
    return context;
}

static CTFontRef RevenantSKLabelFont(NSString *name, CGFloat size)
{
    CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)(name ?: @"HelveticaNeue-UltraLight"), size, NULL);
    if (font == NULL) {
        font = CTFontCreateWithName(CFSTR("Helvetica"), size, NULL);
    }
    return font;
}

static CGFloat RevenantSKQuantisedScale(CGFloat pixelsPerPoint)
{
    if (!(pixelsPerPoint > 0)) {
        return 1;
    }
    return pow(2, ceil(4 * log2(pixelsPerPoint)) / 4);
}

static CGRect RevenantSKAlignedRaster(CGRect rect, CGFloat *sx, CGFloat *sy, size_t *width, size_t *height)
{
    CGFloat limit = RevenantSKRasterSideLimit;
    if (CGRectGetWidth(rect) * *sx > limit) {
        *sx = limit / CGRectGetWidth(rect);
    }
    if (CGRectGetHeight(rect) * *sy > limit) {
        *sy = limit / CGRectGetHeight(rect);
    }
    CGFloat pad = RevenantSKRasterPadding;
    CGFloat x0 = floor(CGRectGetMinX(rect) * *sx) - pad;
    CGFloat y0 = floor(CGRectGetMinY(rect) * *sy) - pad;
    CGFloat x1 = ceil(CGRectGetMaxX(rect) * *sx) + pad;
    CGFloat y1 = ceil(CGRectGetMaxY(rect) * *sy) + pad;
    *width = (size_t)(x1 - x0);
    *height = (size_t)(y1 - y0);
    return CGRectMake(x0 / *sx, y0 / *sy, *width / *sx, *height / *sy);
}

static void RevenantSKRasterizeLabel(RevenantSKRasterCache *cache, SKLabelNode *label, CGFloat sx, CGFloat sy)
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
    size_t pixelWidth = 0, pixelHeight = 0;
    CGRect aligned = RevenantSKAlignedRaster(CGRectMake(left, baseline - descent, width, ascent + descent), &sx, &sy, &pixelWidth, &pixelHeight);
    unsigned char *bytes = calloc(pixelWidth * pixelHeight * 4, 1);
    CGContextRef context = bytes != NULL ? RevenantSKBitmapContext(bytes, pixelWidth, pixelHeight) : NULL;
    if (context != NULL) {
        CGContextScaleCTM(context, sx, sy);
        CGContextTranslateCTM(context, -aligned.origin.x, -aligned.origin.y);
        CGContextSetTextPosition(context, left, baseline);
        CTLineDraw(line, context);
        CGContextRelease(context);
        CGImageRef image = RevenantSKImageOwningBytes(bytes, pixelWidth, pixelHeight);
        if (image != NULL) {
            cache.rect = aligned;
            cache.texture = [SKTexture textureWithCGImage:image];
            [cache setImageReference:image];
            CGImageRelease(image);
        }
    } else {
        free(bytes);
    }
    CFRelease(attributed);
    CFRelease(line);
    CFRelease(font);
}

static void RevenantSKDistance1D(const double *f, size_t n, double *d, size_t *v, double *z)
{
    long k = 0;
    v[0] = 0;
    z[0] = -RevenantSKDistanceInfinity;
    z[1] = RevenantSKDistanceInfinity;
    for (size_t q = 1; q < n; q++) {
        double s = ((f[q] + (double)q * q) - (f[v[k]] + (double)v[k] * v[k])) / (2.0 * q - 2.0 * v[k]);
        while (s <= z[k]) {
            k--;
            s = ((f[q] + (double)q * q) - (f[v[k]] + (double)v[k] * v[k])) / (2.0 * q - 2.0 * v[k]);
        }
        k++;
        v[k] = q;
        z[k] = s;
        z[k + 1] = RevenantSKDistanceInfinity;
    }
    k = 0;
    for (size_t q = 0; q < n; q++) {
        while (z[k + 1] < (double)q) {
            k++;
        }
        double offset = (double)q - v[k];
        d[q] = offset * offset + f[v[k]];
    }
}

static BOOL RevenantSKSquaredDistances(const unsigned char *mask, size_t width, size_t height, double *out)
{
    size_t n = MAX(width, height);
    double *f = malloc(n * sizeof(double));
    double *d = malloc(n * sizeof(double));
    size_t *v = malloc(n * sizeof(size_t));
    double *z = malloc((n + 1) * sizeof(double));
    BOOL ok = f != NULL && d != NULL && v != NULL && z != NULL;
    if (ok) {
        for (size_t x = 0; x < width; x++) {
            for (size_t y = 0; y < height; y++) {
                f[y] = mask[y * width + x] >= 128 ? 0 : RevenantSKDistanceInfinity;
            }
            RevenantSKDistance1D(f, height, d, v, z);
            for (size_t y = 0; y < height; y++) {
                out[y * width + x] = d[y];
            }
        }
        for (size_t y = 0; y < height; y++) {
            for (size_t x = 0; x < width; x++) {
                f[x] = out[y * width + x];
            }
            RevenantSKDistance1D(f, width, d, v, z);
            for (size_t x = 0; x < width; x++) {
                out[y * width + x] = d[x];
            }
        }
    }
    free(f);
    free(d);
    free(v);
    free(z);
    return ok;
}

static void RevenantSKComposeGlow(unsigned char *pixels, const double *squared, size_t count, CGFloat glow, CGFloat red, CGFloat green, CGFloat blue, CGFloat strokeAlpha)
{
    for (size_t i = 0; i < count; i++) {
        double best = sqrt(squared[i]);
        if (best > glow) {
            continue;
        }
        double edge = best - 0.5;
        if (edge < 0) {
            edge = 0;
        }
        double alpha = RevenantSKGlowPeak * (1 - edge / glow) * strokeAlpha;
        unsigned char *q = pixels + i * 4;
        double inverse = 1 - alpha;
        q[0] = (unsigned char)(red * alpha * 255 + q[0] * inverse + 0.5);
        q[1] = (unsigned char)(green * alpha * 255 + q[1] * inverse + 0.5);
        q[2] = (unsigned char)(blue * alpha * 255 + q[2] * inverse + 0.5);
        q[3] = (unsigned char)(alpha * 255 + q[3] * inverse + 0.5);
    }
}

static void RevenantSKRasterizeShape(RevenantSKRasterCache *cache, SKShapeNode *shape, CGFloat sx, CGFloat sy)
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
    CGFloat margin = MAX(lineWidth, 0) / 2 + MAX(glow, 0);
    size_t width = 0, height = 0;
    CGRect aligned = RevenantSKAlignedRaster(CGRectInset(bounds, -margin, -margin), &sx, &sy, &width, &height);
    unsigned char *pixels = calloc(width * height * 4, 1);
    CGContextRef context = pixels != NULL ? RevenantSKBitmapContext(pixels, width, height) : NULL;
    if (context == NULL) {
        free(pixels);
        return;
    }
    CGContextScaleCTM(context, sx, sy);
    CGContextTranslateCTM(context, -aligned.origin.x, -aligned.origin.y);
    if (shape.fillColor != nil) {
        CGContextSetFillColorWithColor(context, RevenantSKColorRef(shape.fillColor));
        CGContextAddPath(context, path);
        CGContextFillPath(context);
    }
    if (glow > 0 && lineWidth > 0 && shape.strokeColor != nil) {
        unsigned char *mask = calloc(width * height, 1);
        CGContextRef maskContext = mask != NULL ? CGBitmapContextCreate(mask, width, height, 8, width, NULL, (CGBitmapInfo)kCGImageAlphaOnly) : NULL;
        double *squared = maskContext != NULL ? malloc(width * height * sizeof(double)) : NULL;
        if (maskContext != NULL && squared != NULL) {
            CGContextScaleCTM(maskContext, sx, sy);
            CGContextTranslateCTM(maskContext, -aligned.origin.x, -aligned.origin.y);
            CGContextSetLineWidth(maskContext, lineWidth);
            CGContextSetLineCap(maskContext, shape.lineCap);
            CGContextSetLineJoin(maskContext, shape.lineJoin);
            CGContextSetMiterLimit(maskContext, shape.miterLimit);
            CGContextAddPath(maskContext, path);
            CGContextStrokePath(maskContext);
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
            if (RevenantSKSquaredDistances(mask, width, height, squared)) {
                RevenantSKComposeGlow(pixels, squared, width * height, glow * sqrt(sx * sy), strokeRed, strokeGreen, strokeBlue, strokeAlpha);
            }
        }
        if (maskContext != NULL) {
            CGContextRelease(maskContext);
        }
        free(squared);
        free(mask);
    }
    if (lineWidth > 0 && shape.strokeColor != nil) {
        CGContextSetStrokeColorWithColor(context, RevenantSKColorRef(shape.strokeColor));
        CGContextSetLineWidth(context, lineWidth);
        CGContextSetLineCap(context, shape.lineCap);
        CGContextSetLineJoin(context, shape.lineJoin);
        CGContextSetMiterLimit(context, shape.miterLimit);
        CGContextAddPath(context, path);
        CGContextStrokePath(context);
    }
    CGContextRelease(context);
    CGImageRef image = RevenantSKImageOwningBytes(pixels, width, height);
    if (image != NULL) {
        cache.rect = aligned;
        cache.texture = [SKTexture textureWithCGImage:image];
        [cache setImageReference:image];
        CGImageRelease(image);
    }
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

static BOOL RevenantSKRasterFits(RevenantSKRasterCache *cache, CGFloat sx, CGFloat sy)
{
    return cache.scaleX >= sx && cache.scaleX <= sx * RevenantSKRasterFinenessLimit
        && cache.scaleY >= sy && cache.scaleY <= sy * RevenantSKRasterFinenessLimit;
}

static void RevenantSKRasterStore(RevenantSKRasterCache *cache, SKNode *node, CGFloat sx, CGFloat sy)
{
    cache.scaleX = sx;
    cache.scaleY = sy;
    if ([node isKindOfClass:[SKLabelNode class]]) {
        SKLabelNode *label = (SKLabelNode *)node;
        cache.text = label.text;
        cache.fontName = label.fontName;
        cache.fontSize = label.fontSize;
        cache.colour = label.fontColor;
        cache.horizontal = label.horizontalAlignmentMode;
        cache.vertical = label.verticalAlignmentMode;
        RevenantSKRasterizeLabel(cache, label, sx, sy);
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
        RevenantSKRasterizeShape(cache, shape, sx, sy);
    }
}

RevenantSKRasterCache *RevenantSKRasterFor(SKNode *node, CGFloat pixelsPerPointX, CGFloat pixelsPerPointY)
{
    CGFloat sx = RevenantSKQuantisedScale(pixelsPerPointX);
    CGFloat sy = RevenantSKQuantisedScale(pixelsPerPointY);
    RevenantSKRasterCache *cache = objc_getAssociatedObject(node, &RevenantSKRasterKey);
    if (cache == nil) {
        cache = [[RevenantSKRasterCache alloc] init];
        objc_setAssociatedObject(node, &RevenantSKRasterKey, cache, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        RevenantSKRasterStore(cache, node, sx, sy);
    } else if (!RevenantSKRasterMatches(cache, node) || !RevenantSKRasterFits(cache, sx, sy)) {
        RevenantSKRasterStore(cache, node, sx, sy);
    }
    return cache;
}
