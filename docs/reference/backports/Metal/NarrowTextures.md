# Metal: textures the driver does not draw into

The OpenGL ES 2.0 driver of iOS 6.1.3 on the iPhone 4S (PowerVR SGX 543, `IMGSGX543-73.16.1`) accepts some textures for sampling
and refuses them as a framebuffer attachment: `glCheckFramebufferStatus` answers `GL_FRAMEBUFFER_UNSUPPORTED`. Metal draws into a
texture of any size, and `getBytes` reads through a framebuffer, so both failed on them.

## Which sizes

Every size from 1x1 to 17x17 and every pair of powers of two up to 2048 with at most 1048576 texels was tried on the device. The
refused ones have two different powers of two as sides, the smaller of them 8 or less. 1x2, 2x4, 4x8 and 8x16 are accepted.
72 of the 141 power-of-two pairs are refused. Mipmap levels follow the same rule by the size of the level: a 64x32 texture
is refused from its 16x8 level down to 2x1.

The way the texture is made does not matter: `glTexStorage2DEXT`, a complete mipmap chain, another filter or wrap mode, and
attaching it before the upload are all refused the same way.

## What the port does

`RevenantMetalTexture` asks the driver when it attaches a level, and keeps no table of sizes. When the answer is
`GL_FRAMEBUFFER_UNSUPPORTED`, a renderbuffer of the level's size takes the texture's place in the framebuffer:

- Before the first use after an upload, the level is drawn into the renderbuffer. This happens in a second context of the same
  sharegroup, so the state of the encoder is not touched.
- What was drawn is copied into the texture with `glCopyTexSubImage2D` when the texture is next sampled, uploaded to or
  attached at another level.
- The driver reads a renderbuffer back as RGBA only, so `getBytes` of a BGRA texture swaps the channels itself. The port reads
  BGRA directly only when `GL_IMPLEMENTATION_COLOR_READ_FORMAT` is BGRA; otherwise it reads RGBA and swaps. On the emulator's driver
  a direct BGRA read returned zeros for every size, so the case failed on BGRA8 for all sizes before this.

Textures the driver accepts pay one `glCheckFramebufferStatus` each time a level is attached, which is once for a texture that
is only drawn into. The second context exists only after a refused texture had to be loaded, and is dropped in the background.

## Not covered

A 32-bit float texture has no renderbuffer format in OpenGL ES 2.0, so one of a refused size stays refused.

## Checks

The runtime case `metal_narrow_textures` uploads, loads, clears, edits and reads back every power-of-two size up to 16384 texels in
four formats, and every level of a 64x32 texture. The emulator's driver accepts all sizes, so there the case checks only the usual
path. On the iPhone 4S, where the replacement is used, all of them agree.

On the iOS 6.1.3 emulator the case passes RGBA8 and BGRA8 at every size. It still fails R8 and RG8 at every size: the upload is read
back with the red channel zero (an `R8` texture written with `0x03` reads back `0x00`), so an upload through `GL_RED_EXT` and a read
through the framebuffer do not agree on the emulator's driver. The port's path for these formats is not changed yet; the cause is
open, on the emulator side or in the upload path.
