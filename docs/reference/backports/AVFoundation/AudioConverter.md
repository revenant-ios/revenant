# AVAudioConverter on iOS 6: the properties that did nothing

iOS 6 has no `AVAudioConverter`. The backport (`frameworks/Backports/src/AVFoundation/AVAudioConverter.m`) wraps the system's
`AudioConverter`. Before this change several properties were stored and never reached the converter, and several getters
answered a fixed value. Each row below was compared with Apple's class on macOS 27.2 (the host has the same `AudioConverter`
properties as the iOS SDK, except dithering, which the SDK marks macOS only).

| Property | Apple on macOS | Backport before | Backport now |
| --- | --- | --- | --- |
| `downmix` | mixes the channels when YES (5.1 to stereo, stereo to mono differ from the remap) | stored, not used | sets `kAudioConverterPropertyPerformDownmix` |
| `dither` | YES adds triangular (TPDF) noise of one LSB to silence: about a quarter of the samples become -1, 0 or 1 | stored, not used | TPDF noise added to float input before conversion to integer PCM |
| `magicCookie` | the encoder's cookie (39 bytes for AAC), nil for a decoder | the value set, or nil | read from `kAudioConverterCompressionMagicCookie`; set goes to `kAudioConverterDecompressionMagicCookie` |
| `bitRate` | the value set; the default for AAC is 128000 | the value set, default 0 | read from `kAudioConverterEncodeBitRate` |
| `bitRateStrategy` | LongTermAverage by default; Constant, Variable change the encoded size (8486, 2648, 2251 bytes for one second of tone at 64 kbit/s) | stored, not used, nil by default | maps to `kAudioCodecPropertyBitRateControlMode` in both directions |
| `maximumOutputPacketSize` | 1536 for AAC | 0 | `kAudioConverterPropertyMaximumOutputPacketSize` |
| `applicableEncodeBitRates`, `availableEncodeBitRates`, `applicableEncodeSampleRates`, `availableEncodeSampleRates`, `availableEncodeChannelLayoutTags` | the lists the encoder reports | nil | the lists of the same converter properties |
| output `AVAudioCompressedBuffer` in `convertToBuffer:error:withInputFromBlock:` | the encoder fills the buffer | the PCM cast crashed with an unrecognised selector | the packets and their descriptions are written to the buffer |

The converter's formats now pass their channel layouts to the converter (`kAudioConverterInputChannelLayout` and
`kAudioConverterOutputChannelLayout`). Without them a 5.1 to stereo mix differs from Apple's by up to 0.55 of full scale;
with them the two match.

The properties that already matched Apple's output are kept as they were, and the test checks them as regressions:
`channelMap`, `primeMethod` and `primeInfo` (the three prime methods resample differently and the backport matches each), and
`sampleRateConverterQuality` (the minimum and maximum quality resample differently and the backport matches each).

## Dithering

`AVAudioConverter.dither` is declared on iOS too: `AVFAudio/AVAudioConverter.h` has no platform guard around it. What is macOS
only is the AudioToolbox constant `kAudioConverterPropertyDithering` (`'dith'`), which sits inside `#if !TARGET_OS_IPHONE` in
`AudioToolbox/AudioConverter.h`, lines 255 to 289. So the iOS `AudioConverter` has no dither property for the backport to set,
and the backport does the dither itself: for float input (32 or 64 bit, interleaved or not) and integer output with `dither`
set, each sample gets the difference of two uniform draws in one LSB of the output depth, from a xorshift generator seeded per
converter. The generator is deterministic for a given converter, so the noise of a run is repeatable.

Apple dithers 64-bit float input as well as 32-bit: on macOS, silence of 4096 frames gives 1057 nonzero Int16 samples for
both interleaved and non-interleaved input, close to the 25% of the 32-bit case. The test compares that share.

The iOS behaviour of Apple's dither is not measured: no iOS SDK or device here exposes it. The backport follows macOS.

## Input lifetime

AudioConverter may keep the pointers the input block's buffer gave it until the block is called again, and across several
calls of `convertToBuffer:`. The converter therefore keeps the last buffer handed over (the dithered copy, or the caller's
buffer) in an instance variable until the next buffer is handed over, until `reset`, and until dealloc. Before this, the
dithered copy lived in a stack context, and under AddressSanitizer the committed code crashed inside AudioToolbox's resampler
on a freed input (`memmove` in `Resampler2::PushConvert`). The test hands over a buffer that only the autorelease pool holds
and drains after each call, with sample-rate conversion, Int16 output and dither on, in 256-frame output calls. It passes
under AddressSanitizer and under `MallocScribble` with `MallocGuardEdges`.

## Float64 input

