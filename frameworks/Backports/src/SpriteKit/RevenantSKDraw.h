#ifndef RevenantSKDraw_h
#define RevenantSKDraw_h

#import <Foundation/Foundation.h>
#import <TargetConditionals.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import <objc/runtime.h>

typedef struct {
    float x;
    float y;
    float u;
    float v;
    unsigned char r;
    unsigned char g;
    unsigned char b;
    unsigned char a;
} RevenantSKVertex;

#define RevenantSKMaximumCropDepth 8

#if TARGET_OS_IPHONE
#define RevenantSKValueOfSize(s) [NSValue valueWithCGSize:(s)]
#define RevenantSKValueOfRect(r) [NSValue valueWithCGRect:(r)]
#define RevenantSKValueOfPoint(p) [NSValue valueWithCGPoint:(p)]
#define RevenantSKSizeOfValue(v) [(v) CGSizeValue]
#define RevenantSKRectOfValue(v) [(v) CGRectValue]
#define RevenantSKPointOfValue(v) [(v) CGPointValue]
#else
#define RevenantSKValueOfSize(s) [NSValue valueWithSize:(s)]
#define RevenantSKValueOfRect(r) [NSValue valueWithRect:(r)]
#define RevenantSKValueOfPoint(p) [NSValue valueWithPoint:(p)]
#define RevenantSKSizeOfValue(v) [(v) sizeValue]
#define RevenantSKRectOfValue(v) [(v) rectValue]
#define RevenantSKPointOfValue(v) [(v) pointValue]
#endif

CGRect RevenantSKAtlasNormalisedRect(CGRect pixels, CGSize sheet);
NSArray *RevenantSKAtlasSubimages(NSString *plistPath);
CGFloat RevenantSKSheetScale(NSString *sheetName);
NSArray *RevenantSKAtlasCandidates(NSString *name, CGFloat scale, NSString *device);

enum {
    RevenantSKRunDraw = 0,
    RevenantSKRunMask = 1,
    RevenantSKRunBegin = 2,
    RevenantSKRunChildren = 3,
    RevenantSKRunCompose = 4,
};

typedef struct {
    __unsafe_unretained SKTexture *texture;
    CGImageRef image;
    SKBlendMode blendMode;
    NSUInteger tile;
    NSUInteger first;
    NSUInteger count;
    NSUInteger kind;
    NSUInteger depth;
    int scissor[4];
} RevenantSKRun;

typedef struct {
    float z;
    NSUInteger sequence;
    __unsafe_unretained SKTexture *texture;
    CGImageRef image;
    SKBlendMode blendMode;
    NSUInteger tile;
    BOOL crop;
    NSUInteger group;
    RevenantSKVertex vertices[6];
} RevenantSKQuad;

typedef struct {
    RevenantSKQuad *quads;
    NSUInteger count;
    NSUInteger capacity;
} RevenantSKBuffer;

typedef struct {
    RevenantSKBuffer children;
    RevenantSKBuffer mask;
    RevenantSKQuad **sorted;
    NSUInteger sortedCount;
    NSUInteger sortedCapacity;
} RevenantSKGroup;

typedef struct {
    RevenantSKVertex *vertices;
    NSUInteger vertexCount;
    RevenantSKRun *runs;
    NSUInteger runCount;
    RevenantSKBuffer root;
    NSInteger currentGroup;
    BOOL currentMask;
    RevenantSKGroup *groups;
    NSUInteger groupCount;
    NSUInteger groupCapacity;
    RevenantSKQuad **sorted;
    NSUInteger sortedCount;
    NSUInteger sortedCapacity;
    NSUInteger runCapacity;
    NSUInteger vertexCapacity;
    NSUInteger sequence;
    NSUInteger maximumTexture;
    NSUInteger viewWidth;
    NSUInteger viewHeight;
} RevenantSKDrawList;

typedef struct {
    size_t coreX0, coreX1, coreY0, coreY1;
    size_t extentX0, extentX1, extentY0, extentY1;
} RevenantSKTile;

@interface RevenantSKRasterCache : NSObject
@property (nonatomic, strong) SKTexture *texture;
@property (nonatomic) CGRect rect;
@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSString *fontName;
@property (nonatomic) CGFloat fontSize;
@property (nonatomic, strong) id colour;
@property (nonatomic, strong) id other;
@property (nonatomic) NSInteger horizontal;
@property (nonatomic) NSInteger vertical;
@property (nonatomic) CGPathRef path;
@property (nonatomic) CGImageRef image;
@property (nonatomic) CGFloat lineWidth;
@property (nonatomic) CGFloat glowWidth;
@property (nonatomic) CGLineCap lineCap;
@property (nonatomic) CGLineJoin lineJoin;
@property (nonatomic) CGFloat miterLimit;
@property (nonatomic) CGFloat scaleX;
@property (nonatomic) CGFloat scaleY;
- (void)setPathReference:(CGPathRef)path;
- (void)setImageReference:(CGImageRef)image;
@end

RevenantSKRasterCache *RevenantSKRasterFor(SKNode *node, CGFloat pixelsPerPointX, CGFloat pixelsPerPointY);
CGImageRef RevenantSKTextureImage(SKTexture *texture);
#if TARGET_OS_IPHONE
BOOL RevenantSKTextureTrim(SKTexture *texture, CGPoint *offset, CGSize *imageSize, CGSize *pixelSize, BOOL *rotated);
#endif

NSUInteger RevenantSKTileCount(size_t width, size_t height, NSUInteger maximum);
RevenantSKTile RevenantSKTileFor(size_t width, size_t height, NSUInteger maximum, NSUInteger index);

CGAffineTransform RevenantSKSceneTransform(SKScene *scene, CGSize viewSize);
SKCameraNode *RevenantSKActiveCamera(SKScene *scene);
BOOL RevenantSKCameraContainsNode(SKCameraNode *camera, SKNode *node);
NSSet *RevenantSKCameraContainedNodes(SKCameraNode *camera);
CGPoint RevenantSKScenePointInView(SKScene *scene, CGSize viewSize, CGPoint point);
CGPoint RevenantSKViewPointInScene(SKScene *scene, CGSize viewSize, CGPoint point);
void RevenantSKDrawListBuild(RevenantSKDrawList *list, SKScene *scene, CGSize viewSize, NSUInteger maximumTexture);
void RevenantSKDrawListFree(RevenantSKDrawList *list);

#endif
