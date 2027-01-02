#import <AVFAudio/AVAudioConverter.h>
#import <AVFAudio/AVAudioFormat.h>
#import <AVFAudio/AVAudioBuffer.h>
#import <AVFAudio/AVAudioSettings.h>
#import <AudioToolbox/AudioToolbox.h>
#include "../revenant_impl.h"

NSString *const BACKPORT_IMPL(AVAudioBitRateStrategy_Constant) = @"AVAudioBitRateStrategy_Constant";
NSString *const BACKPORT_IMPL(AVAudioBitRateStrategy_LongTermAverage) = @"AVAudioBitRateStrategy_LongTermAverage";
NSString *const BACKPORT_IMPL(AVAudioBitRateStrategy_VariableConstrained) = @"AVAudioBitRateStrategy_VariableConstrained";
NSString *const BACKPORT_IMPL(AVAudioBitRateStrategy_Variable) = @"AVAudioBitRateStrategy_Variable";
NSString *const BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Normal) = @"AVSampleRateConverterAlgorithm_Normal";
NSString *const BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Mastering) = @"AVSampleRateConverterAlgorithm_Mastering";
NSString *const BACKPORT_IMPL(AVSampleRateConverterAlgorithm_MinimumPhase) = @"AVSampleRateConverterAlgorithm_MinimumPhase";

static const OSStatus kRevenantConverterNoDataNow = 'noda';
static const OSStatus kRevenantConverterNoBuffer = -1;
static const uint32_t kRevenantDitherSeed = 0x2545F491u;

typedef struct {
    __unsafe_unretained AVAudioConverterInputBlock block;
    BOOL *ended;
    BOOL dither;
    double ditherStep;
    uint32_t *ditherState;
    AVAudioBuffer *__strong *held;
} RevenantConverterInputContext;

static double RevenantConverterUniform(uint32_t *state)
{
    uint32_t x = *state;
    x ^= x << 13;
    x ^= x >> 17;
    x ^= x << 5;
    *state = x;
    return (double)x / 4294967296.0;
}

static AVAudioPCMBuffer *RevenantConverterDithered(AVAudioPCMBuffer *source, uint32_t *state, double step)
{
    AVAudioFormat *format = source.format;
    AVAudioPCMBuffer *copy = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:source.frameLength];
    copy.frameLength = source.frameLength;
    const AudioBufferList *from = source.audioBufferList;
    AudioBufferList *to = copy.mutableAudioBufferList;
    BOOL doubles = format.commonFormat == AVAudioPCMFormatFloat64;
    for (UInt32 b = 0; b < to->mNumberBuffers; b++) {
        if (doubles) {
            size_t count = from->mBuffers[b].mDataByteSize / sizeof(double);
            const double *input = from->mBuffers[b].mData;
            double *output = to->mBuffers[b].mData;
            for (size_t i = 0; i < count; i++) {
                double first = RevenantConverterUniform(state);
                double second = RevenantConverterUniform(state);
                output[i] = input[i] + (first - second) * step;
            }
        } else {
            size_t count = from->mBuffers[b].mDataByteSize / sizeof(float);
            const float *input = from->mBuffers[b].mData;
            float *output = to->mBuffers[b].mData;
            for (size_t i = 0; i < count; i++) {
                double first = RevenantConverterUniform(state);
                double second = RevenantConverterUniform(state);
                output[i] = input[i] + (float)((first - second) * step);
            }
        }
    }
    return copy;
}

