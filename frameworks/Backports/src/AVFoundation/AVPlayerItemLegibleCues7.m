#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "RevenantLegibleOutput.h"

NSArray *RevenantReadLegibleCues(AVAsset *asset)
{
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeSubtitle] firstObject];
    if (!track)
        return @[];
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
                text = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] ?: @"";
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
