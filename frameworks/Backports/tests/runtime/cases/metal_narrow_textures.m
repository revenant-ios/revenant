#import "../app/revenant_check.h"
#import <Metal/Metal.h>

static id<MTLTexture> revenant_texture(id<MTLDevice> device, MTLPixelFormat format, NSUInteger width, NSUInteger height, BOOL mipmapped)
{
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:width height:height mipmapped:mipmapped];
    descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    return [device newTextureWithDescriptor:descriptor];
}

static NSMutableData *revenant_pattern(NSUInteger length, NSUInteger seed)
{
    NSMutableData *data = [NSMutableData dataWithLength:length];
    uint8_t *bytes = data.mutableBytes;
    for (NSUInteger index = 0; index < length; index++)
        bytes[index] = (uint8_t)(index * 7 + index / 251 + seed);
    return data;
}

static NSData *revenant_pixels(id<MTLTexture> texture, NSUInteger texel, NSUInteger width, NSUInteger height, NSUInteger level)
{
    NSMutableData *data = [NSMutableData dataWithLength:width * height * texel];
    [texture getBytes:data.mutableBytes bytesPerRow:width * texel fromRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:level];
    return data;
}

static void revenant_pass(id<MTLCommandQueue> queue, id<MTLTexture> texture, MTLLoadAction load)
{
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = texture;
    pass.colorAttachments[0].loadAction = load;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(1, 0, 1, 1);
    id<MTLCommandBuffer> commands = [queue commandBuffer];
    [[commands renderCommandEncoderWithDescriptor:pass] endEncoding];
    [commands commit];
    [commands waitUntilCompleted];
}

REVENANT_CASE(metal_narrow_textures)
{
    BOOL flip = (BOOL)negative;
    static const struct { MTLPixelFormat format; NSUInteger texel; uint8_t clear[4]; const char *name; } formats[] = {
        {MTLPixelFormatRGBA8Unorm, 4, {255, 0, 255, 255}, "RGBA8"}, {MTLPixelFormatBGRA8Unorm, 4, {255, 0, 255, 255}, "BGRA8"},
        {MTLPixelFormatRG8Unorm, 2, {255, 0}, "RG8"}, {MTLPixelFormatR8Unorm, 1, {255}, "R8"}};
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) {
        revenant_expect_true(@"the device draws with Metal", NO, @"no device");
        return;
    }
    id<MTLCommandQueue> queue = [device newCommandQueue];
    for (NSUInteger index = 0; index < sizeof formats / sizeof *formats; index++) {
        NSUInteger texel = formats[index].texel;
        NSMutableArray *uploaded = [NSMutableArray array], *loaded = [NSMutableArray array], *cleared = [NSMutableArray array], *edited = [NSMutableArray array];
        for (NSUInteger width = 1; width <= 1024; width *= 2) {
            for (NSUInteger height = 1; height <= 1024; height *= 2) {
                if (width * height > 1 << 14)
                    continue;
                @autoreleasepool {
                    NSString *size = [NSString stringWithFormat:@"%lux%lu", (unsigned long)width, (unsigned long)height];
                    id<MTLTexture> texture = revenant_texture(device, formats[index].format, width, height, NO);
                    MTLRegion whole = MTLRegionMake2D(0, 0, width, height), corner = MTLRegionMake2D(width - 1, height - 1, 1, 1);
                    NSMutableData *pattern = revenant_pattern(width * height * texel, 3);
                    [texture replaceRegion:whole mipmapLevel:0 withBytes:pattern.bytes bytesPerRow:width * texel];
                    if (![revenant_pixels(texture, texel, width, height, 0) isEqualToData:pattern])
                        [uploaded addObject:size];
                    pattern = revenant_pattern(width * height * texel, 90);
                    [texture replaceRegion:whole mipmapLevel:0 withBytes:pattern.bytes bytesPerRow:width * texel];
                    revenant_pass(queue, texture, MTLLoadActionLoad);
                    if (![revenant_pixels(texture, texel, width, height, 0) isEqualToData:pattern])
                        [loaded addObject:size];
                    revenant_pass(queue, texture, MTLLoadActionClear);
                    for (NSUInteger at = 0; at < pattern.length; at++)
                        ((uint8_t *)pattern.mutableBytes)[at] = formats[index].clear[at % texel];
                    if (![revenant_pixels(texture, texel, width, height, 0) isEqualToData:pattern])
                        [cleared addObject:size];
                    static const uint8_t mark[4] = {11, 22, 33, 44};
                    revenant_pass(queue, texture, MTLLoadActionClear);
                    [texture replaceRegion:corner mipmapLevel:0 withBytes:mark bytesPerRow:texel];
                    [pattern replaceBytesInRange:NSMakeRange(pattern.length - texel, texel) withBytes:mark];
                    if (![revenant_pixels(texture, texel, width, height, 0) isEqualToData:pattern])
                        [edited addObject:size];
                }
            }
        }
        NSString *name = @(formats[index].name);
        revenant_expect_true([name stringByAppendingString:@": what is uploaded is read back"], (uploaded.count == 0) != flip, [uploaded componentsJoinedByString:@" "]);
        revenant_expect_true([name stringByAppendingString:@": a pass that loads keeps what was uploaded"], (loaded.count == 0) != flip, [loaded componentsJoinedByString:@" "]);
        revenant_expect_true([name stringByAppendingString:@": what a pass clears is read back"], (cleared.count == 0) != flip, [cleared componentsJoinedByString:@" "]);
        revenant_expect_true([name stringByAppendingString:@": an upload after a pass changes only its region"], (edited.count == 0) != flip, [edited componentsJoinedByString:@" "]);
    }
    id<MTLTexture> chain = revenant_texture(device, MTLPixelFormatRGBA8Unorm, 64, 32, YES);
    NSMutableArray *levels = [NSMutableArray array];
    for (NSUInteger level = 0; level < chain.mipmapLevelCount; level++) {
        NSUInteger width = MAX(1u, 64u >> level), height = MAX(1u, 32u >> level);
        [chain replaceRegion:MTLRegionMake2D(0, 0, width, height) mipmapLevel:level withBytes:revenant_pattern(width * height * 4, level * 31).bytes bytesPerRow:width * 4];
    }
    for (NSUInteger level = 0; level < chain.mipmapLevelCount; level++) {
        NSUInteger width = MAX(1u, 64u >> level), height = MAX(1u, 32u >> level);
        if (![revenant_pixels(chain, 4, width, height, level) isEqualToData:revenant_pattern(width * height * 4, level * 31)])
            [levels addObject:@(level)];
    }
    revenant_expect_true(@"every mipmap level of a 64x32 texture is read back", (levels.count == 0) != flip, [levels componentsJoinedByString:@" "]);
}
