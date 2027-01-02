# AVAudioConverter on iOS 6

iOS 6 has no `AVAudioConverter`. The backport (`frameworks/Backports/src/AVFoundation/AVAudioConverter.m`) wraps the system's
`AudioConverter`. Each behaviour below was compared with Apple's class on macOS 27.2, where the host has the same
`AudioConverter` properties as the iOS SDK, except the dithering constant, which the SDK marks macOS only.

| Property or call | Apple on macOS | Backport |
| --- | --- | --- |
| `downmix` | mixes the channels when YES (5.1 to stereo and stereo to mono differ from the remap) | sets `kAudioConverterPropertyPerformDownmix` |
| `dither` | YES adds triangular (TPDF) noise of one LSB to silence: about a quarter of the samples become -1, 0 or 1 | TPDF noise added to float input before conversion to integer PCM |
| `magicCookie` | the encoder's cookie (39 bytes for AAC), nil for a decoder | read from `kAudioConverterCompressionMagicCookie`; set goes to `kAudioConverterDecompressionMagicCookie` |
| `bitRate` | the value set; the AAC default is 128000 | read from `kAudioConverterEncodeBitRate` |
| `bitRateStrategy` | LongTermAverage by default; Constant and Variable change the encoded size | maps to `kAudioCodecPropertyBitRateControlMode` in both directions |
| `maximumOutputPacketSize` | 1536 for AAC | `kAudioConverterPropertyMaximumOutputPacketSize` |
| encoder lists (`applicable` and `available` bit rates, sample rates, channel layout tags) | the lists the encoder reports | the lists of the same converter properties |
| `sampleRateConverterAlgorithm` | the name of the algorithm in use; Normal by default | `kAudioConverterSampleRateConverterComplexity`, see below |
| output `AVAudioCompressedBuffer` | the encoder fills the buffer | the packets and their descriptions are written to the buffer |

The formats pass their channel layouts to the converter (`kAudioConverterInputChannelLayout` and
`kAudioConverterOutputChannelLayout`). Without them a 5.1 to stereo mix differs from Apple's by up to 0.55 of full scale.

`channelMap`, `primeMethod`, `primeInfo` and `sampleRateConverterQuality` pass through to the converter unchanged.

## Sample rate converter algorithm

The algorithm is the `UInt32` property `kAudioConverterSampleRateConverterComplexity` (`'srca'`), not the string property
`kAudioConverterSampleRateConverterAlgorithm` (`'srci'`), which takes a `CFString` and is not the one the names map to.

| Name | Code |
| --- | --- |
| `AVSampleRateConverterAlgorithm_Normal` | `'norm'` |
| `AVSampleRateConverterAlgorithm_Mastering` | `'bats'` |
| `AVSampleRateConverterAlgorithm_MinimumPhase` | `'minp'` |

Measured on macOS for a 44.1 to 48 kHz conversion: each name gives its own samples, and the output matches the backport. An
unknown name leaves the algorithm as it was, and Apple reads back Normal for a fresh converter. Setting `nil` gives the
Mastering output and reads back Mastering. The backport does the same.

## Input blocks

- A `HaveData` answer with a zero-length buffer ends the stream: the call returns EndOfStream, the block is not asked again,
  and no later buffer is read. Apple does the same.
- A `HaveData` answer with no buffer fails: the call returns Error with `NSOSStatusErrorDomain` code -1, and the output keeps
  the frame length it was asked for. Apple does the same.
- `NoDataNow` returns InputRanDry, and the converter asks again for data.

## Lifetime of input buffers

AudioConverter may keep the pointers of an input buffer until the block is called again, also across calls of
`convertToBuffer:`. The converter therefore keeps the last buffer handed over (the dithered copy, or the caller's buffer) until
the next buffer is handed over, until `reset`, and until dealloc. The tests hand over a buffer that only the autorelease pool
holds, and drain the pool after each call: with resampling, Int16 output and dither, in 256-frame output calls. The test
passes under AddressSanitizer and under `MallocScribble` with `MallocGuardEdges`.

## Dithering

`AVAudioConverter.dither` is declared on iOS too: `AVFAudio/AVAudioConverter.h` has no platform guard around it. What is macOS
only is the AudioToolbox constant `kAudioConverterPropertyDithering` (`'dith'`), which sits inside `#if !TARGET_OS_IPHONE` in
`AudioToolbox/AudioConverter.h`, lines 255 to 289. So the iOS `AudioConverter` has no dither property for the backport to set,
and the backport does the dither itself: for float input (32 or 64 bit, interleaved or not) and integer output with `dither`
set, each sample gets the difference of two uniform draws in one LSB of the output depth, from a xorshift generator seeded per
converter. The generator is deterministic for a given converter, so the noise of a run is repeatable.

Apple dithers 64-bit float input as well as 32-bit: on macOS, silence of 4096 frames gives 1057 nonzero Int16 samples for both
interleaved and non-interleaved input, close to the 25% of the 32-bit case. The test compares that share.

The iOS behaviour of Apple's dither is not measured: no iOS SDK or device here exposes it. The backport follows macOS.

## Float64 input

The dithered copy works on the raw `AudioBufferList` by the format's sample size, so 64-bit input does not read
`floatChannelData`, which is NULL for 64-bit buffers. The tests cover 64-bit input with dither, interleaved and not.

## Decoding and the end of a stream

Decoding AAC from an `AVAudioCompressedBuffer` gives Apple's samples, with and without the magic cookie (largest difference
below 1e-5, the same status sequence). When the input has ended and the output is empty, the call returns EndOfStream, and
keeps returning it until `reset`, as Apple does.

