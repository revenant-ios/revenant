#import "RevenantAVAudioBuffer.h"

@implementation AVAudioCompressedBuffer {
    AVAudioPacketCount _packetCapacity;
    AVAudioPacketCount _packetCount;
    NSInteger _maximumPacketSize;
    AudioStreamPacketDescription *_packetDescriptions;
}

- (instancetype)initWithFormat:(AVAudioFormat *)format packetCapacity:(AVAudioPacketCount)packetCapacity maximumPacketSize:(NSInteger)maximumPacketSize
{
    if (!format || packetCapacity == 0 || maximumPacketSize <= 0)
        return nil;
    UInt64 byteCapacity = (UInt64)packetCapacity * (UInt64)maximumPacketSize;
    if (byteCapacity > UINT32_MAX)
        return nil;
    if ((self = [super init])) {
        const AudioStreamBasicDescription *asbd = [format streamDescription];
        AudioBufferList *list = calloc(1, offsetof(AudioBufferList, mBuffers) + sizeof(AudioBuffer));
        list->mNumberBuffers = 1;
        list->mBuffers[0].mNumberChannels = [format channelCount];
        list->mBuffers[0].mDataByteSize = 0;
        list->mBuffers[0].mData = calloc(1, (size_t)byteCapacity);
        if (asbd->mBytesPerPacket == 0)
            _packetDescriptions = calloc(packetCapacity, sizeof(AudioStreamPacketDescription));

        RevenantAudioBufferImpl *impl = [self revenant_allocate];
        [self revenant_setFormat:format];
        impl->bufferList = list;
        impl->frameCapacity = 0;
        impl->frameLength = 0;
        impl->stride = 1;
        impl->bytesPerFramePerBuffer = 1;
        _packetCapacity = packetCapacity;
        _maximumPacketSize = maximumPacketSize;
    }
    return self;
}

- (void)dealloc
{
    free(_packetDescriptions);
}

- (AVAudioPacketCount)packetCapacity
{
    return _packetCapacity;
}

- (AVAudioPacketCount)packetCount
{
    return _packetCount;
}

- (void)setPacketCount:(AVAudioPacketCount)packetCount
{
    if (packetCount > _packetCapacity)
        [NSException raise:NSInvalidArgumentException format:@"packetCount %u exceeds packetCapacity %u", (unsigned)packetCount, (unsigned)_packetCapacity];
    _packetCount = packetCount;
}

- (NSInteger)maximumPacketSize
{
    return _maximumPacketSize;
}

- (void *)data
{
    return [self mutableAudioBufferList]->mBuffers[0].mData;
}

- (uint32_t)byteCapacity
{
    return (uint32_t)(_packetCapacity * _maximumPacketSize);
}

- (uint32_t)byteLength
{
    return [self mutableAudioBufferList]->mBuffers[0].mDataByteSize;
}

- (void)setByteLength:(uint32_t)byteLength
{
    if (byteLength > self.byteCapacity)
        [NSException raise:NSInvalidArgumentException format:@"byteLength %u exceeds byteCapacity %u", (unsigned)byteLength, (unsigned)self.byteCapacity];
    [self mutableAudioBufferList]->mBuffers[0].mDataByteSize = byteLength;
}

- (AudioStreamPacketDescription *)packetDescriptions
{
    return _packetDescriptions;
}

@end
