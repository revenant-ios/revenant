#import <AVFAudio/AVFAudio.h>
#import "check.h"

@interface RevenantUnderTestAVAudioCompressedBuffer : NSObject
@property (nonatomic, readonly) AVAudioFormat *format;
@property (nonatomic, readonly) AudioBufferList *mutableAudioBufferList;
@property (nonatomic, readonly) AVAudioPacketCount packetCapacity;
@property (nonatomic) AVAudioPacketCount packetCount;
@property (nonatomic, readonly) NSInteger maximumPacketSize;
@property (nonatomic, readonly) void *data;
@property (nonatomic, readonly) uint32_t byteCapacity;
@property (nonatomic) uint32_t byteLength;
@property (nonatomic, readonly) AudioStreamPacketDescription *packetDescriptions;
- (instancetype)initWithFormat:(AVAudioFormat *)format packetCapacity:(AVAudioPacketCount)packetCapacity maximumPacketSize:(NSInteger)maximumPacketSize;
@end

int main(int argc, char **argv)
{
    @autoreleasepool {
        AudioStreamBasicDescription description = {0};
        description.mFormatID = kAudioFormatMPEG4AAC;
        description.mSampleRate = 44100;
        description.mChannelsPerFrame = 2;
        description.mFramesPerPacket = 1024;
        AVAudioFormat *aac = [[AVAudioFormat alloc] initWithStreamDescription:&description channelLayout:[AVAudioChannelLayout layoutWithLayoutTag:kAudioChannelLayoutTag_Stereo]];

        AVAudioCompressedBuffer *apple = [[AVAudioCompressedBuffer alloc] initWithFormat:aac packetCapacity:8 maximumPacketSize:1536];
        RevenantUnderTestAVAudioCompressedBuffer *ours = [[RevenantUnderTestAVAudioCompressedBuffer alloc] initWithFormat:aac packetCapacity:8 maximumPacketSize:1536];

        revenant_check(apple != nil && ours != nil, "the compressed buffer initialises", @"a buffer is nil");
        revenant_check(ours.packetCapacity == apple.packetCapacity && ours.packetCapacity == 8, "packetCapacity is the requested count",
                       [NSString stringWithFormat:@"apple %u ours %u", (unsigned)apple.packetCapacity, (unsigned)ours.packetCapacity]);
        revenant_check(ours.maximumPacketSize == apple.maximumPacketSize && ours.maximumPacketSize == 1536, "maximumPacketSize is the requested size",
                       [NSString stringWithFormat:@"apple %ld ours %ld", (long)apple.maximumPacketSize, (long)ours.maximumPacketSize]);
        revenant_check(ours.byteCapacity == apple.byteCapacity && ours.byteCapacity == 8 * 1536, "byteCapacity is packetCapacity times maximumPacketSize",
                       [NSString stringWithFormat:@"apple %u ours %u", (unsigned)apple.byteCapacity, (unsigned)ours.byteCapacity]);
        revenant_check(ours.packetCount == 0 && ours.byteLength == 0 && apple.packetCount == 0 && apple.byteLength == 0, "a new buffer holds no packets",
                       [NSString stringWithFormat:@"ours %u/%u", (unsigned)ours.packetCount, (unsigned)ours.byteLength]);
        revenant_check(ours.data != NULL && apple.data != NULL, "the buffer has data storage", @"data is NULL");
        revenant_check((ours.packetDescriptions != NULL) == (apple.packetDescriptions != NULL) && apple.packetDescriptions != NULL,
                       "a variable-size format has packet descriptions", @"the descriptions differ from Apple's");

        ours.packetCount = 3;
        ours.byteLength = 700;
        apple.packetCount = 3;
        apple.byteLength = 700;
        revenant_check(ours.packetCount == 3 && ours.byteLength == 700, "packetCount and byteLength are kept",
                       [NSString stringWithFormat:@"ours %u/%u", (unsigned)ours.packetCount, (unsigned)ours.byteLength]);
        AudioBufferList *list = ours.mutableAudioBufferList;
        revenant_check(list->mNumberBuffers == 1 && list->mBuffers[0].mDataByteSize == 700 && list->mBuffers[0].mData == ours.data,
                       "the audio buffer list carries the byte length and the data",
                       [NSString stringWithFormat:@"buffers %u size %u", (unsigned)list->mNumberBuffers, (unsigned)list->mBuffers[0].mDataByteSize]);
        revenant_check(list->mBuffers[0].mNumberChannels == 2, "the buffer list reports the format's channels",
                       [NSString stringWithFormat:@"channels %u", (unsigned)list->mBuffers[0].mNumberChannels]);
    }
    return revenant_finish();
}