static OSStatus RevenantConverterInputProc(AudioConverterRef inConverter, UInt32 *ioNumberDataPackets, AudioBufferList *ioData,
                                          AudioStreamPacketDescription **outDataPacketDescription, void *inUserData)
{
    RevenantConverterInputContext *ctx = (RevenantConverterInputContext *)inUserData;
    if (*ctx->ended) {
        *ioNumberDataPackets = 0;
        return noErr;
    }
    AVAudioConverterInputStatus status = AVAudioConverterInputStatus_NoDataNow;
    AVAudioBuffer *buffer = ctx->block(*ioNumberDataPackets, &status);
    if (status == AVAudioConverterInputStatus_HaveData && buffer == nil) {
        *ioNumberDataPackets = 0;
        return kRevenantConverterNoBuffer;
    }
    if (status == AVAudioConverterInputStatus_HaveData) {
        UInt32 packets = [buffer isKindOfClass:[AVAudioCompressedBuffer class]] ? [(AVAudioCompressedBuffer *)buffer packetCount]
                                                                                : [(AVAudioPCMBuffer *)buffer frameLength];
        if (packets == 0) {
            *ctx->ended = YES;
            *ioNumberDataPackets = 0;
            return noErr;
        }
        if (ctx->dither && [buffer isKindOfClass:[AVAudioPCMBuffer class]])
            buffer = RevenantConverterDithered((AVAudioPCMBuffer *)buffer, ctx->ditherState, ctx->ditherStep);
        *ctx->held = buffer;
        AudioBufferList *source = buffer.mutableAudioBufferList;
        memcpy(ioData, source, sizeof(AudioBufferList) + (source->mNumberBuffers - 1) * sizeof(AudioBuffer));
        if ([buffer isKindOfClass:[AVAudioCompressedBuffer class]]) {
            AVAudioCompressedBuffer *compressed = (AVAudioCompressedBuffer *)buffer;
            *ioNumberDataPackets = compressed.packetCount;
            if (outDataPacketDescription)
                *outDataPacketDescription = compressed.packetDescriptions;
        } else {
            *ioNumberDataPackets = [(AVAudioPCMBuffer *)buffer frameLength];
            if (outDataPacketDescription)
                *outDataPacketDescription = NULL;
        }
        return noErr;
    }
    *ioNumberDataPackets = 0;
    if (status == AVAudioConverterInputStatus_EndOfStream) {
        *ctx->ended = YES;
        return noErr;
    }
    return kRevenantConverterNoDataNow;
}

static NSData *RevenantConverterProperty(AudioConverterRef converter, AudioConverterPropertyID property)
{
    UInt32 size = 0;
    Boolean writable = NO;
    if (AudioConverterGetPropertyInfo(converter, property, &size, &writable) != noErr || size == 0)
        return nil;
    NSMutableData *data = [NSMutableData dataWithLength:size];
    UInt32 read = size;
    if (AudioConverterGetProperty(converter, property, &read, data.mutableBytes) != noErr)
        return nil;
    data.length = read;
    return data;
}

static NSArray<NSNumber *> *RevenantConverterRates(AudioConverterRef converter, AudioConverterPropertyID property)
{
    NSData *data = RevenantConverterProperty(converter, property);
    if (!data)
        return nil;
    const AudioValueRange *ranges = data.bytes;
    NSMutableArray<NSNumber *> *values = [NSMutableArray arrayWithCapacity:data.length / sizeof(AudioValueRange)];
    for (NSUInteger i = 0; i < data.length / sizeof(AudioValueRange); i++)
        [values addObject:@((NSInteger)ranges[i].mMinimum)];
    return values;
}

static void RevenantConverterSetLayout(AudioConverterRef converter, AudioConverterPropertyID property, AVAudioChannelLayout *channelLayout)
{
    const AudioChannelLayout *layout = channelLayout.layout;
    if (!layout)
        return;
    UInt32 descriptions = layout->mNumberChannelDescriptions;
    UInt32 size = sizeof(AudioChannelLayout) + (descriptions > 1 ? descriptions - 1 : 0) * sizeof(AudioChannelDescription);
    AudioConverterSetProperty(converter, property, size, layout);
}

static NSString *RevenantStrategyName(UInt32 mode)
{
    switch (mode) {
        case kAudioCodecBitRateControlMode_Constant: return BACKPORT_IMPL(AVAudioBitRateStrategy_Constant);
        case kAudioCodecBitRateControlMode_LongTermAverage: return BACKPORT_IMPL(AVAudioBitRateStrategy_LongTermAverage);
        case kAudioCodecBitRateControlMode_VariableConstrained: return BACKPORT_IMPL(AVAudioBitRateStrategy_VariableConstrained);
        case kAudioCodecBitRateControlMode_Variable: return BACKPORT_IMPL(AVAudioBitRateStrategy_Variable);
        default: return nil;
    }
}

static BOOL RevenantStrategyMode(NSString *name, UInt32 *mode)
{
    if ([name isEqualToString:BACKPORT_IMPL(AVAudioBitRateStrategy_Constant)]) *mode = kAudioCodecBitRateControlMode_Constant;
    else if ([name isEqualToString:BACKPORT_IMPL(AVAudioBitRateStrategy_LongTermAverage)]) *mode = kAudioCodecBitRateControlMode_LongTermAverage;
    else if ([name isEqualToString:BACKPORT_IMPL(AVAudioBitRateStrategy_VariableConstrained)]) *mode = kAudioCodecBitRateControlMode_VariableConstrained;
    else if ([name isEqualToString:BACKPORT_IMPL(AVAudioBitRateStrategy_Variable)]) *mode = kAudioCodecBitRateControlMode_Variable;
    else return NO;
    return YES;
}

