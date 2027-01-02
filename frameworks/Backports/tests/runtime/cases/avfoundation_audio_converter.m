#import "../app/revenant_check.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#include <math.h>

static AVAudioPCMBuffer *revenant_case_input(AVAudioFormat *format, AVAudioFrameCount frames, BOOL pure)
{
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:frames];
    buffer.frameLength = frames;
    double rate = format.sampleRate;
    for (UInt32 c = 0; c < format.channelCount; c++)
        for (AVAudioFrameCount i = 0; i < frames; i++)
            buffer.floatChannelData[c][i] = (float)(0.5 * sin(2 * M_PI * 1000.0 * (c + 1) * i / rate)
                                                   + (pure ? 0.0 : 0.1 * sin(2 * M_PI * 7919.0 * i / rate)));
    return buffer;
}

static BOOL revenant_case_near(const float *samples, const double *expected, int count, double tolerance, double *worst)
{
    BOOL ok = YES;
    for (int i = 0; i < count; i++) {
        double difference = fabs((double)samples[i] - expected[i]);
        if (difference > *worst)
            *worst = difference;
        if (difference > tolerance)
            ok = NO;
    }
    return ok;
}

static NSData *revenant_case_encode(AVAudioConverter *encoder, AVAudioPCMBuffer *input, AVAudioFormat *aac, AVAudioCompressedBuffer **out)
{
    AVAudioCompressedBuffer *packets = [[AVAudioCompressedBuffer alloc] initWithFormat:aac packetCapacity:256 maximumPacketSize:1536];
    __block BOOL delivered = NO;
    [encoder convertToBuffer:packets error:NULL withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount count, AVAudioConverterInputStatus *status) {
        if (delivered) {
            *status = AVAudioConverterInputStatus_EndOfStream;
            return nil;
        }
        delivered = YES;
        *status = AVAudioConverterInputStatus_HaveData;
        return input;
    }];
    if (out)
        *out = packets;
    return [NSData dataWithBytes:packets.data length:packets.byteLength];
}

static double revenant_case_window_rms(AVAudioPCMBuffer *buffer, AVAudioFrameCount from, AVAudioFrameCount to)
{
    double sum = 0;
    for (AVAudioFrameCount i = from; i < to && i < buffer.frameLength; i++)
        sum += (double)buffer.floatChannelData[0][i] * buffer.floatChannelData[0][i];
    return sqrt(sum / (to - from));
}

