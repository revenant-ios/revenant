# RealityFoundation and RealityKit on iOS 6

Both modules draw with SceneKit, which iOS 6 does not have. They link the SceneKit library of the backports
(`libSceneKitBackports.dylib`), so a program that uses them also takes `revenant@backports` with that library.

`frameworks/Backports/src/Swift/scenekit_stub.lua` lists the SceneKit names the two modules use: eight classes, the three semantics
constants, three lighting models and `SCNMatrix4Identity`. The linker binds them to the backports library before Apple's framework, and
the unused load of `SceneKit.framework` is stripped. A module that starts to use another SceneKit name needs it added there; without it
the name binds to Apple's framework and the program does not start on iOS 6.

`frameworks/Backports/tests/emulate/swiftmodules` builds one program for the Mac, with Apple's RealityKit, and for armv7 iOS 6. It compares
the lines both print: the entity tree, the transforms, the bounds, cloning and reparenting. It does not draw.

## Audio

`frameworks/Backports/src/RealityFoundation/` has no audio file. The RealityFoundation audio types (`AudioResource`, `AudioFileResource`,
`AudioPlaybackController`, `AudioEngine`) need `AVAudioPlayerNode.volume`. The SDK declares `volume` through `AVAudioMixing`, which is
`API_AVAILABLE(ios(8.0))`, and the port's `AVAudioPlayerNode` (`frameworks/Backports/src/AVFoundation/RevenantAVAudioEngine.h`) declares no
`volume`. The audio types need a `-[AVAudioPlayerNode volume]` implementation in the Backports before they can be built for iOS 6. Until then
they are not in the tree.