The dithered copy works on the raw `AudioBufferList` by the format's sample size, so Float64 input does not read
`floatChannelData` (which is NULL for 64-bit buffers). Tests cover 64-bit input with dither, interleaved and not.

## Decoding and the end of a stream

Decoding AAC from an `AVAudioCompressedBuffer` gives Apple's samples, with and without the magic cookie (largest difference
below 1e-5, the same status sequence). After the input has ended and the output is empty, the call returns EndOfStream and
keeps returning it until `reset`, as Apple's does. Before this, the backport returned HaveData with no frames forever, because
the end flag lived in a per-call context. The tests also check an input block that says NoDataNow and later gives data, and
that `reset` brings the converter back to its first output.

## Encoder bitstream

Apple's own AAC encoder gives a packet size that varies by a byte between processes for the same input (2648 or 2649 bytes
for the default strategy, 2251 or 2252 for Variable), and in one run the cookie bytes differed from the backport's. The encoder checks therefore accept
two bytes of difference and compare the cookie length. The decode checks are exact, because they decode the same packets on
both sides.

## Encoding buffers

`AVAudioCompressedBuffer` had no class on iOS 6: its name resolved to a proxy with no methods, so an encoder had no output
buffer. `frameworks/Backports/src/AVFoundation/AVAudioCompressedBuffer8.m` implements it on the same storage as the PCM buffer:
`packetCapacity`, `maximumPacketSize`, `byteCapacity` (packet capacity times maximum packet size), `data`, `packetCount`,
`byteLength` (range-checked, raising `NSInvalidArgumentException` as `frameLength` does), and `packetDescriptions` for a format
with variable packets (`mBytesPerPacket == 0`).

## What the tests check

- `frameworks/Backports/tests/AVFoundation/audio_converter_test.m` (target `AVFoundationBackports_audio_converter_test`, 37
  checks) compiles the backport's `AVAudioConverter.m` under the name `RevenantUnderTestAVAudioConverter` (a per-file define in
  `xmake.lua`, `file_defines`), so one process holds Apple's class and the backport. Each check runs the same input through both
  and compares samples, lists, cookie lengths and decoded or encoded data. It covers downmix, channel maps, dither (32- and
  64-bit, interleaved and not), the encoder properties, the resampling prime methods and quality, the lifetime of input buffers,
  AAC decoding with and without the cookie, a `NoDataNow` input block, and `reset`.
- `frameworks/Backports/tests/AVFoundation/compressed_buffer_test.m` (10 checks) compares `AVAudioCompressedBuffer8.m`, renamed
  the same way and built with `AVAudioBuffer8.m`, with Apple's class.
- `frameworks/Backports/tests/runtime/cases/avfoundation_audio_converter.m` runs on iOS 6.1.3 (see below).

Host results: both targets pass. The negative control compiles the same converter test against the committed code of the
first change: downmix and dither fail, the AAC encoder aborts with `unrecognized selector`, and the lifetime case crashes under
AddressSanitizer inside AudioToolbox. The fixed code runs clean under AddressSanitizer and under `MallocScribble` with
`MallocGuardEdges`.

## iOS 6.1.3

`REVENANT_RUNTIME_CASES=avfoundation_audio_converter` passes on an iPhone 4 (iPhone4,1) running 6.1.3. The case cannot use
Apple's class there, so it compares with the values measured on macOS where the two systems must agree (the downmix samples
and the decoded RMS levels), with the system's own `AudioConverter` where they may not (the maximum output packet size), and
with the ordering the strategies must give. The driver's negative control fails as required.

On iOS 6.1.3 the system's own AAC encoder differs from macOS's: it gives 2327 bytes at the default strategy (macOS 2648), a
maximum output packet size of 768 (macOS 1536), and 2045 bytes for Variable (macOS 2251). The backport returns those system
answers unchanged. On the device, `kAudioCodecPropertyBitRateControlMode` (`'acbf'`) reads through `AudioConverterGetProperty`
with noErr and answers LongTermAverage (1), the same as macOS's default, so the bit-rate strategy read-back works on iOS 6.

## Not checked, and remaining differences

- The iOS 6 dither of Apple's `AVAudioConverter` (the property exists on iOS, the system's dithering constant does not) is not
  measured. The backport's TPDF noise is checked against macOS only.
- The decoder's `magicCookie` reads nil after a set, as on macOS. The cookie does not change the decoded samples of the AAC
  stream the tests use.
- An unknown `bitRateStrategy` string is ignored: Apple's behaviour for an unknown string was not measured.
- The setters return nothing, as Apple's do: a failed `AudioConverterSetProperty` is not reported.
- The iOS 6 encoder and Apple's macOS encoder differ (above), so the encoder numbers on iOS are the system's, not macOS's.