@implementation AVAudioConverter {
    AudioConverterRef _revenant_converter;
    AVAudioFormat *_revenant_inputFormat;
    AVAudioFormat *_revenant_outputFormat;
    NSArray<NSNumber *> *_revenant_channelMap;
    AVAudioBuffer *_revenant_held;
    BOOL _revenant_ended;
    NSString *_revenant_sampleRateConverterAlgorithm;
    BOOL _revenant_downmix;
    BOOL _revenant_dither;
    uint32_t _revenant_ditherState;
    NSInteger _revenant_sampleRateConverterQuality;
    AVAudioConverterPrimeMethod _revenant_primeMethod;
    AVAudioConverterPrimeInfo _revenant_primeInfo;
}

- (instancetype)initFromFormat:(AVAudioFormat *)fromFormat toFormat:(AVAudioFormat *)toFormat
{
    if ((self = [super init])) {
        AudioConverterRef converter = NULL;
        OSStatus status = AudioConverterNew([fromFormat streamDescription], [toFormat streamDescription], &converter);
        if (status != noErr)
            return nil;
        RevenantConverterSetLayout(converter, kAudioConverterInputChannelLayout, fromFormat.channelLayout);
        RevenantConverterSetLayout(converter, kAudioConverterOutputChannelLayout, toFormat.channelLayout);
        _revenant_converter = converter;
        _revenant_inputFormat = fromFormat;
        _revenant_outputFormat = toFormat;
        _revenant_primeMethod = AVAudioConverterPrimeMethod_Normal;
        _revenant_ditherState = kRevenantDitherSeed;
        _revenant_sampleRateConverterAlgorithm = BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Normal);
    }
    return self;
}

- (void)dealloc
{
    if (_revenant_converter)
        AudioConverterDispose(_revenant_converter);
}

- (void)reset
{
    AudioConverterReset(_revenant_converter);
    _revenant_held = nil;
    _revenant_ended = NO;
}

- (AVAudioFormat *)inputFormat
{
    return _revenant_inputFormat;
}

- (AVAudioFormat *)outputFormat
{
    return _revenant_outputFormat;
}

- (NSArray<NSNumber *> *)channelMap
{
    return _revenant_channelMap;
}

- (void)setChannelMap:(NSArray<NSNumber *> *)channelMap
{
    _revenant_channelMap = [channelMap copy];
    NSUInteger count = channelMap.count;
    SInt32 *map = malloc(count * sizeof(SInt32));
    for (NSUInteger i = 0; i < count; i++)
        map[i] = [channelMap[i] intValue];
    AudioConverterSetProperty(_revenant_converter, kAudioConverterChannelMap, (UInt32)(count * sizeof(SInt32)), map);
    free(map);
}

- (NSData *)magicCookie
{
    return RevenantConverterProperty(_revenant_converter, kAudioConverterCompressionMagicCookie);
}

- (void)setMagicCookie:(NSData *)magicCookie
{
    if (magicCookie.length)
        AudioConverterSetProperty(_revenant_converter, kAudioConverterDecompressionMagicCookie, (UInt32)magicCookie.length, magicCookie.bytes);
}

- (BOOL)downmix
{
    return _revenant_downmix;
}

- (void)setDownmix:(BOOL)downmix
{
    _revenant_downmix = downmix;
    UInt32 value = downmix ? 1 : 0;
    AudioConverterSetProperty(_revenant_converter, kAudioConverterPropertyPerformDownmix, sizeof(value), &value);
}

- (BOOL)dither
{
    return _revenant_dither;
}

- (void)setDither:(BOOL)dither
{
    _revenant_dither = dither;
}

- (NSInteger)sampleRateConverterQuality
{
    return _revenant_sampleRateConverterQuality;
}

- (void)setSampleRateConverterQuality:(NSInteger)sampleRateConverterQuality
{
    _revenant_sampleRateConverterQuality = sampleRateConverterQuality;
    UInt32 value = (UInt32)sampleRateConverterQuality;
    AudioConverterSetProperty(_revenant_converter, kAudioConverterSampleRateConverterQuality, sizeof(value), &value);
}

- (NSString *)sampleRateConverterAlgorithm
{
    UInt32 code = 0;
    UInt32 size = sizeof(code);
    if (AudioConverterGetProperty(_revenant_converter, kAudioConverterSampleRateConverterComplexity, &size, &code) != noErr)
        return _revenant_sampleRateConverterAlgorithm;
    switch (code) {
        case 'norm': return BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Normal);
        case 'bats': return BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Mastering);
        case 'minp': return BACKPORT_IMPL(AVSampleRateConverterAlgorithm_MinimumPhase);
        default: return nil;
    }
}

