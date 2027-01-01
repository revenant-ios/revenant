#ifndef RevenantSKDraw_h
#define RevenantSKDraw_h

#import <Foundation/Foundation.h>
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

typedef struct {
    __unsafe_unretained SKTexture *texture;
    CGImageRef image;
    SKBlendMode blendMode;
    NSUInteger first;
    NSUInteger count;
} RevenantSKRun;

typedef struct {
    float z;
    NSUInteger sequence;
    __unsafe_unretained SKTexture *texture;
    CGImageRef image;
    SKBlendMode blendMode;
    RevenantSKVertex vertices[6];
} RevenantSKQuad;

typedef struct {
    RevenantSKVertex *vertices;
    NSUInteger vertexCount;
    RevenantSKRun *runs;
    NSUInteger runCount;
    RevenantSKQuad *quads;
    NSUInteger quadCount;
    NSUInteger quadCapacity;
    NSUInteger *order;
    NSUInteger orderCapacity;
    NSUInteger runCapacity;
    NSUInteger vertexCapacity;
    NSUInteger sequence;
} RevenantSKDrawList;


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
- (void)setPathReference:(CGPathRef)path;
- (void)setImageReference:(CGImageRef)image;
@end

RevenantSKRasterCache *RevenantSKRasterFor(SKNode *node);

CGAffineTransform RevenantSKSceneTransform(SKScene *scene, CGSize viewSize);
void RevenantSKDrawListBuild(RevenantSKDrawList *list, SKScene *scene, CGSize viewSize);
void RevenantSKDrawListFree(RevenantSKDrawList *list);

#endif
