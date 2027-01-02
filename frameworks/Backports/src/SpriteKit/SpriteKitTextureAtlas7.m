#import "RevenantSpriteKit.h"
#import "RevenantSKDraw.h"
#import <ImageIO/ImageIO.h>

static NSObject *RevenantAtlasLock;
static NSMapTable *RevenantAtlasSheets;
static NSMapTable *RevenantAtlasByFolder;

static void RevenantAtlasSetup(void)
{
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        RevenantAtlasLock = [[NSObject alloc] init];
        RevenantAtlasSheets = [NSMapTable strongToWeakObjectsMapTable];
        RevenantAtlasByFolder = [NSMapTable strongToWeakObjectsMapTable];
    });
}

static void RevenantAtlasFreePixels(void *info, const void *data, size_t size)
{
    free((void *)data);
}

static CGImageRef RevenantAtlasLoadImage(NSString *path)
{
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
    if (source == NULL) {
        return NULL;
    }
    CGImageRef encoded = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    if (encoded == NULL) {
        return NULL;
    }
    size_t width = CGImageGetWidth(encoded);
    size_t height = CGImageGetHeight(encoded);
    size_t stride = width * 4;
    unsigned char *pixels = calloc(height, stride);
    if (pixels == NULL) {
        CGImageRelease(encoded);
        return NULL;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, width, height, 8, stride, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), encoded);
    CGContextRelease(context);
    CGImageRelease(encoded);
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, pixels, stride * height, RevenantAtlasFreePixels);
    CGImageRef image = CGImageCreate(width, height, 8, 32, stride, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault, provider, NULL, NO, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    return image;
}

static CGFloat RevenantAtlasScreenScale(void)
{
    return [UIScreen mainScreen].scale;
}

static NSString *RevenantAtlasDeviceSuffix(void)
{
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"~ipad" : @"~iphone";
}

@implementation SKTextureAtlas {
    NSArray *_frames;
    NSMutableDictionary *_frameByName;
    NSMutableArray *_names;
    NSMutableDictionary *_textures;
    NSString *_folder;
    NSMutableDictionary *_ownedSheets;
}

+ (instancetype)atlasNamed:(NSString *)name
{
    return [self revenant_atlasInFolder:[[NSBundle mainBundle] pathForResource:name ofType:@"atlasc"] name:name];
}

+ (instancetype)revenant_atlasInFolder:(NSString *)folder name:(NSString *)name
{
    RevenantAtlasSetup();
    if (folder == nil) {
        return [[self alloc] initWithFrames:@[] folder:nil];
    }
    @synchronized (RevenantAtlasLock) {
        SKTextureAtlas *live = [RevenantAtlasByFolder objectForKey:folder];
        if (live != nil) {
            return live;
        }
        NSString *plist = [folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]];
        if (![[NSFileManager defaultManager] fileExistsAtPath:plist]) {
            for (NSString *file in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]) {
                if ([file.pathExtension isEqualToString:@"plist"]) {
                    plist = [folder stringByAppendingPathComponent:file];
                    break;
                }
            }
        }
        NSArray *frames = RevenantSKAtlasSubimages(plist) ?: @[];
        SKTextureAtlas *atlas = [[self alloc] initWithFrames:frames folder:folder];
        [RevenantAtlasByFolder setObject:atlas forKey:folder];
        return atlas;
    }
}

+ (instancetype)atlasWithDictionary:(NSDictionary *)dictionary
{
    RevenantAtlasSetup();
    NSMutableArray *frames = [NSMutableArray array];
    NSMutableDictionary *sheets = [NSMutableDictionary dictionary];
    for (NSString *name in dictionary) {
        id value = dictionary[name];
        CGImageRef image = NULL;
        if ([value isKindOfClass:[NSURL class]]) {
            image = RevenantAtlasLoadImage([value path]);
        } else if ([value isKindOfClass:[NSString class]]) {
            image = RevenantAtlasLoadImage(value);
        } else if ([value isKindOfClass:[UIImage class]]) {
            image = CGImageRetain([value CGImage]);
        } else {
            [NSException raise:NSInvalidArgumentException format:@"Unsupported class:%@ passed into [SKTextureAtlas atlasWithDictionary:]. Use UIImage, NSURL or NSString instead.", NSStringFromClass([value class])];
        }
        if (image == NULL) {
            continue;
        }
        NSString *key = [NSString stringWithFormat:@"%p", image];
        sheets[key] = [[RevenantSKImageToken alloc] initWithImage:image];
        CGSize size = CGSizeMake(CGImageGetWidth(image), CGImageGetHeight(image));
        CGImageRelease(image);
        [frames addObject:@{@"name": name, @"sheet": key, @"scale": @1, @"sheetSize": RevenantSKValueOfSize(size), @"textureRect": RevenantSKValueOfRect(CGRectMake(0, 0, 1, 1)), @"pixelRect": RevenantSKValueOfRect(CGRectMake(0, 0, size.width, size.height)), @"spriteOffset": RevenantSKValueOfPoint(CGPointZero), @"spriteSourceSize": RevenantSKValueOfSize(size), @"rotated": @NO}];
    }
    SKTextureAtlas *atlas = [[self alloc] initWithFrames:frames folder:nil];
    for (NSString *key in sheets) {
        [atlas revenant_setSheet:sheets[key] forPath:key];
    }
    return atlas;
}

