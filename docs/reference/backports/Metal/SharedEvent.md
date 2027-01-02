# MTLSharedEvent and MTLFunction on iOS 6: the device and the argument encoder

## device

`-[RevenantMetalSharedEvent device]` (`frameworks/Backports/src/Metal/MTLSharedEvent12.m`) answered nil. It now answers
`[RevenantMetalDevice shared]`, the device that `MTLCreateSystemDefaultDevice` returns. iOS 6 has one GPU, so every event the
backport makes belongs to that device, as Apple's event does on a single-GPU device.

The case `frameworks/Backports/tests/runtime/cases/metal_shared_event_device.m` checks that an event made by
`newSharedEvent` names the device that made it. Its negative mode (`REVENANT_RUNTIME_CASES` with the negative flag) expects
the opposite. It runs on the iOS 6.1.3 emulator only; it has not run yet, so the device answer is proved by reading the code
and by the armv7 build of `MetalBackports`, not by a run on iOS 6.

## newArgumentEncoderWithBufferIndex:

`-[RevenantMetalFunction newArgumentEncoderWithBufferIndex:]` and `newArgumentEncoderWithBufferIndex:reflection:`
(`frameworks/Backports/src/Metal/RevenantMetalLibrary.m`) still return nil. This is open, not fixed.

The reflection the backport reads (`MTLTypeReflection11.m`) carries each struct member's offset, so an encoder can be
built from it: `encodedLength` is the struct's size, `setBuffer:offset:atIndex:` writes the buffer's address at the member
offset, and `constantDataAtIndex:` returns a pointer into the argument buffer. That needs a device run to prove and is not in
this change.
