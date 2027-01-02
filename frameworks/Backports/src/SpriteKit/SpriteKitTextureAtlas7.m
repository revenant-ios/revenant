#import "RevenantSpriteKit.h"
#import "RevenantSKDraw.h"
#import <ImageIO/ImageIO.h>

static CGImageRef RevenantSKAtlasLoadImage(NSString *path)
{
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (source == NULL) {
        return NULL;
    }
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    return image;
}

@implementation SKTextureAtlas {
    NSArray *_frames;
    NSMutableDictionary *_frameByName;
    NSMutableDictionary *_sheets;
    NSMutableDictionary *_textures;
}

+ (instancetype)atlasNamed:(NSString *)name
{
    return [self revenant_atlasInFolder:[[NSBundle mainBundle] pathForResource:name ofType:@"atlasc"] name:name];
}

+ (instancetype)revenant_atlasInFolder:(NSString *)folder name:(NSString *)name
{
    NSArray *frames = nil;
    if (folder != nil) {
        NSString *plist = [folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]];
        if (![[NSFileManager defaultManager] fileExistsAtPath:plist]) {
            NSArray *plists = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL];
            for (NSString *file in plists) {
                if ([file.pathExtension isEqualToString:@"plist"]) {
                    plist = [folder stringByAppendingPathComponent:file];
                    break;
                }
            }
        }
        frames = RevenantSKAtlasSubimages(plist);
    }
    return [[self alloc] initWithFrames:frames ?: @[] sheets:[NSMutableDictionary dictionary]];
}

+ (instancetype)atlasWithDictionary:(NSDictionary *)dictionary
{
    NSMutableArray *frames = [NSMutableArray array];
    NSMutableDictionary *sheets = [NSMutableDictionary dictionary];
    for (NSString *name in dictionary) {
        id value = dictionary[name];
        CGImageRef image = NULL;
        if ([value isKindOfClass:[NSURL class]]) {
            image = RevenantSKAtlasLoadImage([value path]);
        } else if ([value isKindOfClass:[NSString class]]) {
            image = RevenantSKAtlasLoadImage(value);
        } else if ([value isKindOfClass:[UIImage class]]) {
            image = CGImageRetain([value CGImage]);
        } else {
            [NSException raise:NSInvalidArgumentException format:@"Unsupported class:%@ passed into [SKTextureAtlas atlasWithDictionary:]. Use UIImage, NSURL or NSString instead.", NSStringFromClass([value class])];
        }
        if (image == NULL) {
            continue;
        }
        NSString *key = [NSString stringWithFormat:@"%p", image];
        RevenantSKImageToken *token = [[RevenantSKImageToken alloc] initWithImage:image];
        sheets[key] = token;
        CGSize size = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
        [frames addObject:@{@"name": name, @"sheet": key, @"sheetSize": RevenantSKValueOfSize(size), @"textureRect": RevenantSKValueOfRect(CGRectMake(0, 0, 1, 1)), @"pixelRect": RevenantSKValueOfRect(CGRectMake(0, 0, size.width, size.height)), @"spriteOffset": RevenantSKValueOfPoint(CGPointZero), @"spriteSourceSize": RevenantSKValueOfSize(size), @"rotated": @NO}];
        CGImageRelease(image);
    }
    return [[self alloc] initWithFrames:frames sheets:sheets];
}

+ (void)preloadTextureAtlasesNamed:(NSArray *)names withCompletionHandler:(void (^)(NSError *error, NSArray *foundAtlases))completionHandler
{
    NSMutableArray *atlases = [NSMutableArray array];
    for (NSString *name in names) {
        [atlases addObject:[self atlasNamed:name]];
    }
    for (SKTextureAtlas *atlas in atlases) {
        [atlas revenant_loadSheets];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        completionHandler(nil, atlases);
    });
}

- (instancetype)initWithFrames:(NSArray *)frames sheets:(NSMutableDictionary *)sheets
{
    self = [super init];
    if (self) {
        _frames = frames;
        _frameByName = [NSMutableDictionary dictionary];
        for (NSDictionary *frame in frames) {
            _frameByName[frame[@"name"]] = frame;
        }
        _sheets = sheets;
        _textures = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray *)textureNames
{
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *frame in _frames) {
        [names addObject:frame[@"name"]];
    }
    return names;
}

- (RevenantSKImageToken *)revenant_tokenForSheet:(NSString *)path
{
    RevenantSKImageToken *token = _sheets[path];
    if (token == nil) {
        CGImageRef image = RevenantSKAtlasLoadImage(path);
        if (image == NULL) {
            return nil;
        }
        token = [[RevenantSKImageToken alloc] initWithImage:image];
        CGImageRelease(image);
        _sheets[path] = token;
    }
    return token;
}

- (void)revenant_loadSheets
{
    for (NSDictionary *frame in _frames) {
        [self revenant_tokenForSheet:frame[@"sheet"]];
    }
}

- (void)preloadWithCompletionHandler:(void (^)(void))completionHandler
{
    [self revenant_loadSheets];
    dispatch_async(dispatch_get_main_queue(), completionHandler);
}

- (SKTexture *)textureNamed:(NSString *)name
{
    SKTexture *cached = _textures[name];
    if (cached != nil) {
        return cached;
    }
    NSDictionary *frame = _frameByName[name] ?: _frameByName[[name stringByAppendingPathExtension:@"png"]];
    SKTexture *texture = nil;
    if (frame != nil) {
        RevenantSKImageToken *token = [self revenant_tokenForSheet:frame[@"sheet"]];
        CGRect pixels = RevenantSKRectOfValue(frame[@"pixelRect"]);
        texture = RevenantSKAtlasFrameTexture(token, RevenantSKSizeOfValue(frame[@"sheetSize"]), pixels, RevenantSKSizeOfValue(frame[@"spriteSourceSize"]), RevenantSKPointOfValue(frame[@"spriteOffset"]), [frame[@"rotated"] boolValue]);
    } else {
        texture = RevenantSKPlaceholderTexture();
    }
    if (texture != nil) {
        _textures[name] = texture;
    }
    return texture;
}

@end
