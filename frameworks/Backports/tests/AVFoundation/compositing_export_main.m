#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

static const int kWidth = 64, kHeight = 48, kFrames = 12;

@interface RecordingCompositor : NSObject <AVVideoCompositing>
@end

@implementation RecordingCompositor

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)};
}

- (NSDictionary *)requiredPixelBufferAttributesForRenderContext
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)};
}

- (void)renderContextChanged:(AVVideoCompositionRenderContext *)newRenderContext
{
}

- (void)startVideoCompositionRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    NSNumber *track = request.sourceTrackIDs.firstObject;
    CVPixelBufferRef source = [request sourceFrameByTrackID:track.intValue];
    CVPixelBufferRef target = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(target, 0);
    const uint8_t *in = CVPixelBufferGetBaseAddress(source);
    uint8_t *out = CVPixelBufferGetBaseAddress(target);
    size_t sourceStride = CVPixelBufferGetBytesPerRow(source), targetStride = CVPixelBufferGetBytesPerRow(target);
    for (int y = 0; y < kHeight; y++)
        for (int x = 0; x < kWidth; x++)
            for (int c = 0; c < 3; c++)
                out[y * targetStride + 4 * x + c] = 255 - in[y * sourceStride + 4 * x + c];
    printf("request at %.3f size %.0fx%.0f sources %lu first-pixel %d\n", CMTimeGetSeconds(request.compositionTime),
           request.renderContext.size.width, request.renderContext.size.height, (unsigned long)request.sourceTrackIDs.count, in[0]);
    CVPixelBufferUnlockBaseAddress(target, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:target];
    CVPixelBufferRelease(target);
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

@end

static void pump(dispatch_semaphore_t done, NSTimeInterval seconds)
{
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0 && [until timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

static double meanOfFirstFrame(NSURL *url, BOOL decodeBGRA)
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    pump(loaded, 30);
    AVAssetTrack *video = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:video
        outputSettings:decodeBGRA ? @{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)} : nil];
    [reader addOutput:out];
    [reader startReading];
    double mean = -1;
    CMSampleBufferRef sample = NULL;
    while ((sample = [out copyNextSampleBuffer])) {
        CVImageBufferRef image = CMSampleBufferGetImageBuffer(sample);
        if (image && CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_32BGRA) {
            CVPixelBufferLockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
            const uint8_t *base = CVPixelBufferGetBaseAddress(image);
            size_t stride = CVPixelBufferGetBytesPerRow(image), width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image);
            double sum = 0;
            for (size_t y = 0; y < height; y++)
                for (size_t x = 0; x < width; x++)
                    for (int c = 0; c < 3; c++)
                        sum += base[y * stride + 4 * x + c];
            CVPixelBufferUnlockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
            mean = sum / (width * height * 3);
        }
        CFRelease(sample);
        if (mean >= 0)
            break;
    }
    return mean;
}

static int generate(NSURL *url)
{
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    NSError *error = nil;
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:&error];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @(kWidth), AVVideoHeightKey: @(kHeight)}];
    input.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int frame = 0; frame < kFrames; frame++) {
        while (!input.readyForMoreMediaData)
            [NSThread sleepForTimeInterval:0.001];
        CVPixelBufferRef buffer = NULL;
        CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
        size_t stride = CVPixelBufferGetBytesPerRow(buffer);
        for (int y = 0; y < kHeight; y++)
            for (int x = 0; x < kWidth; x++) {
                uint8_t *p = base + y * stride + 4 * x;
                p[0] = (uint8_t)(x * 4 + frame);
                p[1] = (uint8_t)(y * 5);
                p[2] = (uint8_t)(frame * 16);
                p[3] = 255;
            }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 12)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    pump(done, 30);
    printf("generated status %ld\n", (long)writer.status);
    printf("source first-frame mean %.1f\n", meanOfFirstFrame(url, YES));
    return writer.status == AVAssetWriterStatusCompleted ? 0 : 1;
}

static int export(NSURL *input, NSURL *output)
{
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:input options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    pump(loaded, 30);
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = CGSizeMake(kWidth, kHeight);
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = [RecordingCompositor class];
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.layerInstructions = @[[AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track]];
    composition.instructions = @[instruction];
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetMediumQuality];
    session.outputURL = output;
    session.outputFileType = AVFileTypeQuickTimeMovie;
    session.videoComposition = composition;
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(finished); }];
    pump(finished, 120);
    printf("status %ld error %s\n", (long)session.status, session.error ? "yes" : "none");

    AVURLAsset *result = [AVURLAsset URLAssetWithURL:output options:nil];
    dispatch_semaphore_t resultLoaded = dispatch_semaphore_create(0);
    [result loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{ dispatch_semaphore_signal(resultLoaded); }];
    pump(resultLoaded, 30);
    AVAssetTrack *video = [[result tracksWithMediaType:AVMediaTypeVideo] firstObject];
    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:result error:&error];
    AVAssetReaderTrackOutput *out = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:video outputSettings:nil];
    [reader addOutput:out];
    [reader startReading];
    CMSampleBufferRef sample;
    NSMutableArray *times = [NSMutableArray array];
    while ((sample = [out copyNextSampleBuffer])) {
        [times addObject:@(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)))];
        CFRelease(sample);
    }
    [times sortUsingSelector:@selector(compare:)];
    [times enumerateObjectsUsingBlock:^(NSNumber *time, NSUInteger index, BOOL *stop) {
        printf("frame %lu at %.3f\n", (unsigned long)index, time.doubleValue);
    }];
    printf("output samples %lu size %.0fx%.0f\n", (unsigned long)times.count, video.naturalSize.width, video.naturalSize.height);
    printf("output first-frame mean %.1f\n", meanOfFirstFrame(output, YES));
    return session.status == AVAssetExportSessionStatusCompleted ? 0 : 1;
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc < 3)
            return 2;
        NSURL *first = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[2]]];
        if (strcmp(argv[1], "generate") == 0)
            return generate(first);
        if (argc < 4)
            return 2;
        return export(first, [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[3]]]);
    }
}
