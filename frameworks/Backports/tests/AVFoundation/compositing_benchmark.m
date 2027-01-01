#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#include <sys/resource.h>
#include <sys/time.h>

static const int kWidth = 640, kHeight = 480;

static double wall(void)
{
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return tv.tv_sec + tv.tv_usec / 1e6;
}

static long peak_kilobytes(void)
{
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    return usage.ru_maxrss / 1024;
}

static void pump(dispatch_semaphore_t done, NSTimeInterval seconds)
{
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (dispatch_semaphore_wait(done, DISPATCH_TIME_NOW) != 0 && [until timeIntervalSinceNow] > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

@interface BenchmarkInvertCompositor : NSObject <AVVideoCompositing>
@end

@implementation BenchmarkInvertCompositor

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
    CVPixelBufferRef source = [request sourceFrameByTrackID:((NSNumber *)request.sourceTrackIDs.firstObject).intValue];
    CVPixelBufferRef target = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferLockBaseAddress(target, 0);
    const uint8_t *in = CVPixelBufferGetBaseAddress(source);
    uint8_t *out = CVPixelBufferGetBaseAddress(target);
    size_t sourceStride = CVPixelBufferGetBytesPerRow(source), targetStride = CVPixelBufferGetBytesPerRow(target);
    for (int y = 0; y < kHeight; y++) {
        const uint8_t *row = in + y * sourceStride;
        uint8_t *dst = out + y * targetStride;
        for (int x = 0; x < kWidth; x++) {
            dst[4 * x] = 255 - row[4 * x];
            dst[4 * x + 1] = 255 - row[4 * x + 1];
            dst[4 * x + 2] = 255 - row[4 * x + 2];
            dst[4 * x + 3] = row[4 * x + 3];
        }
    }
    CVPixelBufferUnlockBaseAddress(target, 0);
    CVPixelBufferUnlockBaseAddress(source, kCVPixelBufferLock_ReadOnly);
    [request finishWithComposedVideoFrame:target];
    CVPixelBufferRelease(target);
}

- (void)cancelAllPendingVideoCompositionRequests
{
}

@end

static NSURL *generate(NSURL *url, int frames)
{
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:nil];
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @(kWidth), AVVideoHeightKey: @(kHeight),
        AVVideoCompressionPropertiesKey: @{AVVideoProfileLevelKey: AVVideoProfileLevelH264Baseline30, AVVideoAverageBitRateKey: @2000000}}];
    input.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
    [writer addInput:input];
    [writer startWriting];
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int frame = 0; frame < frames; frame++) {
        while (!input.readyForMoreMediaData)
            [NSThread sleepForTimeInterval:0.002];
        CVPixelBufferRef buffer = NULL;
        CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
        CVPixelBufferLockBaseAddress(buffer, 0);
        uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
        size_t stride = CVPixelBufferGetBytesPerRow(buffer);
        for (int y = 0; y < kHeight; y++)
            for (int x = 0; x < kWidth; x++) {
                uint8_t *p = base + y * stride + 4 * x;
                p[0] = (uint8_t)(x + frame);
                p[1] = (uint8_t)y;
                p[2] = (uint8_t)(frame * 3);
                p[3] = 255;
            }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 30)];
        CVPixelBufferRelease(buffer);
    }
    [input markAsFinished];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    pump(done, 600);
    return writer.status == AVAssetWriterStatusCompleted ? url : nil;
}

int main(int argc, char *argv[])
{
    setlinebuf(stdout);
    @autoreleasepool {
        int frames = 300;
        NSString *folder = NSTemporaryDirectory();
        NSURL *input = generate([NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"compositing-benchmark-input.mov"]], frames);
        if (!input) {
            printf("COMPOSITING_BENCH the input was not generated\n");
            return 1;
        }
        NSURL *output = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"compositing-benchmark-output.mov"]];
        [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:input options:nil];
        dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
        [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
        pump(loaded, 60);
        AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
        AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
        composition.renderSize = CGSizeMake(kWidth, kHeight);
        composition.frameDuration = CMTimeMake(1, 30);
        composition.customVideoCompositorClass = [BenchmarkInvertCompositor class];
        AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
        instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
        instruction.layerInstructions = @[[AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track]];
        composition.instructions = @[instruction];
        AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetMediumQuality];
        session.outputURL = output;
        session.outputFileType = AVFileTypeQuickTimeMovie;
        session.videoComposition = composition;
        long before = peak_kilobytes();
        double start = wall();
        dispatch_semaphore_t finished = dispatch_semaphore_create(0);
        [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(finished); }];
        pump(finished, 900);
        double seconds = wall() - start;
        printf("COMPOSITING_BENCH %dx%d %d frames: status %ld, %.2f s, %.1f frames per second, peak resident %ld KB (before %ld KB)%s\n",
               kWidth, kHeight, frames, (long)session.status, seconds, frames / seconds, peak_kilobytes(), before,
               session.error ? " with an error" : "");
        [[NSFileManager defaultManager] removeItemAtURL:input error:nil];
        [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    }
    return 0;
}
