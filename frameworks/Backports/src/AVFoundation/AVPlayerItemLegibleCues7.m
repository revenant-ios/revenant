#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "RevenantLegibleOutput.h"

NSString *RevenantLegibleText(NSData *bytes)
{
    const uint8_t *data = bytes.bytes;
    NSUInteger length = bytes.length;
    if (length >= 2 && data[0] == 0xFE && data[1] == 0xFF)
        return [[NSString alloc] initWithBytes:data + 2 length:length - 2 encoding:NSUTF16BigEndianStringEncoding] ?: @"";
    if (length >= 2 && data[0] == 0xFF && data[1] == 0xFE)
        return [[NSString alloc] initWithBytes:data + 2 length:length - 2 encoding:NSUTF16LittleEndianStringEncoding] ?: @"";
    return [[NSString alloc] initWithBytes:data length:length encoding:NSUTF8StringEncoding] ?: @"";
}

NSArray *RevenantReadLegibleCues(AVAsset *asset, NSInteger subtitleIndex)
{
    NSArray *tracks = [asset tracksWithMediaType:AVMediaTypeSubtitle];
    if (subtitleIndex < 0 || (NSUInteger)subtitleIndex >= tracks.count)
        return @[];
    AVAssetTrack *track = tracks[(NSUInteger)subtitleIndex];
    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader)
        return @[];
    AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:nil];
    [reader addOutput:output];
    if (![reader startReading])
        return @[];
    NSMutableArray *cues = [NSMutableArray array];
    NSString *lastText = nil;
    CMSampleBufferRef sample = NULL;
    while ((sample = [output copyNextSampleBuffer])) {
        CMTime start = CMSampleBufferGetPresentationTimeStamp(sample);
        if (CMTIME_IS_VALID(start)) {
            NSString *text = @"";
            CMBlockBufferRef block = CMSampleBufferGetDataBuffer(sample);
            size_t length = block ? CMBlockBufferGetDataLength(block) : 0;
            if (length >= 2) {
                uint8_t header[2];
                CMBlockBufferCopyDataBytes(block, 0, 2, header);
                size_t textLength = ((size_t)header[0] << 8) | header[1];
                if (textLength > length - 2)
                    textLength = length - 2;
                NSMutableData *bytes = [NSMutableData dataWithLength:textLength];
                CMBlockBufferCopyDataBytes(block, 2, textLength, bytes.mutableBytes);
                text = RevenantLegibleText(bytes);
            }
            if (!lastText || ![lastText isEqualToString:text]) {
                [cues addObject:[[RevenantLegibleCue alloc] initWithStart:start text:text sample:sample]];
                lastText = text;
            }
        }
        CFRelease(sample);
    }
    return cues;
}
