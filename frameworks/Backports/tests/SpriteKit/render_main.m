#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <CoreGraphics/CoreGraphics.h>
#import <SpriteKit/SpriteKit.h>
#import "RevenantSKDraw.h"

static NSMutableDictionary *gImages;

typedef struct {
    unsigned char *bytes;
    NSUInteger width;
    NSUInteger height;
    BOOL nearest;
} TextureData;

static void RegisterImage(id texture, CGImageRef image)
{
    gImages[[NSValue valueWithNonretainedObject:texture]] = [NSValue valueWithPointer:CGImageRetain(image)];
}

CGImageRef RevenantSKTextureImage(SKTexture *texture)
{
    NSValue *value = texture != nil ? gImages[[NSValue valueWithNonretainedObject:texture]] : nil;
    return value != nil ? (CGImageRef)value.pointerValue : NULL;
}

static SKTexture *MakeTexture(NSUInteger width, NSUInteger height, const unsigned char *rgba)
{
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    unsigned char *copy = malloc(width * height * 4);
    memcpy(copy, rgba, width * height * 4);
    CGContextRef context = CGBitmapContextCreate(copy, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGImageRef image = CGBitmapContextCreateImage(context);
    SKTexture *texture = [SKTexture textureWithCGImage:image];
    texture.filteringMode = SKTextureFilteringNearest;
    RegisterImage(texture, image);
    CGImageRelease(image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    return texture;
}

static SKTexture *MakeSubtexture(SKTexture *parent, CGRect rect)
{
    SKTexture *part = [SKTexture textureWithRect:rect inTexture:parent];
    RegisterImage(part, RevenantSKTextureImage(parent));
    return part;
}

static TextureData *DataOfImage(CGImageRef image)
{
    NSUInteger width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    unsigned char *bytes = calloc(width * height * 4, 1);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, width, height, 8, width * 4, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    TextureData *data = malloc(sizeof(TextureData));
    data->bytes = bytes;
    data->width = width;
    data->height = height;
    data->nearest = NO;
    return data;
}

static NSUInteger gTextureLimit = 16;

static TextureData *DataOfTexture(SKTexture *texture)
{
    if (texture == nil) {
        return NULL;
    }
    TextureData *data = DataOfImage(RevenantSKTextureImage(texture));
    data->nearest = texture.filteringMode == SKTextureFilteringNearest;
    return data;
}

static NSData *Reference(SKScene *scene, NSUInteger width, NSUInteger height)
{
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    id<MTLCommandQueue> queue = [device newCommandQueue];
    SKRenderer *renderer = [SKRenderer rendererWithDevice:device];
    renderer.scene = scene;
    [renderer updateAtTime:0];
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:width height:height mipmapped:NO];
    descriptor.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    descriptor.storageMode = MTLStorageModeShared;
    id<MTLTexture> target = [device newTextureWithDescriptor:descriptor];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLCommandBuffer> buffer = [queue commandBuffer];
    [renderer renderWithViewport:CGRectMake(0, 0, width, height) commandBuffer:buffer renderPassDescriptor:pass];
    [buffer commit];
    [buffer waitUntilCompleted];
    NSMutableData *data = [NSMutableData dataWithLength:width * height * 4];
    [target getBytes:data.mutableBytes bytesPerRow:width * 4 fromRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:0];
    return data;
}

enum { BlendAlpha, BlendAdd, BlendSubtract, BlendMultiply, BlendMultiplyX2, BlendScreen, BlendReplace, BlendMultiplyAlpha };

static void Blend(SKBlendMode mode, const float *src, float sourceAlpha, float *dst)
{
    for (int c = 0; c < 3; c++) {
        float s = src[c], d = dst[c];
        switch (mode) {
            case SKBlendModeAlpha: dst[c] = s + d * (1 - sourceAlpha); break;
            case SKBlendModeAdd: dst[c] = s + d; break;
            case SKBlendModeSubtract: dst[c] = d - s * sourceAlpha; break;
            case SKBlendModeMultiply: dst[c] = s * d; break;
            case SKBlendModeMultiplyX2: dst[c] = 2 * s * d; break;
            case SKBlendModeScreen: dst[c] = s * (1 - d) + d; break;
            case SKBlendModeReplace: dst[c] = s; break;
            case SKBlendModeMultiplyAlpha: dst[c] = s * d + d * (1 - sourceAlpha); break;
        }
    }
}

static void Sample(TextureData *texture, float u, float v, float *out)
{
    if (texture == NULL) {
        out[0] = out[1] = out[2] = out[3] = 1;
        return;
    }
    if (texture->nearest) {
        int sx = (int)floorf(u * texture->width), sy = (int)floorf(v * texture->height);
        if (sx < 0) sx = 0; if (sx >= (int)texture->width) sx = texture->width - 1;
        if (sy < 0) sy = 0; if (sy >= (int)texture->height) sy = texture->height - 1;
        const unsigned char *p = texture->bytes + (sy * texture->width + sx) * 4;
        for (int c = 0; c < 4; c++) out[c] = p[c] / 255.0f;
        return;
    }
    float x = u * texture->width - 0.5f;
    float y = v * texture->height - 0.5f;
    int x0 = (int)floorf(x), y0 = (int)floorf(y);
    float fx = x - x0, fy = y - y0;
    float acc[4] = {0, 0, 0, 0};
    for (int j = 0; j < 2; j++) for (int i = 0; i < 2; i++) {
        int sx = x0 + i, sy = y0 + j;
        if (sx < 0) sx = 0; if (sx >= (int)texture->width) sx = texture->width - 1;
        if (sy < 0) sy = 0; if (sy >= (int)texture->height) sy = texture->height - 1;
        float w = (i ? fx : 1 - fx) * (j ? fy : 1 - fy);
        const unsigned char *p = texture->bytes + (sy * texture->width + sx) * 4;
        for (int c = 0; c < 4; c++) acc[c] += w * p[c] / 255.0f;
    }
    for (int c = 0; c < 4; c++) out[c] = acc[c];
}

static void Rasterise(RevenantSKDrawList *list, float *target, NSUInteger width, NSUInteger height)
{
    float *current = target;
    float *parentTarget[RevenantSKMaximumCropDepth] = {NULL};
    float *maskBuffer[RevenantSKMaximumCropDepth] = {NULL};
    float *childBuffer[RevenantSKMaximumCropDepth] = {NULL};
    for (NSUInteger r = 0; r < list->runCount; r++) {
        RevenantSKRun run = list->runs[r];
        NSUInteger level = run.depth;
        if (run.kind == RevenantSKRunBegin) {
            parentTarget[level] = current;
            maskBuffer[level] = calloc(width * height, sizeof(float));
            continue;
        }
        if (run.kind == RevenantSKRunChildren) {
            childBuffer[level] = malloc(width * height * 3 * sizeof(float));
            memcpy(childBuffer[level], parentTarget[level], width * height * 3 * sizeof(float));
            current = childBuffer[level];
            continue;
        }
        if (run.kind == RevenantSKRunCompose) {
            float *mask = maskBuffer[level], *child = childBuffer[level], *parent = parentTarget[level];
            for (int y = run.scissor[1]; y < run.scissor[1] + run.scissor[3]; y++) {
                for (int x = run.scissor[0]; x < run.scissor[0] + run.scissor[2]; x++) {
                    NSUInteger pixel = (height - 1 - y) * width + x;
                    if (mask[pixel] > 0.05f) {
                        memcpy(parent + pixel * 3, child + pixel * 3, 3 * sizeof(float));
                    }
                }
            }
            free(mask);
            free(child);
            maskBuffer[level] = NULL;
            childBuffer[level] = NULL;
            current = parent;
            continue;
        }
        TextureData *texture = run.image != NULL ? DataOfImage(run.image) : DataOfTexture(run.texture);
        for (NSUInteger t = run.first; t < run.first + run.count; t += 3) {
            RevenantSKVertex *a = &list->vertices[t], *b = &list->vertices[t + 1], *c = &list->vertices[t + 2];
            float minX = fminf(a->x, fminf(b->x, c->x)), maxX = fmaxf(a->x, fmaxf(b->x, c->x));
            float minY = fminf(a->y, fminf(b->y, c->y)), maxY = fmaxf(a->y, fmaxf(b->y, c->y));
            float det = (b->x - a->x) * (c->y - a->y) - (c->x - a->x) * (b->y - a->y);
            if (fabsf(det) < 1e-9f) continue;
            for (int py = (int)floorf(minY); py <= (int)ceilf(maxY); py++) {
                for (int px = (int)floorf(minX); px <= (int)ceilf(maxX); px++) {
                    if (px < 0 || py < 0 || px >= (int)width || py >= (int)height) continue;
                    float x = px + 0.5f + 0.0013f, y = py + 0.5f + 0.0002f;
                    float wb = ((x - a->x) * (c->y - a->y) - (c->x - a->x) * (y - a->y)) / det;
                    float wc = ((b->x - a->x) * (y - a->y) - (x - a->x) * (b->y - a->y)) / det;
                    float wa = 1 - wb - wc;
                    if (wa < 0 || wb < 0 || wc < 0) continue;
                    float u = wa * a->u + wb * b->u + wc * c->u;
                    float v = wa * a->v + wb * b->v + wc * c->v;
                    float vc[4];
                    vc[0] = wa * a->r / 255.0f + wb * b->r / 255.0f + wc * c->r / 255.0f;
                    vc[1] = wa * a->g / 255.0f + wb * b->g / 255.0f + wc * c->g / 255.0f;
                    vc[2] = wa * a->b / 255.0f + wb * b->b / 255.0f + wc * c->b / 255.0f;
                    vc[3] = wa * a->a / 255.0f + wb * b->a / 255.0f + wc * c->a / 255.0f;
                    float tex[4];
                    Sample(texture, u, v, tex);
                    float src[4];
                    for (int k = 0; k < 4; k++) src[k] = tex[k] * vc[k];
                    NSUInteger pixel = (height - 1 - py) * width + px;
                    if (run.kind == RevenantSKRunMask) {
                        float *m = maskBuffer[level] + pixel;
                        *m = src[3] + *m * (1 - src[3]);
                        continue;
                    }
                    Blend(run.blendMode, src, src[3], current + pixel * 3);
                }
            }
        }
    }
}

static void Compare(const char *label, NSData *reference, float *ours, NSUInteger width, NSUInteger height)
{
    const unsigned char *ref = reference.bytes;
    double sum = 0;
    int maxDiff = 0, over2 = 0;
    NSUInteger count = width * height, worst = 0;
    for (NSUInteger i = 0; i < count; i++) {
        for (int c = 0; c < 3; c++) {
            int r = ref[i * 4 + c];
            int o = (int)lrintf(fminf(fmaxf(ours[i * 3 + c], 0), 1) * 255);
            int d = abs(r - o);
            sum += d;
            if (d > maxDiff) { maxDiff = d; worst = i; }
            if (d > 2) over2++;
        }
    }
    printf("RENDER %s max %d mean %.3f over2 %d of %lu\n", label, maxDiff, sum / (count * 3), over2, (unsigned long)(count * 3));
    if (getenv("REVENANT_RENDER_ASCII") != NULL && strstr(label, getenv("REVENANT_RENDER_ASCII")) != NULL) {
        for (NSUInteger row = 0; row < height; row += 4) {
            for (NSUInteger col = 0; col < width; col += 2) {
                NSUInteger i = row * width + col;
                int r = ref[i * 4];
                printf("%c", r > 128 ? '#' : (r > 0 ? '+' : '.'));
            }
            printf("   ");
            for (NSUInteger col = 0; col < width; col += 2) {
                NSUInteger i = row * width + col;
                float o = ours[i * 3];
                printf("%c", o > 0.5f ? '#' : (o > 0.0f ? '+' : '.'));
            }
            printf("\n");
        }
    }
    if (getenv("REVENANT_RENDER_DETAIL") != NULL && maxDiff > 2) {
        NSUInteger x = worst % width, row = worst / width;
        printf("  worst at image (%lu,%lu) reference %d %d %d ours %.0f %.0f %.0f\n", (unsigned long)x, (unsigned long)row,
               ref[worst * 4], ref[worst * 4 + 1], ref[worst * 4 + 2], ours[worst * 3] * 255, ours[worst * 3 + 1] * 255, ours[worst * 3 + 2] * 255);
    }
}

typedef void (^Setup)(SKScene *scene);

static SKScene *BuildScene(CGSize sceneSize, SKSceneScaleMode mode, CGPoint anchor, Setup setup)
{
    SKScene *scene = [SKScene sceneWithSize:sceneSize];
    scene.scaleMode = mode;
    scene.anchorPoint = anchor;
    scene.backgroundColor = [NSColor blackColor];
    setup(scene);
    return scene;
}

static void RunPair(const char *label, CGSize sceneSize, CGSize size, SKSceneScaleMode mode, CGPoint anchor, Setup referenceSetup, Setup backportSetup)
{
    NSUInteger width = (NSUInteger)size.width, height = (NSUInteger)size.height;
    NSData *expected = Reference(BuildScene(sceneSize, mode, anchor, referenceSetup), width, height);
    SKScene *scene = BuildScene(sceneSize, mode, anchor, backportSetup);
    RevenantSKDrawList list = {0};
    BOOL tiled = getenv("REVENANT_RENDER_NOTILE") == NULL;
    RevenantSKDrawListBuild(&list, scene, CGSizeMake(width, height), tiled ? gTextureLimit : NSUIntegerMax);
    NSUInteger uploads = 0, oversize = 0;
    for (NSUInteger r = 0; r < list.runCount; r++) {
        CGImageRef image = list.runs[r].image != NULL ? list.runs[r].image : RevenantSKTextureImage(list.runs[r].texture);
        if (image == NULL) {
            continue;
        }
        size_t imageWidth = CGImageGetWidth(image), imageHeight = CGImageGetHeight(image);
        RevenantSKTile tile = tiled ? RevenantSKTileFor(imageWidth, imageHeight, gTextureLimit, list.runs[r].tile)
                                    : (RevenantSKTile){0, imageWidth, 0, imageHeight, 0, imageWidth, 0, imageHeight};
        uploads++;
        if (tile.extentX1 - tile.extentX0 > gTextureLimit || tile.extentY1 - tile.extentY0 > gTextureLimit) {
            oversize++;
        }
    }
    printf("UPLOAD %s runs %lu oversize %lu\n", label, (unsigned long)uploads, (unsigned long)oversize);
    if (getenv("REVENANT_RENDER_DUMP") != NULL) {
        for (NSUInteger r = 0; r < list.runCount; r++) {
            printf("  run %lu first %lu count %lu tex %p blend %ld\n", (unsigned long)r, (unsigned long)list.runs[r].first, (unsigned long)list.runs[r].count, (__bridge void *)list.runs[r].texture, (long)list.runs[r].blendMode);
        }
        for (NSUInteger v = 0; v < list.vertexCount && v < 12; v++) {
            RevenantSKVertex vx = list.vertices[v];
            printf("  v%lu %.1f %.1f uv %.2f %.2f col %d %d %d %d\n", (unsigned long)v, vx.x, vx.y, vx.u, vx.v, vx.r, vx.g, vx.b, vx.a);
        }
    }
    float *target = calloc(width * height * 3, sizeof(float));
    Rasterise(&list, target, width, height);
    Compare(label, expected, target, width, height);
    if (strstr(label, "parent of alpha") != NULL) {
        NSUInteger centre = (height / 2) * width + width / 2;
        printf("PROBE %s: framework %d, backport %.0f\n", label, expected.bytes ? ((const unsigned char *)expected.bytes)[centre * 4] : -1, target[centre * 3] * 255);
    }
    free(target);
    RevenantSKDrawListFree(&list);
}

static void RunScene(const char *label, CGSize sceneSize, CGSize size, SKSceneScaleMode mode, CGPoint anchor, Setup setup)
{
    RunPair(label, sceneSize, size, mode, anchor, setup, setup);
}

static void Run(const char *label, CGSize size, SKSceneScaleMode mode, CGPoint anchor, Setup setup)
{
    RunScene(label, size, size, mode, anchor, setup);
}

static SKCameraNode *CameraSetup(SKScene *scene, CGPoint position, CGFloat xScale, CGFloat yScale, CGFloat rotation, BOOL inTree)
{
    SKCameraNode *camera = [SKCameraNode node];
    camera.position = position;
    camera.xScale = xScale;
    camera.yScale = yScale;
    camera.zRotation = rotation;
    scene.camera = camera;
    if (inTree) {
        [scene addChild:camera];
    }
    return camera;
}

static SKCropNode *CropWith(SKNode *mask)
{
    SKCropNode *crop = [SKCropNode node];
    crop.maskNode = mask;
    return crop;
}

static SKTexture *RampTexture(NSUInteger width)
{
    unsigned char *pixels = malloc(width * 4);
    for (NSUInteger i = 0; i < width; i++) {
        pixels[i * 4] = 255;
        pixels[i * 4 + 1] = 255;
        pixels[i * 4 + 2] = 255;
        pixels[i * 4 + 3] = (unsigned char)((i * 255) / (width - 1));
    }
    SKTexture *texture = MakeTexture(width, 1, pixels);
    free(pixels);
    return texture;
}

static SKSpriteNode *Box(NSColor *colour, CGFloat size, CGFloat x, CGFloat y, CGFloat z)
{
    SKSpriteNode *node = [SKSpriteNode spriteNodeWithColor:colour size:CGSizeMake(size, size)];
    node.anchorPoint = CGPointMake(0, 0);
    node.position = CGPointMake(x, y);
    node.zPosition = z;
    return node;
}

int main(void)
{
    @autoreleasepool {
        gImages = [NSMutableDictionary dictionary];
        CGPoint origin = CGPointMake(0, 0);
        CGSize square = CGSizeMake(100, 100);

        Run("z-order and sibling order", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            [s addChild:Box([NSColor blueColor], 40, 10, 10, 5)];
            [s addChild:Box([NSColor redColor], 40, 20, 20, 0)];
            [s addChild:Box([NSColor greenColor], 30, 40, 5, 0)];
            [s addChild:Box([NSColor yellowColor], 30, 42, 42, 0)];
        });

        Run("parent z and child z", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.zPosition = 10;
            [s addChild:parent];
            SKSpriteNode *child = Box([NSColor yellowColor], 40, 20, 20, 0);
            [parent addChild:child];
            [s addChild:Box([NSColor magentaColor], 40, 10, 10, 5)];
            SKNode *low = [SKNode node];
            low.zPosition = -10;
            [s addChild:low];
            [low addChild:Box([NSColor cyanColor], 30, 50, 5, 20)];
            [s addChild:Box([NSColor whiteColor], 30, 60, 30, 0)];
        });

        Run("alpha through the tree", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.alpha = 0.5;
            [s addChild:parent];
            SKSpriteNode *child = Box([NSColor whiteColor], 40, 10, 10, 0);
            child.alpha = 0.5;
            [parent addChild:child];
            [s addChild:Box([NSColor blueColor], 30, 50, 50, 0)];
        });

        Run("hidden subtree", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *hidden = [SKNode node];
            hidden.hidden = YES;
            [s addChild:hidden];
            [hidden addChild:Box([NSColor redColor], 40, 10, 10, 0)];
            [s addChild:Box([NSColor greenColor], 20, 60, 60, 0)];
        });

        SKBlendMode modes[] = {SKBlendModeAlpha, SKBlendModeAdd, SKBlendModeSubtract, SKBlendModeMultiply, SKBlendModeMultiplyX2, SKBlendModeScreen, SKBlendModeReplace, SKBlendModeMultiplyAlpha};
        const char *names[] = {"alpha", "add", "subtract", "multiply", "multiplyX2", "screen", "replace", "multiplyAlpha"};
        for (int m = 0; m < 8; m++) {
            char label[64];
            snprintf(label, sizeof(label), "blend %s", names[m]);
            SKBlendMode mode = modes[m];
            Run(label, square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
                [s addChild:Box([NSColor colorWithDeviceRed:0.3 green:0.5 blue:0.7 alpha:1], 60, 5, 5, 0)];
                SKSpriteNode *over = Box([NSColor colorWithDeviceRed:0.9 green:0.2 blue:0.4 alpha:0.6], 60, 30, 30, 1);
                over.blendMode = mode;
                [s addChild:over];
            });
        }

        RunScene("fill scale 3:1 view", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeFill, origin, ^(SKScene *s) {
            [s addChild:Box([NSColor redColor], 10, 0, 0, 0)];
            [s addChild:Box([NSColor greenColor], 10, 40, 30, 0)];
        });
        RunScene("aspect fill 3:1 view", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeAspectFill, origin, ^(SKScene *s) {
            [s addChild:Box([NSColor redColor], 10, 0, 0, 0)];
            [s addChild:Box([NSColor greenColor], 10, 40, 30, 0)];
        });
        RunScene("aspect fit 3:1 view", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeAspectFit, origin, ^(SKScene *s) {
            [s addChild:Box([NSColor redColor], 10, 0, 0, 0)];
            [s addChild:Box([NSColor greenColor], 10, 40, 30, 0)];
        });
        Run("scene anchor 0.5", square, SKSceneScaleModeFill, CGPointMake(0.5, 0.5), ^(SKScene *s) {
            [s addChild:Box([NSColor redColor], 20, 0, 0, 0)];
        });

        Run("rotation and scale", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = Box([NSColor whiteColor], 30, 35, 35, 0);
            n.zRotation = M_PI / 6;
            n.xScale = 1.5;
            n.yScale = 0.5;
            [s addChild:n];
            SKNode *group = [SKNode node];
            group.position = CGPointMake(10, 10);
            group.zRotation = M_PI / 2;
            [s addChild:group];
            SKSpriteNode *child = Box([NSColor redColor], 10, 0, 0, 0);
            child.anchorPoint = CGPointMake(0.5, 0.5);
            [group addChild:child];
        });

        Run("sprite anchor 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = Box([NSColor redColor], 20, 50, 50, 0);
            n.anchorPoint = CGPointMake(0.5, 0.5);
            [s addChild:n];
        });

        unsigned char checker[3 * 3 * 4];
        for (int i = 0; i < 9; i++) {
            checker[i * 4] = (i * 37) & 255;
            checker[i * 4 + 1] = (i * 91) & 255;
            checker[i * 4 + 2] = (i * 53 + 7) & 255;
            checker[i * 4 + 3] = 255;
        }
        SKTexture *plain = MakeTexture(3, 3, checker);
        Run("textured 3x3, no centerRect", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:plain size:CGSizeMake(60, 60)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(10, 10);
            [s addChild:n];
        });
        Run("texture colour blend 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:plain size:CGSizeMake(60, 60)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(10, 10);
            n.color = [NSColor redColor];
            n.colorBlendFactor = 0.5;
            [s addChild:n];
        });
        unsigned char ramp[9 * 9 * 4];
        for (int y = 0; y < 9; y++) for (int x = 0; x < 9; x++) {
            unsigned char *q = ramp + (y * 9 + x) * 4;
            q[0] = (unsigned char)(x * 255 / 8); q[1] = (unsigned char)(y * 255 / 8); q[2] = 0; q[3] = 255;
        }
        SKTexture *rampTexture = MakeTexture(9, 9, ramp);
        Run("centerRect 9x9 ramp 1/4 inset", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:rampTexture size:CGSizeMake(80, 80)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(10, 10);
            n.centerRect = CGRectMake(0.25, 0.25, 0.5, 0.5);
            [s addChild:n];
        });
        Run("centerRect 9x9 ramp, xScale 2", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:rampTexture size:CGSizeMake(40, 80)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(10, 10);
            n.xScale = 2;
            n.centerRect = CGRectMake(0.25, 0.25, 0.5, 0.5);
            [s addChild:n];
        });
        CGFloat scales[][2] = {{0.5, 1}, {3, 1}, {1, 2}, {2, 0.5}, {0.75, 1.5}};
        const char *scaleNames[] = {"xScale 0.5", "xScale 3", "yScale 2", "xScale 2 yScale 0.5", "xScale .75 yScale 1.5"};
        for (int k = 0; k < 5; k++) {
            char label[80];
            snprintf(label, sizeof(label), "centerRect 9x9 ramp, %s", scaleNames[k]);
            CGFloat sx = scales[k][0], sy = scales[k][1];
            Run(label, square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
                SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:rampTexture size:CGSizeMake(40, 40)];
                n.anchorPoint = CGPointMake(0, 0);
                n.position = CGPointMake(10, 10);
                n.xScale = sx;
                n.yScale = sy;
                n.centerRect = CGRectMake(0.25, 0.25, 0.5, 0.5);
                [s addChild:n];
            });
        }
        Run("centerRect 9x9 ramp, rotation 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:rampTexture size:CGSizeMake(40, 40)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(30, 30);
            n.zRotation = 0.5;
            n.centerRect = CGRectMake(0.25, 0.25, 0.5, 0.5);
            [s addChild:n];
        });
        Run("centerRect 9x9 ramp, parent scale 2", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.xScale = 2;
            parent.yScale = 2;
            parent.position = CGPointMake(10, 10);
            [s addChild:parent];
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:rampTexture size:CGSizeMake(40, 40)];
            n.anchorPoint = CGPointMake(0, 0);
            n.centerRect = CGRectMake(0.25, 0.25, 0.5, 0.5);
            [parent addChild:n];
        });
        CGSize large = CGSizeMake(200, 200);
        RunScene("label default", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *label = [SKLabelNode labelNodeWithText:@"Hg"];
            label.position = CGPointMake(100, 100);
            [s addChild:label];
        });
        SKLabelHorizontalAlignmentMode horizontals[] = {SKLabelHorizontalAlignmentModeCenter, SKLabelHorizontalAlignmentModeLeft, SKLabelHorizontalAlignmentModeRight};
        SKLabelVerticalAlignmentMode verticals[] = {SKLabelVerticalAlignmentModeBaseline, SKLabelVerticalAlignmentModeCenter, SKLabelVerticalAlignmentModeTop, SKLabelVerticalAlignmentModeBottom};
        const char *hnames[] = {"center", "left", "right"};
        const char *vnames[] = {"baseline", "center", "top", "bottom"};
        for (int i = 0; i < 3; i++) {
            for (int j = 0; j < 4; j++) {
                char label[96];
                snprintf(label, sizeof(label), "label helvetica 40 h %s v %s", hnames[i], vnames[j]);
                SKLabelHorizontalAlignmentMode h = horizontals[i];
                SKLabelVerticalAlignmentMode v = verticals[j];
                RunScene(label, large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
                    SKLabelNode *node = [SKLabelNode labelNodeWithText:@"Hg"];
                    node.fontName = @"Helvetica";
                    node.fontSize = 40;
                    node.fontColor = [NSColor whiteColor];
                    node.horizontalAlignmentMode = h;
                    node.verticalAlignmentMode = v;
                    node.position = CGPointMake(100, 100);
                    [s addChild:node];
                });
            }
        }
        RunScene("label alpha half", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *node = [SKLabelNode labelNodeWithText:@"Hg"];
            node.fontName = @"Helvetica";
            node.fontSize = 40;
            node.fontColor = [NSColor colorWithDeviceRed:1 green:0.5 blue:0 alpha:1];
            node.alpha = 0.5;
            node.position = CGPointMake(100, 100);
            [s addChild:node];
        });
        RunScene("shape fill and stroke", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CGPathRef path = CGPathCreateWithRect(CGRectMake(50, 50, 60, 60), NULL);
            SKShapeNode *node = [SKShapeNode shapeNodeWithPath:path];
            CGPathRelease(path);
            node.fillColor = [NSColor redColor];
            node.strokeColor = [NSColor whiteColor];
            node.lineWidth = 4;
            [s addChild:node];
        });
        RunScene("shape glow 10", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CGPathRef path = CGPathCreateWithRect(CGRectMake(50, 50, 60, 60), NULL);
            SKShapeNode *node = [SKShapeNode shapeNodeWithPath:path];
            CGPathRelease(path);
            node.fillColor = [NSColor blackColor];
            node.strokeColor = [NSColor whiteColor];
            node.lineWidth = 4;
            node.glowWidth = 10;
            [s addChild:node];
        });
        RunScene("shape default colours, circle", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CGPathRef path = CGPathCreateWithEllipseInRect(CGRectMake(40, 40, 120, 80), NULL);
            SKShapeNode *node = [SKShapeNode shapeNodeWithPath:path];
            CGPathRelease(path);
            [s addChild:node];
        });
        CGSize retina = CGSizeMake(400, 400);
        RunScene("label helvetica 40 at 2x view", large, retina, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *node = [SKLabelNode labelNodeWithText:@"Hg"];
            node.fontName = @"Helvetica";
            node.fontSize = 40;
            node.fontColor = [NSColor whiteColor];
            node.position = CGPointMake(100, 100);
            [s addChild:node];
        });
        RunScene("shape glow 10 at 2x view", large, retina, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CGPathRef path = CGPathCreateWithRect(CGRectMake(50, 50, 60, 60), NULL);
            SKShapeNode *node = [SKShapeNode shapeNodeWithPath:path];
            CGPathRelease(path);
            node.fillColor = [NSColor blackColor];
            node.strokeColor = [NSColor whiteColor];
            node.lineWidth = 4;
            node.glowWidth = 10;
            [s addChild:node];
        });
        RunScene("label helvetica 40 scaled 1.5 by 0.75", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *node = [SKLabelNode labelNodeWithText:@"Hg"];
            node.fontName = @"Helvetica";
            node.fontSize = 40;
            node.fontColor = [NSColor whiteColor];
            node.xScale = 1.5;
            node.yScale = 0.75;
            node.position = CGPointMake(100, 100);
            [s addChild:node];
        });
        RunScene("label helvetica 40 scaled 0.3", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *node = [SKLabelNode labelNodeWithText:@"Hg"];
            node.fontName = @"Helvetica";
            node.fontSize = 40;
            node.fontColor = [NSColor whiteColor];
            [node setScale:0.3];
            node.position = CGPointMake(100, 100);
            [s addChild:node];
        });
        NSUInteger tw = 40, th = 30;
        unsigned char *pattern = malloc(tw * th * 4);
        for (NSUInteger i = 0; i < tw * th; i++) {
            pattern[i * 4] = (unsigned char)(i * 7);
            pattern[i * 4 + 1] = (unsigned char)(i * 13 + 40);
            pattern[i * 4 + 2] = (unsigned char)(255 - i * 3);
            pattern[i * 4 + 3] = 255;
        }
        SKTexture *big = MakeTexture(tw, th, pattern);
        free(pattern);
        Run("texture 40x30 over the GL limit", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:big size:CGSizeMake(83.7, 61.3)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(5.3, 5.7);
            [s addChild:n];
        });
        Run("atlas sub-texture over the GL limit", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKTexture *part = MakeSubtexture(big, CGRectMake(0.25, 0.2, 0.6, 0.7));
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:part size:CGSizeMake(67.1, 47.9)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(15.3, 20.7);
            [s addChild:n];
        });
        Run("camera moved, scale 1", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(30, 60), 1, 1, 0, YES);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 30, 60, 60, 1)];
            [s addChild:Box([NSColor greenColor], 20, 80, 10, 0)];
        });
        Run("camera zoom 2 and 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(50, 50), 2, 2, 0, YES);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 30, 60, 60, 1)];
            [s addChild:Box([NSColor greenColor], 20, 40, 40, 0)];
        });
        Run("camera zoom 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(40, 45), 0.5, 0.5, 0, YES);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 20, 60, 60, 1)];
        });
        Run("camera rotated 45 degrees", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(50, 50), 1, 1, M_PI / 4, YES);
            [s addChild:Box([NSColor blueColor], 30, 35, 35, 0)];
            [s addChild:Box([NSColor redColor], 20, 10, 50, 1)];
            [s addChild:Box([NSColor greenColor], 20, 70, 70, 0)];
        });
        Run("camera quarter turn, xScale 2, yScale 1", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(50, 50), 2, 1, M_PI / 2, YES);
            [s addChild:Box([NSColor blueColor], 20, 40, 40, 0)];
            [s addChild:Box([NSColor redColor], 20, 10, 60, 1)];
        });
        Run("camera child is a HUD", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCameraNode *camera = CameraSetup(s, CGPointMake(60, 40), 1.5, 1.5, 0.2, YES);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [camera addChild:Box([NSColor yellowColor], 12, -40, -30, 2)];
            [camera addChild:Box([NSColor whiteColor], 8, 10, 10, 3)];
        });
        Run("camera anchor 0.5, camera at origin", square, SKSceneScaleModeFill, CGPointMake(0.5, 0.5), ^(SKScene *s) {
            CameraSetup(s, CGPointZero, 1, 1, 0, YES);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 20, 60, 60, 1)];
        });
        RunScene("camera aspect fill 3:1 view", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeAspectFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(30, 20), 1.5, 1.5, 0, YES);
            [s addChild:Box([NSColor blueColor], 20, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 10, 60, 30, 1)];
        });
        RunScene("camera aspect fit 3:1 view", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeAspectFit, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(30, 20), 1, 1, 0.3, YES);
            [s addChild:Box([NSColor blueColor], 20, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 10, 60, 30, 1)];
        });
        RunScene("camera fill 3:1 view, centred", CGSizeMake(100, 50), CGSizeMake(300, 100), SKSceneScaleModeFill, CGPointMake(0.5, 0.5), ^(SKScene *s) {
            CameraSetup(s, CGPointMake(50, 25), 1, 1, 0, YES);
            [s addChild:Box([NSColor blueColor], 20, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 10, 60, 30, 1)];
        });
        Run("camera not in the tree is ignored", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(60, 60), 2, 2, 0, NO);
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
        });
        Run("camera under a moved parent", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *rig = [SKNode node];
            rig.position = CGPointMake(20, 10);
            rig.zRotation = 0.4;
            [s addChild:rig];
            SKCameraNode *camera = CameraSetup(s, CGPointMake(30, 30), 1.25, 1.25, 0.1, NO);
            [rig addChild:camera];
            [s addChild:Box([NSColor blueColor], 30, 10, 10, 0)];
            [s addChild:Box([NSColor redColor], 20, 60, 60, 1)];
        });
        RunPair("negative control crop drawn without its mask", square, square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        }, ^(SKScene *s) {
            SKCropNode *c = [SKCropNode node];
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop under a parent of alpha 0.5", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.alpha = 0.5;
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            [c addChild:Box([NSColor whiteColor], 100, 0, 0, 0)];
            [parent addChild:c];
            [s addChild:parent];
        });
        Run("crop under a parent of alpha 0.05", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.alpha = 0.05;
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            [c addChild:Box([NSColor whiteColor], 100, 0, 0, 0)];
            [parent addChild:c];
            [s addChild:parent];
        });
        Run("crop opaque mask", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop nil mask draws children", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = [SKCropNode node];
            [c addChild:Box([NSColor redColor], 40, 30, 30, 0)];
            [s addChild:c];
        });
        Run("crop mask alpha 0.04 hides", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor colorWithWhite:1 alpha:0.04] , 50, 25, 25, 0));
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop mask alpha 0.06 shows", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor colorWithWhite:1 alpha:0.06] , 50, 25, 25, 0));
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop texture ramp mask", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKTexture *ramp = RampTexture(100);
            SKSpriteNode *m = [SKSpriteNode spriteNodeWithTexture:ramp size:CGSizeMake(100, 60)];
            m.anchorPoint = CGPointMake(0, 0);
            m.position = CGPointMake(0, 20);
            SKCropNode *c = CropWith(m);
            [c addChild:Box([NSColor blueColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop nested", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *outer = CropWith(Box([NSColor whiteColor], 60, 20, 20, 0));
            SKCropNode *inner = CropWith(Box([NSColor whiteColor], 60, 40, 40, 0));
            [inner addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [outer addChild:inner];
            [s addChild:outer];
        });
        Run("crop mask with two sprites", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *mask = [SKNode node];
            mask.position = CGPointMake(25, 25);
            [mask addChild:Box([NSColor whiteColor], 20, 0, 0, 0)];
            [mask addChild:Box([NSColor whiteColor], 20, 30, 30, 0)];
            SKCropNode *c = CropWith(mask);
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        RunScene("crop label mask", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKLabelNode *label = [SKLabelNode labelNodeWithText:@"Hg"];
            label.fontName = @"Helvetica-Bold";
            label.fontSize = 120;
            label.position = CGPointMake(30, 80);
            label.fontColor = [NSColor whiteColor];
            SKCropNode *c = CropWith(label);
            [c addChild:Box([NSColor redColor], 400, 0, 0, 0)];
            [s addChild:c];
        });
        RunScene("crop shape mask", large, large, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CGPathRef path = CGPathCreateWithEllipseInRect(CGRectMake(60, 60, 200, 200), NULL);
            SKShapeNode *shape = [SKShapeNode shapeNodeWithPath:path];
            CGPathRelease(path);
            shape.fillColor = [NSColor whiteColor];
            shape.strokeColor = [NSColor clearColor];
            SKCropNode *c = CropWith(shape);
            [c addChild:Box([NSColor redColor], 400, 0, 0, 0)];
            [s addChild:c];
        });
        Run("crop hidden and transparent masks", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *hidden = Box([NSColor whiteColor], 30, 0, 0, 0);
            hidden.hidden = YES;
            SKCropNode *c = CropWith(hidden);
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
            SKSpriteNode *clear = Box([NSColor whiteColor], 30, 60, 60, 0);
            clear.alpha = 0;
            SKCropNode *d = CropWith(clear);
            [d addChild:Box([NSColor blueColor], 100, 0, 0, 0)];
            [s addChild:d];
        });
        Run("crop z unit below a sibling", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            c.zPosition = 0;
            [c addChild:Box([NSColor redColor], 100, 0, 0, 3)];
            [s addChild:c];
            [s addChild:Box([NSColor blueColor], 60, 20, 20, 1)];
        });
        Run("crop child alpha and parent alpha", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKNode *parent = [SKNode node];
            parent.alpha = 0.5;
            [s addChild:parent];
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            c.alpha = 0.3;
            SKSpriteNode *child = Box([NSColor redColor], 100, 0, 0, 0);
            child.alpha = 0.8;
            [c addChild:child];
            [parent addChild:c];
        });
        Run("crop rotated and moved", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 40, 0, 0, 0));
            c.position = CGPointMake(50, 40);
            c.zRotation = 0.5;
            [c addChild:Box([NSColor redColor], 100, -50, -40, 0)];
            [s addChild:c];
        });
        Run("crop under camera", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            CameraSetup(s, CGPointMake(40, 40), 1.5, 1.5, 0.2, YES);
            SKCropNode *c = CropWith(Box([NSColor whiteColor], 50, 25, 25, 0));
            [c addChild:Box([NSColor redColor], 100, 0, 0, 0)];
            [s addChild:c];
        });
        Run("centerRect 1/3 inset", square, SKSceneScaleModeFill, origin, ^(SKScene *s) {
            SKSpriteNode *n = [SKSpriteNode spriteNodeWithTexture:plain size:CGSizeMake(60, 60)];
            n.anchorPoint = CGPointMake(0, 0);
            n.position = CGPointMake(10, 10);
            n.centerRect = CGRectMake(1.0 / 3, 1.0 / 3, 1.0 / 3, 1.0 / 3);
            [s addChild:n];
        });
    }
    return 0;
}
