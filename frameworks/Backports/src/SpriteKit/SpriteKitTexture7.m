#import "RevenantSpriteKit.h"
#import "RevenantSKDraw.h"

@interface SKTexture ()
@property (nonatomic, readonly) CGRect textureRect;
@property (nonatomic, readonly) CGSize size;
@end

@implementation RevenantSKImageToken {
    CGImageRef _image;
}

- (instancetype)initWithImage:(CGImageRef)image
{
    self = [super init];
    if (self) {
        _image = CGImageRetain(image);
    }
    return self;
}

- (CGImageRef)image
{
    return _image;
}

- (void)dealloc
{
    CGImageRelease(_image);
}

@end

static RevenantSKImageToken *RevenantSKPlaceholderToken(void);

@implementation SKTexture {
    CGRect _textureRect;
    CGSize _imageSize;
    CGSize _size;
    SKTextureFilteringMode _filteringMode;
    BOOL _usesMipmaps;
    NSData *_pixelData;
    RevenantSKImageToken *_token;
    BOOL _hasAtlasFrame;
    CGPoint _spriteOffset;
    CGSize _frameImageSize;
    CGSize _framePixelSize;
    BOOL _frameRotated;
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
    CGRect parent = texture->_textureRect;
    result->_imageSize = texture->_imageSize;
    result->_textureRect = CGRectMake(parent.origin.x + rect.origin.x * parent.size.width,
                                      parent.origin.y + rect.origin.y * parent.size.height,
                                      rect.size.width * parent.size.width,
                                      rect.size.height * parent.size.height);
    result->_size = CGSizeMake(rect.size.width * texture->_size.width, rect.size.height * texture->_size.height);
    result->_token = texture->_token;
    result->_filteringMode = texture->_filteringMode;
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
    result->_token = [[RevenantSKImageToken alloc] initWithImage:image];
    result->_imageSize = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
    result->_size = result->_imageSize;
    return result;
}

#if !defined(REVENANT_HOST_BUILD)
+ (instancetype)textureWithImage:(UIImage *)image
{
    SKTexture *texture = [self textureWithCGImage:image.CGImage];
    if (texture != nil) {
        texture->_size = image.size;
    }
    return texture;
}

+ (instancetype)textureWithImageNamed:(NSString *)name
{
    UIImage *image = [UIImage imageNamed:name];
    if (image != nil) {
        return [self textureWithImage:image];
    }
    NSLog(@"SKTexture: Error loading image resource: \"%@\"", name);
    SKTexture *placeholder = [[self alloc] init];
    placeholder->_token = RevenantSKPlaceholderToken();
    placeholder->_imageSize = CGSizeMake(128, 128);
    placeholder->_size = placeholder->_imageSize;
    return placeholder;
}
#endif

- (CGImageRef)revenantCGImage
{
    return _token.image;
}

- (RevenantSKImageToken *)revenantImageToken
{
    return _token;
}

- (id)copyWithZone:(NSZone *)zone
{
    SKTexture *copy = [[[self class] allocWithZone:zone] init];
    copy->_imageSize = _imageSize;
    copy->_textureRect = _textureRect;
    copy->_size = _size;
    copy->_filteringMode = _filteringMode;
    copy->_pixelData = _pixelData;
    copy->_token = _token;
    copy->_hasAtlasFrame = _hasAtlasFrame;
    copy->_spriteOffset = _spriteOffset;
    copy->_frameImageSize = _frameImageSize;
    copy->_framePixelSize = _framePixelSize;
    copy->_frameRotated = _frameRotated;
    return copy;
}

+ (instancetype)revenantAtlasFrameWithToken:(RevenantSKImageToken *)token sheet:(CGSize)sheet pixelRect:(CGRect)pixelRect sourceSize:(CGSize)sourceSize offset:(CGPoint)offset rotated:(BOOL)rotated scale:(CGFloat)scale
{
    SKTexture *result = [[self alloc] init];
    result->_token = token;
    result->_imageSize = sheet;
    result->_textureRect = RevenantSKAtlasNormalisedRect(pixelRect, sheet);
    result->_size = sourceSize;
    result->_hasAtlasFrame = YES;
    result->_spriteOffset = offset;
    CGSize pixels = rotated ? CGSizeMake(pixelRect.size.height, pixelRect.size.width) : pixelRect.size;
    result->_framePixelSize = pixels;
    result->_frameImageSize = CGSizeMake(pixels.width / scale, pixels.height / scale);
    result->_frameRotated = rotated;
    return result;
}

+ (instancetype)revenantPlaceholder
{
    SKTexture *placeholder = [[self alloc] init];
    placeholder->_token = RevenantSKPlaceholderToken();
    placeholder->_imageSize = CGSizeMake(128, 128);
    placeholder->_size = placeholder->_imageSize;
    return placeholder;
}

- (BOOL)revenantTrimOffset:(CGPoint *)offset imageSize:(CGSize *)imageSize pixelSize:(CGSize *)pixelSize rotated:(BOOL *)rotated
{
    if (!_hasAtlasFrame) {
        return NO;
    }
    *offset = _spriteOffset;
    *imageSize = _frameImageSize;
    *pixelSize = _framePixelSize;
    *rotated = _frameRotated;
    return YES;
}

@end


SKTexture *RevenantSKAtlasFrameTexture(RevenantSKImageToken *token, CGSize sheet, CGRect pixelRect, CGSize sourceSize, CGPoint offset, BOOL rotated, CGFloat scale)
{
    return [SKTexture revenantAtlasFrameWithToken:token sheet:sheet pixelRect:pixelRect sourceSize:sourceSize offset:offset rotated:rotated scale:scale];
}

SKTexture *RevenantSKPlaceholderTexture(void)
{
    return [SKTexture revenantPlaceholder];
}

BOOL RevenantSKTextureTrim(SKTexture *texture, CGPoint *offset, CGSize *imageSize, CGSize *pixelSize, BOOL *rotated)
{
    return [texture revenantTrimOffset:offset imageSize:imageSize pixelSize:pixelSize rotated:rotated];
}

static void RevenantSKReleasePixels(void *info, const void *data, size_t size)
{
    free((void *)data);
}

static RevenantSKImageToken *RevenantSKPlaceholderToken(void)
{
    const size_t side = 128;
    unsigned char *bytes = malloc(side * side * 4);
    if (bytes == NULL) {
        NSLog(@"SKTexture: no memory for the placeholder image");
        return nil;
    }
    for (size_t i = 0; i < side * side; i++) {
        bytes[i * 4] = 255;
        bytes[i * 4 + 1] = 255;
        bytes[i * 4 + 2] = 255;
        bytes[i * 4 + 3] = 255;
    }
    for (size_t y = 32; y < 96; y++) {
        for (size_t x = 32; x < 96; x++) {
            unsigned char *p = bytes + (y * side + x) * 4;
            p[0] = 228;
            p[1] = 66;
            p[2] = 0;
        }
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, side * side * 4, RevenantSKReleasePixels);
    CGImageRef image = CGImageCreate(side, side, 8, 32, side * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault, provider, NULL, false, kCGRenderingIntentDefault);
    RevenantSKImageToken *token = [[RevenantSKImageToken alloc] initWithImage:image];
    CGImageRelease(image);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    return token;
}

RevenantSKImageToken *RevenantSKTextureToken(SKTexture *texture)
{
    return [texture revenantImageToken];
}

CGImageRef RevenantSKTextureImage(SKTexture *texture)
{
    return [texture revenantCGImage];
}
