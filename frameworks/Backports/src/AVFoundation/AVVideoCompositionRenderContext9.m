#import "RevenantVideoCompositing.h"

@implementation AVVideoCompositionRenderContext {
    AVVideoComposition *_videoComposition;
    CGSize _size;
    float _renderScale;
    CVPixelBufferPoolRef _pool;
}

- (instancetype)initWithRevenantComposition:(AVVideoComposition *)composition size:(CGSize)size renderScale:(float)renderScale pool:(CVPixelBufferPoolRef)pool
{
    if ((self = [super init])) {
        _videoComposition = composition;
        _size = size;
        _renderScale = renderScale;
        _pool = pool ? CVPixelBufferPoolRetain(pool) : NULL;
    }
    return self;
}

- (void)dealloc
{
    if (_pool)
        CVPixelBufferPoolRelease(_pool);
}

- (AVVideoComposition *)videoComposition
{
    return _videoComposition;
}

- (CGSize)size
{
    return _size;
}

- (float)renderScale
{
    return _renderScale;
}

- (CGAffineTransform)renderTransform
{
    return CGAffineTransformMakeScale(_renderScale, _renderScale);
}

- (AVPixelAspectRatio)pixelAspectRatio
{
    AVPixelAspectRatio ratio = {1, 1};
    return ratio;
}

- (AVEdgeWidths)edgeWidths
{
    AVEdgeWidths widths = {0, 0, 0, 0};
    return widths;
}

- (BOOL)highQualityRendering
{
    return NO;
}

- (CVPixelBufferRef)newPixelBuffer
{
    CVPixelBufferRef buffer = NULL;
    if (!_pool)
        return NULL;
    if (CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, _pool, &buffer) != kCVReturnSuccess)
        return NULL;
    return buffer;
}

@end
