# Metal linear texture alignment on iOS 6

`-[MTLDevice minimumLinearTextureAlignmentForPixelFormat:]` is the iOS 11 query for the alignment that `offset` and
`bytesPerRow` must have when a texture is made over a buffer. Swift sees it as `minimumLinearTextureAlignment(for:)`.
The device implements it in `frameworks/Backports/src/Metal/MTLDevice11.m`, and `frameworks/Backports/modules/revenant/apple/lowering/lowered-members.txt`
lists it as a protocol member of `MTLDevice`, so the lowered SDK carries no availability for it.

## What it returns

The size in bytes of one texel of the pixel format, from the device's own format table (`RevenantMetalTexelBytes` in
`frameworks/Backports/src/Metal/RevenantMetalTexture.m`, the table `getBytes` and `replaceRegion` use):

| Pixel format | Bytes |
| --- | --- |
| R8Unorm | 1 |
| RG8Unorm, R16Float | 2 |
| RGBA8Unorm, BGRA8Unorm, RG16Float, R32Float | 4 |
| RGBA16Float | 8 |
| RGBA32Float | 16 |

Every value is a power of two, which the usual round-up by a mask requires. A pixel format the device cannot make a texture of
(none, depth, stencil, compressed) raises `NSInvalidArgumentException`.

The alignment is the texel size because the textures of this device are OpenGL ES 2.0 textures, not linear memory. Rows go in
with `glTexSubImage2D` at `GL_UNPACK_ALIGNMENT` 1 and come out with `glReadPixels` at `GL_PACK_ALIGNMENT` 1, so a row may start
at any byte offset, and ES 2.0 has no query that reports a larger row alignment. For `bgra8Unorm` the alignment is 4, so
`alignUp(width * 4, 4)` is `width * 4`.

## Padded rows

`getBytes` and `replaceRegion` read and write padded rows (a `bytesPerRow` larger than the tight row) in the texture's own format, the
same as tight rows. A four-channel row is copied whole, and a padded row keeps the channel order of the texture (BGRA for `bgra8Unorm`).

The padded path is slower than the tight path on the device. ES 2.0 has no `GL_PACK_ROW_LENGTH`, so a padded readback goes through a scratch
buffer with one copy per row, and an upload makes one `glTexSubImage2D` call per row.

## The slice forms of `getBytes` and `replaceRegion`

`getBytes(_:bytesPerRow:bytesPerImage:from:mipmapLevel:slice:)` and
`replaceRegion(mipmapLevel:slice:withBytes:bytesPerRow:bytesPerImage:)` are implemented by `RevenantMetalTexture`. A texture of this
device is one 2D image, so the slice must be 0 and the region's depth 1; anything else is refused with a log line and touches no bytes.
`bytesPerImage` is not used: a 2D texture has one image per slice.

## A texture on a buffer

`-[MTLBuffer newTextureWithDescriptor:offset:bytesPerRow:]` gives a 2D texture of one level on the buffer's bytes. OpenGL ES 2.0
cannot use those bytes as texture storage, so the bytes stay the only truth and the ES texture is a picture of them. It is brought
up to date where Metal lets one side see the other's writes:

- An encoder that samples the texture or draws into it uploads the bytes first, once.
- What an encoder drew is read back into the bytes when the next encoder of the port begins, and at `commit`. The bytes between
  the rows are not touched.
- `replaceRegion`, `getBytes` and the blit encoder's copies work on the bytes themselves.

The upload and the readback each copy the whole texture, and the readback waits for the GPU. A program that draws into such a
texture every frame pays both.

A texture that does not fit the buffer, or whose offset or row size is not a multiple of the texel, is refused with a log line and
`nil`. So is one in a float format that is not for `MTLTextureUsageShaderRead` alone, because ES 2.0 cannot read those formats back.

## Not covered

- `getBytes` reads 8-bit channels only; half and full float formats are refused with a log line.

## Checks

- `frameworks/Backports/tests/metal_lowering/main.swift`, run by `metal_lowering_test.lua`: an `alignUp` helper and a row size taken from
  `minimumLinearTextureAlignment(for: .bgra8Unorm)` typecheck at armv7 iOS 6.0 against the lowered SDK.
- The ObjC acceptance probe of `frameworks/Backports/tests/lowering_test.lua` calls the member on an `id<MTLDevice>`.
- The runtime case `metal_buffer_texture` draws, writes and reads through both sides of a texture on a buffer.
