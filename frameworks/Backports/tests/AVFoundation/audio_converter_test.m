#import <AVFAudio/AVFAudio.h>
#import <AudioToolbox/AudioToolbox.h>
#import <math.h>
#import "check.h"

@interface RevenantUnderTestAVAudioConverter : NSObject
@property (nonatomic, readonly) AVAudioFormat *inputFormat;
@property (nonatomic, readonly) AVAudioFormat *outputFormat;
@property (nonatomic, strong) NSArray<NSNumber *> *channelMap;
@property (nonatomic, strong) NSData *magicCookie;
@property (nonatomic) BOOL downmix;
@property (nonatomic) BOOL dither;
@property (nonatomic) NSInteger sampleRateConverterQuality;
@property (nonatomic, strong) NSString *sampleRateConverterAlgorithm;
@property (nonatomic) AVAudioConverterPrimeMethod primeMethod;
@property (nonatomic) AVAudioConverterPrimeInfo primeInfo;
@property (nonatomic) NSInteger bitRate;
@property (nonatomic, strong) NSString *bitRateStrategy;
@property (nonatomic, readonly) NSInteger maximumOutputPacketSize;
@property (nonatomic, readonly) NSArray<NSNumber *> *availableEncodeBitRates;
@property (nonatomic, readonly) NSArray<NSNumber *> *applicableEncodeBitRates;
@property (nonatomic, readonly) NSArray<NSNumber *> *availableEncodeSampleRates;
@property (nonatomic, readonly) NSArray<NSNumber *> *applicableEncodeSampleRates;
@property (nonatomic, readonly) NSArray<NSNumber *> *availableEncodeChannelLayoutTags;
- (instancetype)initFromFormat:(AVAudioFormat *)fromFormat toFormat:(AVAudioFormat *)toFormat;
- (BOOL)convertToBuffer:(AVAudioPCMBuffer *)outputBuffer fromBuffer:(const AVAudioPCMBuffer *)inputBuffer error:(NSError **)outError;
- (AVAudioConverterOutputStatus)convertToBuffer:(AVAudioBuffer *)outputBuffer error:(NSError **)outError withInputFromBlock:(AVAudioConverterInputBlock)inputBlock;
@end

static AVAudioPCMBuffer *revenant_tone(double rate, AVAudioChannelLayout *layout, AVAudioFrameCount frames, double amplitude)
{
    AVAudioFormat *format = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:rate interleaved:NO channelLayout:layout];
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:frames];
    buffer.frameLength = frames;
    for (UInt32 channel = 0; channel < format.channelCount; channel++)
        for (AVAudioFrameCount i = 0; i < frames; i++)
            buffer.floatChannelData[channel][i] = (float)(amplitude * sin(2 * M_PI * 1000.0 * (channel + 1) * i / rate));
    return buffer;
}

static double revenant_max_difference(AVAudioPCMBuffer *a, AVAudioPCMBuffer *b)
{
    if (a.frameLength != b.frameLength || a.format.channelCount != b.format.channelCount)
        return INFINITY;
    double worst = 0;
    for (UInt32 channel = 0; channel < a.format.channelCount; channel++)
        for (AVAudioFrameCount i = 0; i < a.frameLength; i++)
            worst = fmax(worst, fabs(a.floatChannelData[channel][i] - b.floatChannelData[channel][i]));
    return worst;
}

static AVAudioPCMBuffer *revenant_convert_block(id converter, AVAudioFormat *outputFormat, AVAudioPCMBuffer *input, AVAudioFrameCount capacity, NSError **error)
{
    AVAudioPCMBuffer *output = [[AVAudioPCMBuffer alloc] initWithPCMFormat:outputFormat frameCapacity:capacity];
    __block BOOL delivered = NO;
    [converter convertToBuffer:output error:error withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount count, AVAudioConverterInputStatus *status) {
        if (delivered) {
            *status = AVAudioConverterInputStatus_EndOfStream;
            return nil;
        }
        delivered = YES;
        *status = AVAudioConverterInputStatus_HaveData;
        return input;
    }];
    return output;
}

