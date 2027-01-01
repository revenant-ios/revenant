#import "RevenantSpriteKit.h"

@interface SKTexture ()
@property (nonatomic, readonly) CGRect textureRect;
@property (nonatomic, readonly) CGSize size;
@end

@implementation SKTexture {
    CGRect _textureRect;
    CGSize _imageSize;
    CGSize _size;
    SKTextureFilteringMode _filteringMode;
    BOOL _usesMipmaps;
    NSData *_pixelData;
    CGImageRef _cgImage;
}

@synthesize textureRect = _textureRect;
@synthesize size = _size;
@synthesize filteringMode = _filteringMode;
@synthesize usesMipmaps = _usesMipmaps;

- (instancetype)init
{
    self = [super init];
    if (self) {
        _textureRect = CGRectMake(0, 0, 1, 1);
        _filteringMode = SKTextureFilteringLinear;
    }
    return self;
}

+ (instancetype)textureWithRect:(CGRect)rect inTexture:(SKTexture *)texture
{
    SKTexture *result = [[self alloc] init];
    result->_imageSize = texture->_imageSize;
    result->_textureRect = rect;
    result->_size = CGSizeMake(rect.size.width * texture->_imageSize.width, rect.size.height * texture->_imageSize.height);
    return result;
}

+ (instancetype)textureWithData:(NSData *)pixelData size:(CGSize)size
{
    if (pixelData == nil) {
        return nil;
    }
    SKTexture *result = [[self alloc] init];
    result->_imageSize = size;
    result->_size = size;
    result->_pixelData = [pixelData copy];
    return result;
}

+ (instancetype)textureWithCGImage:(CGImageRef)image
{
    if (image == NULL) {
        return nil;
    }
    SKTexture *result = [[self alloc] init];
    result->_cgImage = CGImageRetain(image);
    result->_imageSize = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    result->_size = result->_imageSize;
    return result;
}

#if !defined(REVENANT_HOST_BUILD)
+ (instancetype)textureWithImage:(UIImage *)image
{
    return [self textureWithCGImage:image.CGImage];
}

+ (instancetype)textureWithImageNamed:(NSString *)name
{
    UIImage *image = [UIImage imageNamed:name];
    return image ? [self textureWithImage:image] : nil;
}
#endif

- (CGImageRef)revenantCGImage
{
    return _cgImage;
}

- (void)dealloc
{
    if (_cgImage) {
        CGImageRelease(_cgImage);
    }
}

- (id)copyWithZone:(NSZone *)zone
{
    SKTexture *copy = [[[self class] allocWithZone:zone] init];
    copy->_imageSize = _imageSize;
    copy->_textureRect = _textureRect;
    copy->_size = _size;
    copy->_filteringMode = _filteringMode;
    copy->_pixelData = _pixelData;
    if (_cgImage) {
        copy->_cgImage = CGImageRetain(_cgImage);
    }
    return copy;
}

@end

CGImageRef RevenantSKTextureImage(SKTexture *texture)
{
    return [texture revenantCGImage];
}