## Encoder bitstream

Apple's own AAC encoder gives a packet size that varies by a byte between processes for the same input (2648 or 2649 bytes
for the default strategy, 2251 or 2252 for Variable), and in one run the cookie bytes differed from the backport's. The encoder
checks therefore accept two bytes of difference and compare the cookie length. The decode checks are exact, because they decode
the same packets on both sides.

## Encoding buffers

`AVAudioCompressedBuffer` is implemented in `frameworks/Backports/src/AVFoundation/AVAudioCompressedBuffer8.m` on the same
storage as the PCM buffer: `packetCapacity`, `maximumPacketSize`, `byteCapacity` (packet capacity times maximum packet size),
`data`, `packetCount`, `byteLength` (range-checked, raising `NSInvalidArgumentException` as `frameLength` does), and
`packetDescriptions` for a format with variable packets (`mBytesPerPacket == 0`).

## What the tests check

- `frameworks/Backports/tests/AVFoundation/audio_converter_test.m` (target `AVFoundationBackports_audio_converter_test`, 46
  checks) compiles the backport's `AVAudioConverter.m` under the name `RevenantUnderTestAVAudioConverter` (a per-file define in
  `xmake.lua`, `file_defines`), so one process holds Apple's class and the backport. Each check runs the same input through both
  and compares samples, lists, cookie lengths and decoded or encoded data. It covers downmix, channel maps, dither (32- and
  64-bit, interleaved and not), the encoder properties, the resampling prime methods, quality and algorithm, the lifetime of
  input buffers, the empty and nil input buffers, AAC decoding with and without the cookie, a `NoDataNow` input block, and `reset`.
- `frameworks/Backports/tests/AVFoundation/compressed_buffer_test.m` (10 checks) compares `AVAudioCompressedBuffer8.m`, renamed
  the same way and built with `AVAudioBuffer8.m`, with Apple's class.
- `frameworks/Backports/tests/runtime/cases/avfoundation_audio_converter.m` runs on iOS 6.1.3 (see below).

Both host targets pass, and the fixed code runs clean under AddressSanitizer and under `MallocScribble` with `MallocGuardEdges`.

## iOS 6.1.3

The runtime cases ran on the iOS 6.1.3 emulator (device model iPhone4,1, which is the iPhone 4S; the emulator is not a phone).
`REVENANT_RUNTIME_CASES=avfoundation_audio_converter` compares with the values measured on macOS where the two systems must
agree (the downmix samples and the decoded RMS levels), with the system's own `AudioConverter` where they may not (the maximum
output packet size and the algorithm codes), and with the ordering the strategies must give. The driver's negative control
fails as required.

On iOS 6.1.3 the system's own AAC encoder differs from macOS's: it gives 2327 bytes at the default strategy (macOS 2648), a
maximum output packet size of 768 (macOS 1536), and 2045 bytes for Variable (macOS 2251). The backport returns those system
answers unchanged. `kAudioCodecPropertyBitRateControlMode` (`'acbf'`) reads through `AudioConverterGetProperty` with noErr and
answers LongTermAverage (1), the same as macOS's default.

On iOS 6.1.3 the system's `AudioConverter` has no `'srca'` property: setting and reading `kAudioConverterSampleRateConverterComplexity`
both fail with `'prop'` (`kAudioConverterErr_PropertyNotSupported`, 1886547824) for each of the three codes. So no iOS 6 device can
choose a resampling algorithm. The backport keeps the name the application set (Normal by default, Mastering for `nil`, an
unknown name ignored), so the name reads back as on macOS, and the output is the system's single algorithm. The runtime case
checks the read-back after each set, and it passes.

## Not checked, and remaining differences

- The iOS 6 dither of Apple's `AVAudioConverter` is not measured. The backport's TPDF noise is checked against macOS only.
- The decoder's `magicCookie` reads nil after a set, as on macOS. The cookie does not change the decoded samples of the AAC
  stream the tests use.
- The setters return nothing, as Apple's do: a failed `AudioConverterSetProperty` is not reported.
- The iOS 6 encoder and Apple's macOS encoder differ (above), so the encoder numbers on iOS are the system's, not macOS's.