static NSData *revenant_encode(id converter, AVAudioPCMBuffer *input, AVAudioFormat *format, NSError **error)
{
    AVAudioCompressedBuffer *packets = [[AVAudioCompressedBuffer alloc] initWithFormat:format packetCapacity:256 maximumPacketSize:1536];
    __block BOOL delivered = NO;
    [converter convertToBuffer:packets error:error withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount count, AVAudioConverterInputStatus *status) {
        if (delivered) {
            *status = AVAudioConverterInputStatus_EndOfStream;
            return nil;
        }
        delivered = YES;
        *status = AVAudioConverterInputStatus_HaveData;
        return input;
    }];
    return [NSData dataWithBytes:packets.data length:packets.byteLength];
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSError *error = nil;
        AVAudioChannelLayout *mono = [AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_Mono];
        AVAudioChannelLayout *stereo = [AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_Stereo];
        AVAudioChannelLayout *surround = [AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_MPEG_5_1_A];
        AVAudioFormat *monoFloat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:mono];
        AVAudioFormat *stereoFloat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:stereo];
        AVAudioFormat *monoInt16 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16 sampleRate:44100 interleaved:NO channelLayout:mono];

        for (int downmix = 0; downmix < 2; downmix++) {
            AVAudioPCMBuffer *input = revenant_tone(44100, surround, 1024, 0.5);
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:input.format toFormat:stereoFloat];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:input.format toFormat:stereoFloat];
            apple.downmix = downmix;
            ours.downmix = downmix;
            AVAudioPCMBuffer *expected = [[AVAudioPCMBuffer alloc] initWithPCMFormat:stereoFloat frameCapacity:1024];
            AVAudioPCMBuffer *actual = [[AVAudioPCMBuffer alloc] initWithPCMFormat:stereoFloat frameCapacity:1024];
            BOOL appleOK = [apple convertToBuffer:expected fromBuffer:input error:&error];
            BOOL oursOK = [ours convertToBuffer:actual fromBuffer:input error:&error];
            revenant_check(appleOK && oursOK && ours.downmix == (BOOL)downmix, downmix ? "downmix YES converts 5.1 to stereo" : "downmix NO converts 5.1 to stereo",
                           [NSString stringWithFormat:@"apple %d ours %d readback %d", appleOK, oursOK, ours.downmix]);
            double difference = revenant_max_difference(expected, actual);
            revenant_check(difference < 1e-6, downmix ? "downmix YES output matches Apple's mix" : "downmix NO output matches Apple's remap",
                           [NSString stringWithFormat:@"largest sample difference %g", difference]);
        }

        for (int downmix = 0; downmix < 2; downmix++) {
            AVAudioPCMBuffer *input = revenant_tone(44100, stereo, 512, 0.4);
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:input.format toFormat:monoFloat];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:input.format toFormat:monoFloat];
            apple.downmix = downmix;
            ours.downmix = downmix;
            AVAudioPCMBuffer *expected = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoFloat frameCapacity:512];
            AVAudioPCMBuffer *actual = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoFloat frameCapacity:512];
            [apple convertToBuffer:expected fromBuffer:input error:&error];
            [ours convertToBuffer:actual fromBuffer:input error:&error];
            double difference = revenant_max_difference(expected, actual);
            revenant_check(difference < 1e-6, downmix ? "downmix YES mixes stereo to mono as Apple does" : "downmix NO remaps stereo to mono as Apple does",
                           [NSString stringWithFormat:@"largest sample difference %g", difference]);
        }

        {
            AVAudioPCMBuffer *input = revenant_tone(44100, surround, 512, 0.5);
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:input.format toFormat:stereoFloat];
            ours.channelMap = @[@1, @0];
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:input.format toFormat:stereoFloat];
            apple.channelMap = @[@1, @0];
            AVAudioPCMBuffer *expected = [[AVAudioPCMBuffer alloc] initWithPCMFormat:stereoFloat frameCapacity:512];
            AVAudioPCMBuffer *actual = [[AVAudioPCMBuffer alloc] initWithPCMFormat:stereoFloat frameCapacity:512];
            [apple convertToBuffer:expected fromBuffer:input error:&error];
            [ours convertToBuffer:actual fromBuffer:input error:&error];
            double difference = revenant_max_difference(expected, actual);
            revenant_check(difference < 1e-6, "channelMap routes the channels as Apple does", [NSString stringWithFormat:@"largest sample difference %g", difference]);
        }

        for (int dither = 0; dither < 2; dither++) {
            AVAudioPCMBuffer *silence = revenant_tone(44100, mono, 4096, 0.0);
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoInt16];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoInt16];
            apple.dither = dither;
            ours.dither = dither;
            AVAudioPCMBuffer *expected = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoInt16 frameCapacity:4096];
            AVAudioPCMBuffer *actual = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoInt16 frameCapacity:4096];
            [apple convertToBuffer:expected fromBuffer:silence error:&error];
            [ours convertToBuffer:actual fromBuffer:silence error:&error];
            NSUInteger appleNonZero = 0, oursNonZero = 0;
            BOOL oursInRange = YES;
            for (AVAudioFrameCount i = 0; i < 4096; i++) {
                appleNonZero += expected.int16ChannelData[0][i] != 0;
                oursNonZero += actual.int16ChannelData[0][i] != 0;
                if (labs(actual.int16ChannelData[0][i]) > 1)
                    oursInRange = NO;
            }
            if (!dither) {
                revenant_check(appleNonZero == 0 && oursNonZero == 0, "dither NO leaves silence at zero",
                               [NSString stringWithFormat:@"apple %lu ours %lu nonzero samples", (unsigned long)appleNonZero, (unsigned long)oursNonZero]);
            } else {
                double fraction = fabs((double)oursNonZero - (double)appleNonZero) / 4096.0;
                revenant_check(oursNonZero > 0 && oursInRange && fraction < 0.03, "dither YES adds one-step noise to silence as Apple does",
                               [NSString stringWithFormat:@"apple %lu ours %lu nonzero samples of 4096, in range %d", (unsigned long)appleNonZero, (unsigned long)oursNonZero, oursInRange]);
            }
        }

        {
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 44100, 0.5);
            AVAudioFormat *aac = nil;
            AudioStreamBasicDescription description = {0};
            description.mFormatID = kAudioFormatMPEG4AAC;
            description.mSampleRate = 44100;
            description.mChannelsPerFrame = 1;
            description.mFramesPerPacket = 1024;
            aac = [[AVAudioFormat alloc] initWithStreamDescription:&description channelLayout:mono];

            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
            apple.bitRate = 64000;
            ours.bitRate = 64000;
            NSData *appleBits = revenant_encode(apple, tone, aac, &error);
            NSData *oursBits = revenant_encode(ours, tone, aac, &error);
            revenant_check([appleBits isEqualToData:oursBits], "AAC encoding gives the same packets as Apple's",
                           [NSString stringWithFormat:@"apple %lu bytes ours %lu bytes", (unsigned long)appleBits.length, (unsigned long)oursBits.length]);
            revenant_check([ours.magicCookie isEqualToData:apple.magicCookie] && apple.magicCookie.length > 0, "the encoder's magic cookie is read back as Apple's",
                           [NSString stringWithFormat:@"apple %lu bytes ours %lu bytes", (unsigned long)apple.magicCookie.length, (unsigned long)ours.magicCookie.length]);
            revenant_check(ours.maximumOutputPacketSize == apple.maximumOutputPacketSize && apple.maximumOutputPacketSize > 0, "maximumOutputPacketSize is the encoder's, as Apple's",
                           [NSString stringWithFormat:@"apple %ld ours %ld", (long)apple.maximumOutputPacketSize, (long)ours.maximumOutputPacketSize]);
            revenant_check([ours.applicableEncodeBitRates isEqualToArray:apple.applicableEncodeBitRates] && apple.applicableEncodeBitRates.count > 0,
                           "applicableEncodeBitRates lists the rates Apple lists",
                           [NSString stringWithFormat:@"apple %@ ours %@", apple.applicableEncodeBitRates, ours.applicableEncodeBitRates]);
            revenant_check([ours.availableEncodeBitRates isEqualToArray:apple.availableEncodeBitRates] && apple.availableEncodeBitRates.count > 0,
                           "availableEncodeBitRates lists the rates Apple lists", @"the lists differ");
            revenant_check([ours.applicableEncodeSampleRates isEqualToArray:apple.applicableEncodeSampleRates] && apple.applicableEncodeSampleRates.count > 0,
                           "applicableEncodeSampleRates lists the rates Apple lists", @"the lists differ");
            revenant_check([ours.availableEncodeSampleRates isEqualToArray:apple.availableEncodeSampleRates] && apple.availableEncodeSampleRates.count > 0,
                           "availableEncodeSampleRates lists the rates Apple lists", @"the lists differ");
            revenant_check([ours.availableEncodeChannelLayoutTags isEqualToArray:apple.availableEncodeChannelLayoutTags] && apple.availableEncodeChannelLayoutTags.count > 0,
                           "availableEncodeChannelLayoutTags lists the tags Apple lists", @"the lists differ");

            revenant_check([ours.bitRateStrategy isEqualToString:apple.bitRateStrategy] && apple.bitRateStrategy.length > 0,
                           "bitRateStrategy defaults to Apple's strategy", [NSString stringWithFormat:@"apple %@ ours %@", apple.bitRateStrategy, ours.bitRateStrategy]);
            NSArray<NSString *> *strategies = @[AVAudioBitRateStrategy_Constant, AVAudioBitRateStrategy_Variable];
            for (NSString *strategy in strategies) {
                AVAudioConverter *appleStrategy = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
                RevenantUnderTestAVAudioConverter *oursStrategy = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:aac];
                appleStrategy.bitRate = 64000;
                oursStrategy.bitRate = 64000;
                appleStrategy.bitRateStrategy = strategy;
                oursStrategy.bitRateStrategy = strategy;
                NSData *expectedBits = revenant_encode(appleStrategy, tone, aac, &error);
                NSData *actualBits = revenant_encode(oursStrategy, tone, aac, &error);
                revenant_check([actualBits isEqualToData:expectedBits] && [oursStrategy.bitRateStrategy isEqualToString:strategy],
                               [[NSString stringWithFormat:@"the %@ strategy encodes as Apple's", strategy] UTF8String],
                               [NSString stringWithFormat:@"apple %lu bytes ours %lu bytes", (unsigned long)expectedBits.length, (unsigned long)actualBits.length]);
            }
        }

        {
            AVAudioFormat *source44 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:44100 interleaved:NO channelLayout:mono];
            AVAudioFormat *target48 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:48000 interleaved:NO channelLayout:mono];
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 4410, 0.5);
            AVAudioConverterPrimeMethod methods[3] = {AVAudioConverterPrimeMethod_Pre, AVAudioConverterPrimeMethod_Normal, AVAudioConverterPrimeMethod_None};
            for (int m = 0; m < 3; m++) {
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                apple.primeMethod = methods[m];
                ours.primeMethod = methods[m];
                AVAudioConverterPrimeInfo info = {.leadingFrames = 32, .trailingFrames = 64};
                apple.primeInfo = info;
                ours.primeInfo = info;
                AVAudioPCMBuffer *expected = revenant_convert_block(apple, target48, tone, 4800, &error);
                AVAudioPCMBuffer *actual = revenant_convert_block(ours, target48, tone, 4800, &error);
                double difference = revenant_max_difference(expected, actual);
                revenant_check(difference < 1e-6, [[NSString stringWithFormat:@"prime method %ld resamples as Apple does", (long)methods[m]] UTF8String],
                               [NSString stringWithFormat:@"largest sample difference %g", difference]);
            }
            for (int q = 0; q < 2; q++) {
                NSInteger quality = q == 0 ? AVAudioQualityMin : AVAudioQualityMax;
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                apple.sampleRateConverterQuality = quality;
                ours.sampleRateConverterQuality = quality;
                AVAudioPCMBuffer *expected = revenant_convert_block(apple, target48, tone, 4800, &error);
                AVAudioPCMBuffer *actual = revenant_convert_block(ours, target48, tone, 4800, &error);
                double difference = revenant_max_difference(expected, actual);
                revenant_check(difference < 1e-6, [[NSString stringWithFormat:@"sample rate quality %ld resamples as Apple does", (long)quality] UTF8String],
                               [NSString stringWithFormat:@"largest sample difference %g", difference]);
            }
        }
    }
    return revenant_finish();
}