+ (void)preloadTextureAtlasesNamed:(NSArray *)names withCompletionHandler:(void (^)(NSError *error, NSArray *foundAtlases))completionHandler
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSMutableArray *atlases = [NSMutableArray array];
        for (NSString *name in names) {
            SKTextureAtlas *atlas = [self atlasNamed:name];
            [atlas revenant_loadSheets];
            [atlases addObject:atlas];
        }
        completionHandler(nil, atlases);
    });
}

- (instancetype)initWithFrames:(NSArray *)frames folder:(NSString *)folder
{
    self = [super init];
    if (self) {
        _folder = folder;
        _frames = frames;
        _frameByName = [NSMutableDictionary dictionary];
        _names = [NSMutableArray array];
        for (NSDictionary *frame in frames) {
            NSString *name = frame[@"name"];
            if (_frameByName[name] == nil) {
                [_names addObject:name];
            }
            _frameByName[name] = frame;
        }
        _textures = [NSMutableDictionary dictionary];
        _ownedSheets = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSArray *)textureNames
{
    @synchronized (RevenantAtlasLock) {
        return [_names copy];
    }
}

- (void)revenant_setSheet:(RevenantSKImageToken *)token forPath:(NSString *)path
{
    @synchronized (RevenantAtlasLock) {
        _ownedSheets[path] = token;
    }
}

- (RevenantSKImageToken *)revenant_loadedSheet:(NSString *)path
{
    @synchronized (RevenantAtlasLock) {
        RevenantSKImageToken *owned = _ownedSheets[path];
        if (owned == nil) {
            owned = [RevenantAtlasSheets objectForKey:path];
            if (owned != nil) {
                _ownedSheets[path] = owned;
            }
        }
        return owned;
    }
}

- (RevenantSKImageToken *)revenant_tokenForSheet:(NSString *)path
{
    if (path == nil) {
        return nil;
    }
    RevenantSKImageToken *loaded = [self revenant_loadedSheet:path];
    if (loaded != nil) {
        return loaded;
    }
    CGImageRef image = RevenantAtlasLoadImage(path);
    if (image == NULL) {
        return nil;
    }
    RevenantSKImageToken *token = [[RevenantSKImageToken alloc] initWithImage:image];
    CGImageRelease(image);
    @synchronized (RevenantAtlasLock) {
        loaded = [self revenant_loadedSheet:path];
        if (loaded != nil) {
            return loaded;
        }
        [RevenantAtlasSheets setObject:token forKey:path];
        _ownedSheets[path] = token;
        return token;
    }
}

- (void)revenant_loadSheets
{
    NSMutableArray *paths = [NSMutableArray array];
    @synchronized (RevenantAtlasLock) {
        for (NSDictionary *frame in _frames) {
            [paths addObject:frame[@"sheet"]];
        }
    }
    for (NSString *path in paths) {
        [self revenant_tokenForSheet:path];
    }
}

- (void)preloadWithCompletionHandler:(void (^)(void))completionHandler
{
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        [self revenant_loadSheets];
        completionHandler();
    });
}

- (SKTexture *)textureNamed:(NSString *)name
{
    @synchronized (RevenantAtlasLock) {
        if (name == nil) {
            return nil;
        }
        SKTexture *cached = _textures[name];
        if (cached != nil) {
            return cached;
        }
        SKTexture *texture = nil;
        for (NSString *candidate in RevenantSKAtlasCandidates(name, RevenantAtlasScreenScale(), RevenantAtlasDeviceSuffix())) {
            NSDictionary *frame = _frameByName[candidate];
            if (frame == nil) {
                continue;
            }
            RevenantSKImageToken *token = [self revenant_tokenForSheet:frame[@"sheet"]];
            if (token == nil) {
                break;
            }
            texture = RevenantSKAtlasFrameTexture(token, RevenantSKSizeOfValue(frame[@"sheetSize"]), RevenantSKRectOfValue(frame[@"pixelRect"]), RevenantSKSizeOfValue(frame[@"spriteSourceSize"]), RevenantSKPointOfValue(frame[@"spriteOffset"]), [frame[@"rotated"] boolValue], [frame[@"scale"] doubleValue]);
            break;
        }
        if (texture == nil) {
            texture = RevenantSKPlaceholderTexture();
        }
        _textures[name] = texture;
        return texture;
    }
}

@end
