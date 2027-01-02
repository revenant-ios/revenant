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

The header gives dithering as a macOS-only `AudioConverter` property (`kAudioConverterPropertyDithering`, `'dith'`). iOS 6 has no
such property, so the backport does the dither itself: for float input and integer output with `dither` set, each sample
gets the difference of two uniform draws in one LSB of the output depth, from a xorshift generator seeded per converter.
The generator is deterministic for a given converter, so the noise of a run is repeatable.

The iOS behaviour of Apple's dither is not measured: no iOS SDK or device here exposes it. The backport follows macOS.

## Encoding buffers

`AVAudioCompressedBuffer` had no class on iOS 6: its name resolved to a proxy with no methods, so an encoder had no output
buffer. `frameworks/Backports/src/AVFoundation/AVAudioCompressedBuffer8.m` implements it on the same storage as the PCM buffer:
`packetCapacity`, `maximumPacketSize`, `byteCapacity` (packet capacity times maximum packet size), `data`, `packetCount`,
`byteLength` (range-checked, raising `NSInvalidArgumentException` as `frameLength` does), and `packetDescriptions` for a format
with variable packets (`mBytesPerPacket == 0`).

## What the tests check

- `frameworks/Backports/tests/AVFoundation/audio_converter_test.m` compiles the backport's `AVAudioConverter.m` under the name
  `RevenantUnderTestAVAudioConverter` (a per-file define in `xmake.lua`, `file_defines`), so the same process holds Apple's
  class and the backport. Each check runs the same input through both and compares the samples, the lists, the cookie and the
  encoded bytes. The target is `AVFoundationBackports_audio_converter_test`.
- `frameworks/Backports/tests/AVFoundation/compressed_buffer_test.m` compares `AVAudioCompressedBuffer8.m` (renamed the same way,
  with `AVAudioBuffer8.m`) with Apple's class.

Results on the host (25 and 10 checks): all pass. The negative control compiles the same converter test against the unfixed
file from `origin/main`: the downmix and dither checks fail, and the AAC encoder aborts with `unrecognized selector` on the
output buffer. The compressed buffer has no unfixed class to compare, so its control is the missing class itself.

## Not checked, and remaining differences

- The armv7 device build of `AVFoundationBackports` and any iOS 6 run of these checks were not done in this change. Until they
  are, the `bitRateStrategy` mapping is unproven on iOS 6, because it uses the SDK's `kAudioCodecPropertyBitRateControlMode`
  (`'acbf'`) and the iOS 6 `AudioCodec.h` is not in this SDK.
- A decoder's `magicCookie` reads nil after a set, as on macOS. The cookie does not change the decoded samples of the AAC
  stream the test uses (the decoded RMS is identical with and without it).
- An unknown `bitRateStrategy` string is ignored: Apple's behaviour for an unknown string was not measured.
- The setters return nothing, as Apple's do: a failed `AudioConverterSetProperty` is not reported.
