#ifndef RevenantSKDraw_h
#define RevenantSKDraw_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>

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
    SKBlendMode blendMode;
    NSUInteger first;
    NSUInteger count;
} RevenantSKRun;

typedef struct {
    float z;
    NSUInteger sequence;
    __unsafe_unretained SKTexture *texture;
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

CGAffineTransform RevenantSKSceneTransform(SKScene *scene, CGSize viewSize);
void RevenantSKDrawListBuild(RevenantSKDrawList *list, SKScene *scene, CGSize viewSize);
void RevenantSKDrawListFree(RevenantSKDrawList *list);

#endif
