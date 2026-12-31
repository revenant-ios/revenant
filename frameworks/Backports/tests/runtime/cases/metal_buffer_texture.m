#import "../app/revenant_check.h"
#import <Metal/Metal.h>

static const NSUInteger revenant_columns = 4, revenant_rows = 3, revenant_row_bytes = 32, revenant_start = 16;

static void revenant_pass(id<MTLCommandBuffer> commands, id<MTLTexture> texture, MTLLoadAction load)
{
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = texture;
    pass.colorAttachments[0].loadAction = load;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(1, 0, 0, 1);
    [[commands renderCommandEncoderWithDescriptor:pass] endEncoding];
}

static BOOL revenant_holds(const uint8_t *bytes, const uint8_t pixel[4], uint8_t padding)
{
    for (NSUInteger index = 0; index < revenant_start + revenant_rows * revenant_row_bytes; index++) {
        NSUInteger column = (index - revenant_start) % revenant_row_bytes;
        BOOL inside = index >= revenant_start && column < revenant_columns * 4;
        if (bytes[index] != (inside ? pixel[column % 4] : padding))
            return NO;
    }
    return YES;
}

static NSString *revenant_text(const uint8_t *bytes)
{
    return [[NSData dataWithBytes:bytes length:revenant_start + revenant_row_bytes] description];
}

REVENANT_CASE(metal_buffer_texture)
{
    BOOL flip = (BOOL)negative;
    static const uint8_t red[4] = {255, 0, 0, 255}, written[4] = {10, 20, 30, 40}, replaced[4] = {50, 60, 70, 80};
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    if (!device) {
        revenant_expect_true(@"the device draws with Metal", NO, @"no device");
        return;
    }
    id<MTLCommandQueue> queue = [device newCommandQueue];
    NSUInteger length = revenant_start + revenant_rows * revenant_row_bytes;
    id<MTLBuffer> buffer = [device newBufferWithLength:length options:MTLResourceStorageModeShared];
    id<MTLBuffer> copy = [device newBufferWithLength:length options:MTLResourceStorageModeShared];
    uint8_t *bytes = buffer.contents;
    memset(bytes, 7, length);
    MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                          width:revenant_columns height:revenant_rows mipmapped:NO];
    descriptor.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    id<MTLTexture> texture = [buffer newTextureWithDescriptor:descriptor offset:revenant_start bytesPerRow:revenant_row_bytes];
    revenant_expect_true(@"a texture is made on a buffer and names it",
                         (texture && texture.buffer == buffer && texture.bufferOffset == revenant_start && texture.bufferBytesPerRow == revenant_row_bytes) != flip,
                         [texture description]);
    if (!texture)
        return;

    id<MTLCommandBuffer> commands = [queue commandBuffer];
    revenant_pass(commands, texture, MTLLoadActionClear);
    id<MTLBlitCommandEncoder> blit = [commands blitCommandEncoder];
    [blit copyFromBuffer:buffer sourceOffset:0 toBuffer:copy destinationOffset:0 size:length];
    [blit endEncoding];
    [commands commit];
    [commands waitUntilCompleted];
    revenant_expect_true(@"what is drawn into the texture is in the buffer, and the bytes between its rows are left alone",
                         revenant_holds(bytes, red, 7) != flip, revenant_text(bytes));
    revenant_expect_true(@"a later encoder of the same command buffer reads it from the buffer",
                         revenant_holds(copy.contents, red, 7) != flip, revenant_text(copy.contents));

    for (NSUInteger row = 0; row < revenant_rows; row++)
        for (NSUInteger column = 0; column < revenant_columns; column++)
            memcpy(bytes + revenant_start + row * revenant_row_bytes + column * 4, written, 4);
    commands = [queue commandBuffer];
    revenant_pass(commands, texture, MTLLoadActionLoad);
    [commands commit];
    [commands waitUntilCompleted];
    revenant_expect_true(@"a pass that loads the texture sees what the CPU wrote into the buffer",
                         revenant_holds(bytes, written, 7) != flip, revenant_text(bytes));

    uint8_t region[4 * 4 * 3];
    for (NSUInteger index = 0; index < sizeof region; index++)
        region[index] = replaced[index % 4];
    [texture replaceRegion:MTLRegionMake2D(0, 0, revenant_columns, revenant_rows) mipmapLevel:0 withBytes:region bytesPerRow:revenant_columns * 4];
    revenant_expect_true(@"replaceRegion writes into the buffer", revenant_holds(bytes, replaced, 7) != flip, revenant_text(bytes));
    memset(region, 0, sizeof region);
    bytes[revenant_start] = 51;
    [texture getBytes:region bytesPerRow:revenant_columns * 4 fromRegion:MTLRegionMake2D(0, 0, revenant_columns, revenant_rows) mipmapLevel:0];
    revenant_expect_true(@"getBytes reads the buffer", (region[0] == 51 && region[1] == 60 && region[47] == 80) != flip,
                         [[NSData dataWithBytes:region length:sizeof region] description]);

    revenant_expect_true(@"a texture that does not fit the buffer is refused",
                         ([buffer newTextureWithDescriptor:descriptor offset:revenant_start + revenant_row_bytes bytesPerRow:revenant_row_bytes] == nil) != flip, nil);
}
