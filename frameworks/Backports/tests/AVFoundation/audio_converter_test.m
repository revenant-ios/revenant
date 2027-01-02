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
- (void)reset;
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

static AVAudioCompressedBuffer *revenant_encode_buffer(id converter, AVAudioPCMBuffer *input, AVAudioFormat *format, NSError **error)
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
    return packets;
}

static NSData *revenant_encode(id converter, AVAudioPCMBuffer *input, AVAudioFormat *format, NSError **error)
{
    AVAudioCompressedBuffer *packets = revenant_encode_buffer(converter, input, format, error);
    return [NSData dataWithBytes:packets.data length:packets.byteLength];
}

static AVAudioPCMBuffer *revenant_tone64(double rate, AVAudioChannelLayout *layout, BOOL interleaved, AVAudioFrameCount frames, double amplitude)
{
    AVAudioFormat *format = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat64 sampleRate:rate interleaved:interleaved channelLayout:layout];
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:frames];
    buffer.frameLength = frames;
    AVAudioChannelCount channels = format.channelCount;
    AudioBufferList *list = buffer.mutableAudioBufferList;
    for (AVAudioChannelCount channel = 0; channel < channels; channel++) {
        for (AVAudioFrameCount i = 0; i < frames; i++) {
            double value = amplitude * sin(2 * M_PI * 1000.0 * (channel + 1) * i / rate);
            if (interleaved)
                ((double *)list->mBuffers[0].mData)[i * channels + channel] = value;
            else
                ((double *)list->mBuffers[channel].mData)[i] = value;
        }
    }
    return buffer;
}

static void revenant_append_buffers(NSMutableData *samples, AVAudioPCMBuffer *buffer)
{
    const AudioBufferList *list = buffer.audioBufferList;
    for (UInt32 i = 0; i < list->mNumberBuffers; i++)
        [samples appendBytes:list->mBuffers[i].mData length:list->mBuffers[i].mDataByteSize];
}

static NSMutableData *revenant_drain(id converter, AVAudioFormat *outputFormat, NSArray *script, AVAudioFrameCount capacity, NSMutableArray<NSNumber *> *statuses, NSError **error)
{
    NSMutableData *samples = [NSMutableData data];
    __block NSUInteger cursor = 0;
    for (NSUInteger call = 0; call < 100000; call++) {
        BOOL finished = NO;
        NSError *callError = nil;
        @autoreleasepool {
            AVAudioPCMBuffer *output = [[AVAudioPCMBuffer alloc] initWithPCMFormat:outputFormat frameCapacity:capacity];
            AVAudioConverterOutputStatus status = [converter convertToBuffer:output error:&callError withInputFromBlock:^AVAudioBuffer *(AVAudioPacketCount count, AVAudioConverterInputStatus *inputStatus) {
                if (cursor >= script.count) {
                    *inputStatus = AVAudioConverterInputStatus_EndOfStream;
                    return nil;
                }
                id item = script[cursor++];
                if ([item isKindOfClass:[NSNull class]]) {
                    *inputStatus = AVAudioConverterInputStatus_HaveData;
                    return nil;
                }
                if ([item isKindOfClass:[NSNumber class]]) {
                    *inputStatus = (AVAudioConverterInputStatus)[item integerValue];
                    return nil;
                }
                *inputStatus = AVAudioConverterInputStatus_HaveData;
                if ([item isKindOfClass:[NSArray class]])
                    return [[item firstObject] copy];
                return item;
            }];
            [statuses addObject:@(status)];
            revenant_append_buffers(samples, output);
            finished = status == AVAudioConverterOutputStatus_EndOfStream || status == AVAudioConverterOutputStatus_Error;
        }
        if (callError && error)
            *error = callError;
        if (finished)
            break;
    }
    return samples;
}