REVENANT_CASE(avfoundation_audio_converter)
{
    BOOL flip = (BOOL)negative;
    AVAudioChannelLayout *mono = [AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_Mono];
    AVAudioChannelLayout *stereo = [AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_Stereo];
    AVAudioFormat *stereoFloat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:stereo];
    AVAudioFormat *monoFloat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:mono];
    NSError *error = nil;

    static const double mixed[6] = {0.000000, 0.196143, 0.282561, 0.268170, 0.264006, 0.350880};
    static const double remapped[6] = {0.000000, 0.161364, 0.217951, 0.183184, 0.171755, 0.266950};
    AVAudioPCMBuffer *stereoInput = revenant_case_input(stereoFloat, 64, NO);
    AVAudioFormat *monoOut = monoFloat;
    for (int downmix = 0; downmix < 2; downmix++) {
        AVAudioConverter *converter = [[AVAudioConverter alloc] initFromFormat:stereoFloat toFormat:monoOut];
        converter.downmix = downmix;
        AVAudioPCMBuffer *out = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoOut frameCapacity:64];
        BOOL ok = [converter convertToBuffer:out fromBuffer:stereoInput error:&error];
        double worst = 0;
        BOOL near = ok && revenant_case_near(out.floatChannelData[0], downmix ? mixed : remapped, 6, 1e-5, &worst);
        revenant_expect_true(downmix ? @"downmix YES mixes stereo to mono with Apple's macOS samples" : @"downmix NO remaps stereo to mono with Apple's macOS samples",
                             near != flip, [NSString stringWithFormat:@"ok %d largest difference %g", ok, worst]);
    }

    AudioStreamBasicDescription description = {0};
    description.mFormatID = kAudioFormatMPEG4AAC;
    description.mSampleRate = 44100;
    description.mChannelsPerFrame = 1;
    description.mFramesPerPacket = 1024;
    AVAudioFormat *aac = [[AVAudioFormat alloc] initWithStreamDescription:&description channelLayout:mono];
    AVAudioPCMBuffer *tone = revenant_case_input(monoFloat, 44100, YES);

    AudioConverterRef probe = NULL;
    AudioStreamBasicDescription pcmDescription = {0};
    pcmDescription.mFormatID = kAudioFormatLinearPCM;
    pcmDescription.mSampleRate = 44100;
    pcmDescription.mChannelsPerFrame = 1;
    pcmDescription.mBitsPerChannel = 32;
    pcmDescription.mBytesPerFrame = 4;
    pcmDescription.mBytesPerPacket = 4;
    pcmDescription.mFramesPerPacket = 1;
    pcmDescription.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved;
    OSStatus created = AudioConverterNew(&pcmDescription, &description, &probe);
    UInt32 mode = 99, modeSize = sizeof(mode);
    OSStatus modeStatus = created == noErr ? AudioConverterGetProperty(probe, kAudioCodecPropertyBitRateControlMode, &modeSize, &mode) : created;
    revenant_expect_true(@"the bit-rate control mode of an AAC encoder reads as LongTermAverage, as on macOS",
                         (modeStatus == noErr && mode == kAudioCodecBitRateControlMode_LongTermAverage) != flip,
                         [NSString stringWithFormat:@"create status %d, read status %d, mode %u", (int)created, (int)modeStatus, mode]);
    if (probe)
        AudioConverterDispose(probe);

    AVAudioConverter *encoder = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
    encoder.bitRate = 64000;
    AVAudioCompressedBuffer *packets = nil;
    NSData *encoded = revenant_case_encode(encoder, tone, aac, &packets);
    AVAudioConverter *explicitLTA = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
    explicitLTA.bitRate = 64000;
    explicitLTA.bitRateStrategy = AVAudioBitRateStrategy_LongTermAverage;
    NSData *explicitBits = revenant_case_encode(explicitLTA, tone, aac, NULL);
    revenant_expect_true(@"the default strategy encodes to the size of LongTermAverage set explicitly, within two bytes",
                         (labs((long)encoded.length - (long)explicitBits.length) <= 2) != flip,
                         [NSString stringWithFormat:@"default %lu bytes, explicit %lu bytes", (unsigned long)encoded.length, (unsigned long)explicitBits.length]);

    AudioConverterRef raw = NULL;
    OSStatus rawStatus = AudioConverterNew(&pcmDescription, &description, &raw);
    UInt32 rawPacket = 0, rawPacketSize = sizeof(rawPacket);
    OSStatus rawPacketStatus = rawStatus == noErr ? AudioConverterGetProperty(raw, kAudioConverterPropertyMaximumOutputPacketSize, &rawPacketSize, &rawPacket) : rawStatus;
    revenant_expect_true(@"the encoder's maximum output packet size is the system converter's answer",
                         (rawPacketStatus == noErr && encoder.maximumOutputPacketSize == (NSInteger)rawPacket && rawPacket > 0) != flip,
                         [NSString stringWithFormat:@"system %u (status %d), backport %ld", rawPacket, (int)rawPacketStatus, (long)encoder.maximumOutputPacketSize]);
    if (raw)
        AudioConverterDispose(raw);
    revenant_expect_true(@"the encoder's magic cookie is 39 bytes, as on macOS",
                         (encoder.magicCookie.length == 39) != flip, [NSString stringWithFormat:@"%lu bytes", (unsigned long)encoder.magicCookie.length]);

    AVAudioConverter *constant = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
    constant.bitRate = 64000;
    constant.bitRateStrategy = AVAudioBitRateStrategy_Constant;
    NSData *constantBits = revenant_case_encode(constant, tone, aac, NULL);
    AVAudioConverter *variable = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
    variable.bitRate = 64000;
    variable.bitRateStrategy = AVAudioBitRateStrategy_Variable;
    NSData *variableBits = revenant_case_encode(variable, tone, aac, NULL);
    revenant_expect_true(@"the strategies change the packet size in Apple's order: Constant, then LongTermAverage, then Variable",
                         (constantBits.length > encoded.length && encoded.length > variableBits.length) != flip,
                         [NSString stringWithFormat:@"Constant %lu, default %lu, Variable %lu bytes", (unsigned long)constantBits.length,
                                                    (unsigned long)encoded.length, (unsigned long)variableBits.length]);

    AVAudioConverter *decoder = [[AVAudioConverter alloc] initFromFormat:aac toFormat:monoFloat];
    decoder.magicCookie = encoder.magicCookie;
    AVAudioPCMBuffer *decoded = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoFloat frameCapacity:44100];
    __block BOOL handedOver = NO;
    AVAudioConverterOutputStatus status = [decoder convertToBuffer:decoded error:&error withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount count, AVAudioConverterInputStatus *inputStatus) {
        if (handedOver) {
            *inputStatus = AVAudioConverterInputStatus_EndOfStream;
            return nil;
        }
        handedOver = YES;
        *inputStatus = AVAudioConverterInputStatus_HaveData;
        return packets;
    }];
    double head = revenant_case_window_rms(decoded, 0, 4096), body = revenant_case_window_rms(decoded, 20000, 24000);
    BOOL decodedAsApple = status == AVAudioConverterOutputStatus_HaveData && fabs(head - 0.2453) < 0.01 && fabs(body - 0.3540) < 0.01;
    revenant_expect_true(@"AAC decoding through the compressed buffer gives Apple's levels, 0.2453 and 0.3540 RMS",
                         decodedAsApple != flip, [NSString stringWithFormat:@"status %ld frames %u RMS %g and %g", (long)status, decoded.frameLength, head, body]);

    AVAudioFormat *int16Mono = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16 sampleRate:44100 interleaved:NO channelLayout:mono];
    AVAudioPCMBuffer *silence = revenant_case_input(monoFloat, 4096, YES);
    for (AVAudioFrameCount i = 0; i < 4096; i++)
        silence.floatChannelData[0][i] = 0;
    AVAudioConverter *dither = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:int16Mono];
    dither.dither = YES;
    AVAudioPCMBuffer *noise = [[AVAudioPCMBuffer alloc] initWithPCMFormat:int16Mono frameCapacity:4096];
    BOOL ditherOK = [dither convertToBuffer:noise fromBuffer:silence error:&error];
    NSUInteger nonZero = 0;
    for (AVAudioFrameCount i = 0; i < 4096; i++)
        nonZero += noise.int16ChannelData[0][i] != 0;
    BOOL ditherNoise = ditherOK && nonZero > 4096 * 15 / 100 && nonZero < 4096 * 35 / 100;
    revenant_expect_true(@"dither gives silence the one-step noise Apple's does, about a quarter of the samples",
                         ditherNoise != flip, [NSString stringWithFormat:@"%lu of 4096 samples nonzero", (unsigned long)nonZero]);

    NSArray<NSString *> *algorithmNames = @[AVSampleRateConverterAlgorithm_Normal, AVSampleRateConverterAlgorithm_Mastering, AVSampleRateConverterAlgorithm_MinimumPhase];
    const UInt32 algorithmCodes[3] = {'norm', 'bats', 'minp'};
    AVAudioFormat *rate44 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:mono];
    AVAudioFormat *rate48 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:48000 interleaved:NO channelLayout:mono];
    for (int k = 0; k < 3; k++) {
        AudioConverterRef raw = NULL;
        OSStatus createdRaw = AudioConverterNew([rate44 streamDescription], [rate48 streamDescription], &raw);
        OSStatus setRaw = createdRaw == noErr ? AudioConverterSetProperty(raw, kAudioConverterSampleRateConverterComplexity, sizeof(UInt32), &algorithmCodes[k]) : createdRaw;
        UInt32 readRaw = 0, readRawSize = sizeof(readRaw);
        OSStatus getRaw = createdRaw == noErr ? AudioConverterGetProperty(raw, kAudioConverterSampleRateConverterComplexity, &readRawSize, &readRaw) : createdRaw;
        if (raw)
            AudioConverterDispose(raw);
        AVAudioConverter *algorithmic = [[AVAudioConverter alloc] initFromFormat:rate44 toFormat:rate48];
        algorithmic.sampleRateConverterAlgorithm = algorithmNames[k];
        NSString *readBack = algorithmic.sampleRateConverterAlgorithm;
        revenant_expect_true([NSString stringWithFormat:@"the backport reads back %@ after it is set", algorithmNames[k]],
                             [readBack isEqualToString:algorithmNames[k]] != flip,
                             [NSString stringWithFormat:@"system set status %d, get status %d, backport reads %@", (int)setRaw, (int)getRaw, readBack]);
    }

    AVAudioCompressedBuffer *shape = [[AVAudioCompressedBuffer alloc] initWithFormat:aac packetCapacity:8 maximumPacketSize:1536];
    revenant_expect_true(@"a compressed buffer keeps its packet capacity and byte capacity",
                         (shape.packetCapacity == 8 && shape.byteCapacity == 8 * 1536) != flip,
                         [NSString stringWithFormat:@"packets %u bytes %u", (unsigned)shape.packetCapacity, (unsigned)shape.byteCapacity]);
}
