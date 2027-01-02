# MTLArgumentEncoder on iOS 6: why newArgumentEncoderWithBufferIndex: answers nil

Missing: a draw path that reads argument buffers (the shader translation and the GPU references a buffer holds).

## What Apple does

`-[MTLFunction newArgumentEncoderWithBufferIndex:]` returns an encoder for the argument buffer at that index: `encodedLength`,
`alignment`, and `setBuffer:offset:atIndex:` and `setTexture:atIndex:` write the resource's GPU reference into the buffer at
the member's offset. Hardware without Metal has no device, so `MTLCreateSystemDefaultDevice` returns nil and no encoder exists.

## What the port has

The reflection the backport reads carries each struct member's offset (`frameworks/Backports/src/Metal/MTLTypeReflection11.m`,
`revenantMemberList`), so the layout of an argument buffer is known. An encoder could be built on the CPU from it.

## What is missing

The draw path cannot read an argument buffer. The port runs Metal on OpenGL ES 2, which has no GPU references that a buffer
could hold (no buffer addresses, no bindless textures), and the shader translation (`air2es`) does not read an argument buffer
from a bound buffer. An encoder would fill a buffer that the shader ignores, which is a silent failure, so the answer stays nil
until the shader side reads argument buffers. `newArgumentEncoderWithBufferIndex:` and `...reflection:` in
`frameworks/Backports/src/Metal/RevenantMetalLibrary.m` keep answering nil, and this page is the record of why.