static double revenant_bytes_difference(NSData *a, NSData *b, AVAudioCommonFormat format)
{
    if (a.length != b.length)
        return INFINITY;
    double worst = 0;
    if (format == AVAudioPCMFormatInt16) {
        const int16_t *x = a.bytes, *y = b.bytes;
        for (NSUInteger i = 0; i < a.length / sizeof(int16_t); i++)
            worst = fmax(worst, fabs((double)x[i] - (double)y[i]));
    } else if (format == AVAudioPCMFormatFloat64) {
        const double *x = a.bytes, *y = b.bytes;
        for (NSUInteger i = 0; i < a.length / sizeof(double); i++)
            worst = fmax(worst, fabs(x[i] - y[i]));
    } else {
        const float *x = a.bytes, *y = b.bytes;
        for (NSUInteger i = 0; i < a.length / sizeof(float); i++)
            worst = fmax(worst, fabs((double)x[i] - (double)y[i]));
    }
    return worst;
}

static BOOL revenant_same_string(NSString *a, NSString *b)
{
    return a == nil ? b == nil : [a isEqualToString:b];
}

static BOOL revenant_same_statuses(NSArray *a, NSArray *b)
{
    return [a isEqualToArray:b];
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
            revenant_check(appleBits.length > 0 && labs((long)appleBits.length - (long)oursBits.length) <= 2,
                           "AAC encoding gives Apple's packet size, within two bytes (Apple's own encoder varies by a byte between processes)",
                           [NSString stringWithFormat:@"apple %lu bytes ours %lu bytes", (unsigned long)appleBits.length, (unsigned long)oursBits.length]);
            revenant_check(ours.magicCookie.length > 0 && ours.magicCookie.length == apple.magicCookie.length, "the encoder's magic cookie has Apple's length",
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
                revenant_check(labs((long)actualBits.length - (long)expectedBits.length) <= 2 && expectedBits.length > 0 && [oursStrategy.bitRateStrategy isEqualToString:strategy],
                               [[NSString stringWithFormat:@"the %@ strategy encodes to Apple's size, within two bytes", strategy] UTF8String],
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
        {
            AVAudioFormat *source44 = monoFloat;
            AVAudioFormat *target48 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16 sampleRate:48000 interleaved:NO channelLayout:mono];
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 44100, 0.5);
            for (int dither = 0; dither < 2; dither++) {
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:source44 toFormat:target48];
                apple.dither = dither;
                ours.dither = dither;
                NSMutableArray<NSNumber *> *appleStatuses = [NSMutableArray array];
                NSMutableArray<NSNumber *> *oursStatuses = [NSMutableArray array];
                NSArray *script = @[@[tone]];
                NSMutableData *expected = revenant_drain(apple, target48, script, 256, appleStatuses, &error);
                NSMutableData *actual = revenant_drain(ours, target48, script, 256, oursStatuses, &error);
                double difference = revenant_bytes_difference(expected, actual, AVAudioPCMFormatInt16);
                revenant_check(revenant_same_statuses(appleStatuses, oursStatuses) && expected.length > 2 * 40000 && difference <= (dither ? 16 : 1),
                               dither ? "a buffer handed over in one call stays valid in the next, with dither and resampling" : "a buffer handed over in one call stays valid in the next, with resampling",
                               [NSString stringWithFormat:@"statuses %@ / %@, %lu and %lu bytes, largest difference %g", appleStatuses, oursStatuses,
                                                          (unsigned long)expected.length, (unsigned long)actual.length, difference]);
            }
        }

        for (int interleaved = 0; interleaved < 2; interleaved++) {
            AVAudioFormat *source = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat64 sampleRate:44100 interleaved:interleaved channelLayout:stereo];
            AVAudioFormat *target = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16 sampleRate:44100 interleaved:interleaved channelLayout:stereo];
            AVAudioPCMBuffer *input = revenant_tone64(44100, stereo, interleaved, 4096, 0.5);
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:source toFormat:target];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:source toFormat:target];
            apple.dither = YES;
            ours.dither = YES;
            AVAudioPCMBuffer *expected = [[AVAudioPCMBuffer alloc] initWithPCMFormat:target frameCapacity:4096];
            AVAudioPCMBuffer *actual = [[AVAudioPCMBuffer alloc] initWithPCMFormat:target frameCapacity:4096];
            BOOL appleOK = [apple convertToBuffer:expected fromBuffer:input error:&error];
            BOOL oursOK = [ours convertToBuffer:actual fromBuffer:input error:&error];
            NSMutableData *expectedBytes = [NSMutableData data];
            NSMutableData *actualBytes = [NSMutableData data];
            revenant_append_buffers(expectedBytes, expected);
            revenant_append_buffers(actualBytes, actual);
            double difference = revenant_bytes_difference(expectedBytes, actualBytes, AVAudioPCMFormatInt16);
            revenant_check(appleOK && oursOK && difference <= 16 && expectedBytes.length > 0,
                           interleaved ? "Float64 interleaved input with dither converts as Apple does" : "Float64 non-interleaved input with dither converts as Apple does",
                           [NSString stringWithFormat:@"apple %d ours %d, %lu bytes, largest difference %g", appleOK, oursOK, (unsigned long)actualBytes.length, difference]);

            AVAudioPCMBuffer *silence = revenant_tone64(44100, stereo, interleaved, 4096, 0.0);
            AVAudioPCMBuffer *appleSilence = [[AVAudioPCMBuffer alloc] initWithPCMFormat:target frameCapacity:4096];
            AVAudioPCMBuffer *oursSilence = [[AVAudioPCMBuffer alloc] initWithPCMFormat:target frameCapacity:4096];
            [apple convertToBuffer:appleSilence fromBuffer:silence error:&error];
            [ours convertToBuffer:oursSilence fromBuffer:silence error:&error];
            NSMutableData *appleNoise = [NSMutableData data];
            NSMutableData *oursNoise = [NSMutableData data];
            revenant_append_buffers(appleNoise, appleSilence);
            revenant_append_buffers(oursNoise, oursSilence);
            NSUInteger appleNonZero = 0, oursNonZero = 0;
            const int16_t *appleSamples = appleNoise.bytes, *oursSamples = oursNoise.bytes;
            for (NSUInteger i = 0; i < appleNoise.length / sizeof(int16_t); i++) {
                appleNonZero += appleSamples[i] != 0;
                oursNonZero += oursSamples[i] != 0;
            }
            double share = fabs((double)oursNonZero - (double)appleNonZero) / (double)(appleNoise.length / sizeof(int16_t));
            revenant_check(appleNonZero > 0 && oursNonZero > 0 && share < 0.03,
                           interleaved ? "Float64 interleaved silence gets dither noise as Apple's does" : "Float64 non-interleaved silence gets dither noise as Apple's does",
                           [NSString stringWithFormat:@"apple %lu ours %lu nonzero samples", (unsigned long)appleNonZero, (unsigned long)oursNonZero]);
        }

        {
            AudioStreamBasicDescription description = {0};
            description.mFormatID = kAudioFormatMPEG4AAC;
            description.mSampleRate = 44100;
            description.mChannelsPerFrame = 1;
            description.mFramesPerPacket = 1024;
            AVAudioFormat *aacFormat = [[AVAudioFormat alloc] initWithStreamDescription:&description channelLayout:mono];
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 44100, 0.5);
            AVAudioConverter *encoder = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:aacFormat];
            encoder.bitRate = 64000;
            AVAudioCompressedBuffer *packets = revenant_encode_buffer(encoder, tone, aacFormat, &error);
            NSData *cookie = encoder.magicCookie;
            for (int withCookie = 0; withCookie < 2; withCookie++) {
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:aacFormat toFormat:monoFloat];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:aacFormat toFormat:monoFloat];
                if (withCookie) {
                    apple.magicCookie = cookie;
                    ours.magicCookie = cookie;
                }
                NSMutableArray<NSNumber *> *appleStatuses = [NSMutableArray array];
                NSMutableArray<NSNumber *> *oursStatuses = [NSMutableArray array];
                NSMutableData *expected = revenant_drain(apple, monoFloat, @[packets], 4096, appleStatuses, &error);
                NSMutableData *actual = revenant_drain(ours, monoFloat, @[packets], 4096, oursStatuses, &error);
                double difference = revenant_bytes_difference(expected, actual, AVAudioPCMFormatFloat32);
                revenant_check(revenant_same_statuses(appleStatuses, oursStatuses) && expected.length >= 40000 * sizeof(float) && difference < 1e-5,
                               withCookie ? "AAC decoding with the magic cookie gives Apple's samples" : "AAC decoding without the magic cookie gives Apple's samples",
                               [NSString stringWithFormat:@"statuses %@ / %@, %lu and %lu bytes, largest difference %g", appleStatuses, oursStatuses,
                                                          (unsigned long)expected.length, (unsigned long)actual.length, difference]);
                revenant_check((apple.magicCookie == nil) == (ours.magicCookie == nil), "a decoder reads its magic cookie back as Apple's does",
                               [NSString stringWithFormat:@"apple %lu bytes ours %lu bytes", (unsigned long)apple.magicCookie.length, (unsigned long)ours.magicCookie.length]);
            }
        }

        {
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 1000, 0.5);
            NSArray *script = @[@(AVAudioConverterInputStatus_NoDataNow), @[tone], @(AVAudioConverterInputStatus_NoDataNow)];
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoFloat];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoFloat];
            NSMutableArray<NSNumber *> *appleStatuses = [NSMutableArray array];
            NSMutableArray<NSNumber *> *oursStatuses = [NSMutableArray array];
            NSMutableData *expected = revenant_drain(apple, monoFloat, script, 300, appleStatuses, &error);
            NSMutableData *actual = revenant_drain(ours, monoFloat, script, 300, oursStatuses, &error);
            double difference = revenant_bytes_difference(expected, actual, AVAudioPCMFormatFloat32);
            revenant_check(revenant_same_statuses(appleStatuses, oursStatuses) && difference < 1e-6 && [oursStatuses containsObject:@(AVAudioConverterOutputStatus_InputRanDry)]
                           && [oursStatuses containsObject:@(AVAudioConverterOutputStatus_EndOfStream)],
                           "a NoDataNow input block, then data, then end of stream, converts as Apple does",
                           [NSString stringWithFormat:@"statuses %@ / %@, largest difference %g", appleStatuses, oursStatuses, difference]);
        }

        {
            AVAudioFormat *target48 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:48000 interleaved:NO channelLayout:mono];
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 4410, 0.5);
            NSArray *script = @[@[tone]];
            AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
            RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
            NSMutableArray<NSNumber *> *statuses = [NSMutableArray array];
            NSMutableData *appleFirst = revenant_drain(apple, target48, script, 512, statuses, &error);
            NSMutableData *oursFirst = revenant_drain(ours, target48, script, 512, statuses, &error);
            [apple reset];
            [ours reset];
            NSMutableData *appleSecond = revenant_drain(apple, target48, script, 512, statuses, &error);
            NSMutableData *oursSecond = revenant_drain(ours, target48, script, 512, statuses, &error);
            double ownDifference = revenant_bytes_difference(oursFirst, oursSecond, AVAudioPCMFormatFloat32);
            double appleDifference = revenant_bytes_difference(appleSecond, oursSecond, AVAudioPCMFormatFloat32);
            revenant_check(ownDifference < 1e-6 && appleDifference < 1e-6 && oursFirst.length == oursSecond.length && oursFirst.length > 0,
                           "reset returns the converter to its first state, as Apple's does",
                           [NSString stringWithFormat:@"after reset: own difference %g, Apple difference %g, %lu bytes", ownDifference, appleDifference,
                                                      (unsigned long)oursSecond.length]);
        }
        {
            AVAudioFormat *target48 = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32 sampleRate:48000 interleaved:NO channelLayout:mono];
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 4410, 0.5);
            NSString *names[5] = {AVSampleRateConverterAlgorithm_Normal, AVSampleRateConverterAlgorithm_Mastering, AVSampleRateConverterAlgorithm_MinimumPhase, @"unknown-algorithm", nil};
            AVAudioConverter *freshApple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
            RevenantUnderTestAVAudioConverter *freshOurs = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
            revenant_check(revenant_same_string(freshApple.sampleRateConverterAlgorithm, freshOurs.sampleRateConverterAlgorithm)
                           && [freshOurs.sampleRateConverterAlgorithm isEqualToString:AVSampleRateConverterAlgorithm_Normal],
                           "the sample rate converter algorithm defaults to Normal, as Apple's does",
                           [NSString stringWithFormat:@"apple %@ ours %@", freshApple.sampleRateConverterAlgorithm, freshOurs.sampleRateConverterAlgorithm]);
            for (int i = 0; i < 5; i++) {
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:target48];
                apple.sampleRateConverterAlgorithm = names[i];
                ours.sampleRateConverterAlgorithm = names[i];
                AVAudioPCMBuffer *expected = revenant_convert_block(apple, target48, tone, 4800, &error);
                AVAudioPCMBuffer *actual = revenant_convert_block(ours, target48, tone, 4800, &error);
                double difference = revenant_max_difference(expected, actual);
                BOOL readback = revenant_same_string(apple.sampleRateConverterAlgorithm, ours.sampleRateConverterAlgorithm);
                revenant_check(readback && difference < 1e-6,
                               [[NSString stringWithFormat:@"the algorithm %@ reads back and resamples as Apple's does", names[i] ?: @"nil"] UTF8String],
                               [NSString stringWithFormat:@"readback apple %@ ours %@, largest difference %g", apple.sampleRateConverterAlgorithm, ours.sampleRateConverterAlgorithm, difference]);
            }
        }

        {
            AVAudioPCMBuffer *tone = revenant_tone(44100, mono, 1000, 0.5);
            AVAudioPCMBuffer *empty = [[AVAudioPCMBuffer alloc] initWithPCMFormat:monoFloat frameCapacity:10];
            empty.frameLength = 0;
            NSArray *scripts = @[@[empty, tone], @[[NSNull null], tone], @[tone, [NSNull null]]];
            NSArray *labels = @[@"an empty input buffer ends the stream, as Apple's does",
                                @"an input block that answers HaveData with no buffer fails, as Apple's does",
                                @"a HaveData with no buffer after data fails, as Apple's does"];
            for (NSUInteger i = 0; i < scripts.count; i++) {
                AVAudioConverter *apple = [[AVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoFloat];
                RevenantUnderTestAVAudioConverter *ours = [[RevenantUnderTestAVAudioConverter alloc] initFromFormat:monoFloat toFormat:monoFloat];
                NSMutableArray<NSNumber *> *appleStatuses = [NSMutableArray array];
                NSMutableArray<NSNumber *> *oursStatuses = [NSMutableArray array];
                NSMutableData *expected = revenant_drain(apple, monoFloat, scripts[i], 300, appleStatuses, &error);
                NSMutableData *actual = revenant_drain(ours, monoFloat, scripts[i], 300, oursStatuses, &error);
                double difference = revenant_bytes_difference(expected, actual, AVAudioPCMFormatFloat32);
                revenant_check(revenant_same_statuses(appleStatuses, oursStatuses) && expected.length == actual.length && difference < 1e-6,
                               [labels[i] UTF8String],
                               [NSString stringWithFormat:@"statuses %@ / %@, %lu and %lu bytes", appleStatuses, oursStatuses,
                                                          (unsigned long)expected.length, (unsigned long)actual.length]);
            }
        }
    }
    return revenant_finish();
}