- (void)setSampleRateConverterAlgorithm:(NSString *)sampleRateConverterAlgorithm
{
    UInt32 code = 0;
    if (!sampleRateConverterAlgorithm)
        code = 'bats';
    else if ([sampleRateConverterAlgorithm isEqualToString:BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Normal)])
        code = 'norm';
    else if ([sampleRateConverterAlgorithm isEqualToString:BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Mastering)])
        code = 'bats';
    else if ([sampleRateConverterAlgorithm isEqualToString:BACKPORT_IMPL(AVSampleRateConverterAlgorithm_MinimumPhase)])
        code = 'minp';
    else
        return;
    _revenant_sampleRateConverterAlgorithm = code == 'norm' ? BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Normal)
                                           : code == 'minp' ? BACKPORT_IMPL(AVSampleRateConverterAlgorithm_MinimumPhase)
                                           : BACKPORT_IMPL(AVSampleRateConverterAlgorithm_Mastering);
    AudioConverterSetProperty(_revenant_converter, kAudioConverterSampleRateConverterComplexity, sizeof(code), &code);
}

- (AVAudioConverterPrimeMethod)primeMethod
{
    return _revenant_primeMethod;
}

- (void)setPrimeMethod:(AVAudioConverterPrimeMethod)primeMethod
{
    _revenant_primeMethod = primeMethod;
    UInt32 value = (UInt32)primeMethod;
    AudioConverterSetProperty(_revenant_converter, kAudioConverterPrimeMethod, sizeof(value), &value);
}

- (AVAudioConverterPrimeInfo)primeInfo
{
    return _revenant_primeInfo;
}

- (void)setPrimeInfo:(AVAudioConverterPrimeInfo)primeInfo
{
    _revenant_primeInfo = primeInfo;
    AudioConverterPrimeInfo real = {.leadingFrames = primeInfo.leadingFrames, .trailingFrames = primeInfo.trailingFrames};
    AudioConverterSetProperty(_revenant_converter, kAudioConverterPrimeInfo, sizeof(real), &real);
}

- (BOOL)revenant_ditherApplies
{
    if (!_revenant_dither)
        return NO;
    AVAudioCommonFormat input = _revenant_inputFormat.commonFormat;
    AVAudioCommonFormat output = _revenant_outputFormat.commonFormat;
    return (input == AVAudioPCMFormatFloat32 || input == AVAudioPCMFormatFloat64) && (output == AVAudioPCMFormatInt16 || output == AVAudioPCMFormatInt32);
}

- (double)revenant_ditherStep
{
    return ldexp(1.0, 1 - (int)_revenant_outputFormat.streamDescription->mBitsPerChannel);
}

- (BOOL)convertToBuffer:(AVAudioPCMBuffer *)outputBuffer fromBuffer:(const AVAudioPCMBuffer *)inputBuffer error:(NSError **)outError
{
    AVAudioPCMBuffer *source = (AVAudioPCMBuffer *)inputBuffer;
    if ([self revenant_ditherApplies])
        source = RevenantConverterDithered(source, &_revenant_ditherState, [self revenant_ditherStep]);
    _revenant_held = source;
    [outputBuffer setFrameLength:[source frameLength]];
    OSStatus status = AudioConverterConvertComplexBuffer(_revenant_converter, [source frameLength],
                                                          [source audioBufferList], [outputBuffer mutableAudioBufferList]);
    if (status != noErr) {
        if (outError)
            *outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
        return NO;
    }
    return YES;
}

- (AVAudioConverterOutputStatus)convertToBuffer:(AVAudioBuffer *)outputBuffer error:(NSError **)outError withInputFromBlock:(NS_NOESCAPE AVAudioConverterInputBlock)inputBlock
{
    RevenantConverterInputContext ctx = {.block = inputBlock, .ended = &_revenant_ended, .dither = [self revenant_ditherApplies],
                                         .ditherStep = [self revenant_ditherStep], .ditherState = &_revenant_ditherState, .held = &_revenant_held};
    OSStatus status;
    UInt32 packetCount;
    if ([outputBuffer isKindOfClass:[AVAudioCompressedBuffer class]]) {
        AVAudioCompressedBuffer *compressed = (AVAudioCompressedBuffer *)outputBuffer;
        packetCount = compressed.packetCapacity;
        AudioBufferList list = {.mNumberBuffers = 1};
        list.mBuffers[0].mNumberChannels = compressed.format.channelCount;
        list.mBuffers[0].mDataByteSize = compressed.packetCapacity * (UInt32)compressed.maximumPacketSize;
        list.mBuffers[0].mData = compressed.data;
        status = AudioConverterFillComplexBuffer(_revenant_converter, RevenantConverterInputProc, &ctx, &packetCount, &list, compressed.packetDescriptions);
        compressed.packetCount = packetCount;
        compressed.byteLength = list.mBuffers[0].mDataByteSize;
    } else {
        AVAudioPCMBuffer *pcmOutput = (AVAudioPCMBuffer *)outputBuffer;
        packetCount = [pcmOutput frameCapacity];
        [pcmOutput setFrameLength:packetCount];
        status = AudioConverterFillComplexBuffer(_revenant_converter, RevenantConverterInputProc, &ctx, &packetCount,
                                                  [pcmOutput mutableAudioBufferList], NULL);
        if (status == noErr || status == kRevenantConverterNoDataNow)
            [pcmOutput setFrameLength:packetCount];
    }
    if (status != noErr && status != kRevenantConverterNoDataNow) {
        if (outError)
            *outError = [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:nil];
        return AVAudioConverterOutputStatus_Error;
    }
    if (_revenant_ended && packetCount == 0)
        return AVAudioConverterOutputStatus_EndOfStream;
    if (status == kRevenantConverterNoDataNow)
        return AVAudioConverterOutputStatus_InputRanDry;
    return AVAudioConverterOutputStatus_HaveData;
}

@end

@implementation AVAudioConverter (Encoding)

- (NSInteger)bitRate
{
    UInt32 value = 0;
    UInt32 size = sizeof(value);
    if (AudioConverterGetProperty(_revenant_converter, kAudioConverterEncodeBitRate, &size, &value) != noErr)
        return 0;
    return value;
}

- (void)setBitRate:(NSInteger)bitRate
{
    UInt32 value = (UInt32)bitRate;
    AudioConverterSetProperty(_revenant_converter, kAudioConverterEncodeBitRate, sizeof(value), &value);
}

- (NSString *)bitRateStrategy
{
    UInt32 mode = 0;
    UInt32 size = sizeof(mode);
    if (AudioConverterGetProperty(_revenant_converter, kAudioCodecPropertyBitRateControlMode, &size, &mode) != noErr)
        return nil;
    return RevenantStrategyName(mode);
}

- (void)setBitRateStrategy:(NSString *)bitRateStrategy
{
    UInt32 mode = 0;
    if (!RevenantStrategyMode(bitRateStrategy, &mode))
        return;
    AudioConverterSetProperty(_revenant_converter, kAudioCodecPropertyBitRateControlMode, sizeof(mode), &mode);
}

- (NSInteger)maximumOutputPacketSize
{
    UInt32 value = 0;
    UInt32 size = sizeof(value);
    if (AudioConverterGetProperty(_revenant_converter, kAudioConverterPropertyMaximumOutputPacketSize, &size, &value) != noErr)
        return 0;
    return value;
}

- (NSArray<NSNumber *> *)availableEncodeBitRates
{
    return RevenantConverterRates(_revenant_converter, kAudioConverterAvailableEncodeBitRates);
}

- (NSArray<NSNumber *> *)applicableEncodeBitRates
{
    return RevenantConverterRates(_revenant_converter, kAudioConverterApplicableEncodeBitRates);
}

- (NSArray<NSNumber *> *)availableEncodeSampleRates
{
    return RevenantConverterRates(_revenant_converter, kAudioConverterAvailableEncodeSampleRates);
}

- (NSArray<NSNumber *> *)applicableEncodeSampleRates
{
    return RevenantConverterRates(_revenant_converter, kAudioConverterApplicableEncodeSampleRates);
}

- (NSArray<NSNumber *> *)availableEncodeChannelLayoutTags
{
    NSData *data = RevenantConverterProperty(_revenant_converter, kAudioConverterAvailableEncodeChannelLayoutTags);
    if (!data)
        return nil;
    const AudioChannelLayoutTag *tags = data.bytes;
    NSMutableArray<NSNumber *> *values = [NSMutableArray arrayWithCapacity:data.length / sizeof(AudioChannelLayoutTag)];
    for (NSUInteger i = 0; i < data.length / sizeof(AudioChannelLayoutTag); i++)
        [values addObject:@(tags[i])];
    return values;
}

@end
