#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>

static NSString *RevenantFolder;


static int gCancelCalls = 0;
static double gCompositorDelay = 0;
static int gRequests = 0;
static int gLastSourceFormat = 0;
static OSType gSourceFormat = kCVPixelFormatType_32BGRA;

@interface DefectCompositor : NSObject <AVVideoCompositing>
@end

@implementation DefectCompositor

- (NSDictionary *)sourcePixelBufferAttributes
{
    return @{(id)kCVPixelBufferPixelFormatTypeKey: @(gSourceFormat)};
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
    gRequests++;
    if (gCompositorDelay > 0)
        [NSThread sleepForTimeInterval:gCompositorDelay];
    CVPixelBufferRef source = [request sourceFrameByTrackID:((NSNumber *)request.sourceTrackIDs.firstObject).intValue];
    gLastSourceFormat = (int)CVPixelBufferGetPixelFormatType(source);
    CVPixelBufferRef target = [request.renderContext newPixelBuffer];
    CVPixelBufferLockBaseAddress(target, 0);
    memset(CVPixelBufferGetBaseAddress(target), 128, CVPixelBufferGetDataSize(target));
    CVPixelBufferUnlockBaseAddress(target, 0);
    [request finishWithComposedVideoFrame:target];
    CVPixelBufferRelease(target);
}

- (void)cancelAllPendingVideoCompositionRequests
{
    gCancelCalls++;
}

@end

static void pump(NSTimeInterval seconds)
{
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

static void waitFor(dispatch_semaphore_t semaphore, NSTimeInterval seconds)
{
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (dispatch_semaphore_wait(semaphore, DISPATCH_TIME_NOW) != 0 && [until timeIntervalSinceNow] > 0)
        pump(0.01);
}

static NSURL *writeSingleTrack(NSString *name, BOOL video, int track)
{
    NSURL *url = [NSURL fileURLWithPath:[RevenantFolder stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:url fileType:AVFileTypeQuickTimeMovie error:nil];
    if (video) {
        AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
            AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @64, AVVideoHeightKey: @48}];
        input.expectsMediaDataInRealTime = NO;
        AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
            sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [writer addInput:input];
        [writer startWriting];
        [writer startSessionAtSourceTime:kCMTimeZero];
        for (int frame = 0; frame < 24; frame++) {
            while (!input.readyForMoreMediaData)
                [NSThread sleepForTimeInterval:0.001];
            CVPixelBufferRef buffer = NULL;
            CVPixelBufferPoolCreatePixelBuffer(NULL, adaptor.pixelBufferPool, &buffer);
            CVPixelBufferLockBaseAddress(buffer, 0);
            memset(CVPixelBufferGetBaseAddress(buffer), 60 + frame, CVPixelBufferGetDataSize(buffer));
            CVPixelBufferUnlockBaseAddress(buffer, 0);
            [adaptor appendPixelBuffer:buffer withPresentationTime:CMTimeMake(frame, 12)];
            CVPixelBufferRelease(buffer);
        }
        [input markAsFinished];
    } else {
        AudioChannelLayout layout = {0};
        layout.mChannelLayoutTag = kAudioChannelLayoutTag_Mono;
        AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:@{
            AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVSampleRateKey: @44100, AVNumberOfChannelsKey: @1, AVEncoderBitRateKey: @64000,
            AVChannelLayoutKey: [NSData dataWithBytes:&layout length:sizeof layout]}];
        input.expectsMediaDataInRealTime = NO;
        [writer addInput:input];
        [writer startWriting];
        [writer startSessionAtSourceTime:kCMTimeZero];
        const int rate = 44100, total = rate * 2;
        int16_t *pcm = calloc(total, sizeof(int16_t));
        for (int i = 0; i < total; i++)
            pcm[i] = track == 0 ? 0 : (int16_t)(6000 * sin(2 * M_PI * (440 + 220 * track) * i / (double)rate));
        CMBlockBufferRef block = NULL;
        CMBlockBufferCreateWithMemoryBlock(NULL, pcm, total * 2, kCFAllocatorMalloc, NULL, 0, total * 2, 0, &block);
        AudioStreamBasicDescription description = {rate, kAudioFormatLinearPCM, kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, 2, 1, 2, 1, 16, 0};
        CMAudioFormatDescriptionRef format = NULL;
        CMAudioFormatDescriptionCreate(NULL, &description, 0, NULL, 0, NULL, NULL, &format);
        CMSampleBufferRef sample = NULL;
        CMSampleBufferCreate(NULL, block, true, NULL, NULL, format, total, 0, NULL, 0, NULL, &sample);
        while (!input.readyForMoreMediaData)
            [NSThread sleepForTimeInterval:0.001];
        [input appendSampleBuffer:sample];
        [input markAsFinished];
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    waitFor(done, 30);
    return url;
}

static NSURL *composeInput(NSString *name, NSURL *videoFile, NSArray *audioFiles)
{
    AVMutableComposition *composition = [AVMutableComposition composition];
    AVURLAsset *video = [AVURLAsset URLAssetWithURL:videoFile options:nil];
    AVMutableCompositionTrack *vt = [composition addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
    [vt insertTimeRange:CMTimeRangeMake(kCMTimeZero, video.duration) ofTrack:[[video tracksWithMediaType:AVMediaTypeVideo] firstObject] atTime:kCMTimeZero error:nil];
    for (NSURL *file in audioFiles) {
        AVURLAsset *audio = [AVURLAsset URLAssetWithURL:file options:nil];
        AVMutableCompositionTrack *at = [composition addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid];
        [at insertTimeRange:CMTimeRangeMake(kCMTimeZero, audio.duration) ofTrack:[[audio tracksWithMediaType:AVMediaTypeAudio] firstObject] atTime:kCMTimeZero error:nil];
    }
    NSURL *out = [NSURL fileURLWithPath:[RevenantFolder stringByAppendingPathComponent:name]];
    [[NSFileManager defaultManager] removeItemAtURL:out error:nil];
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:composition presetName:AVAssetExportPresetPassthrough];
    session.outputURL = out;
    session.outputFileType = AVFileTypeQuickTimeMovie;
    session.shouldOptimizeForNetworkUse = YES;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    waitFor(done, 60);
    return out;
}

static NSURL *writeMovie(NSString *name, int audioTracks)
{
    NSURL *video = writeSingleTrack([NSString stringWithFormat:@"%@-video.mov", name], YES, 0);
    NSMutableArray *audio = [NSMutableArray array];
    for (int track = 0; track < audioTracks; track++)
        [audio addObject:writeSingleTrack([NSString stringWithFormat:@"%@-audio%d.mov", name, track], NO, audioTracks == 1 ? 1 : track)];
    return composeInput(name, video, audio);
}

static AVAssetExportSession *makeSession(NSURL *input, NSURL *output)
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:input options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    waitFor(loaded, 30);
    AVAssetExportSession *session = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetMediumQuality];
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = CGSizeMake(64, 48);
    composition.frameDuration = CMTimeMake(1, 12);
    composition.customVideoCompositorClass = [DefectCompositor class];
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.layerInstructions = @[[AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track]];
    composition.instructions = @[instruction];
    session.videoComposition = composition;
    session.outputURL = output;
    session.outputFileType = AVFileTypeQuickTimeMovie;
    return session;
}

static void exportAndWait(AVAssetExportSession *session)
{
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    [session exportAsynchronouslyWithCompletionHandler:^{ dispatch_semaphore_signal(finished); }];
    waitFor(finished, 60);
    if (session.status != AVAssetExportSessionStatusCompleted)
        printf("EXPORT %s status %ld error %s\n", [session.outputURL.lastPathComponent UTF8String], (long)session.status, session.error ? [[session.error description] UTF8String] : "none");
}

static double rmsOf(NSURL *url)
{
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    waitFor(loaded, 30);
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeAudio] firstObject];
    if (!track)
        return -1;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:nil];
    AVAssetReaderTrackOutput *output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track outputSettings:@{
        AVFormatIDKey: @(kAudioFormatLinearPCM), AVLinearPCMBitDepthKey: @16, AVLinearPCMIsFloatKey: @NO,
        AVLinearPCMIsBigEndianKey: @NO, AVLinearPCMIsNonInterleaved: @NO}];
    [reader addOutput:output];
    [reader startReading];
    double sum = 0;
    long count = 0;
    CMSampleBufferRef sample = NULL;
    while ((sample = [output copyNextSampleBuffer])) {
        CMBlockBufferRef block = CMSampleBufferGetDataBuffer(sample);
        size_t length = CMBlockBufferGetDataLength(block);
        int16_t *bytes = malloc(length);
        CMBlockBufferCopyDataBytes(block, 0, length, bytes);
        for (size_t i = 0; i < length / 2; i++) {
            sum += (double)bytes[i] * bytes[i];
            count++;
        }
        free(bytes);
        CFRelease(sample);
    }
    return count ? sqrt(sum / count) : -1;
}

static void checkDroppedSession(NSURL *input, NSURL *output, int *handlerRuns)
{
    AVAssetExportSession *session = makeSession(input, output);
    [session exportAsynchronouslyWithCompletionHandler:^{ (*handlerRuns)++; }];
}

static NSURL *outputNamed(NSString *name)
{
    return [NSURL fileURLWithPath:[RevenantFolder stringByAppendingPathComponent:name]];
}

static void checkCancel(NSURL *input, NSURL *output)
{
    gCancelCalls = 0;
    gCompositorDelay = 0.05;
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(input, output);
    __block int handlerRuns = 0;
    [session exportAsynchronouslyWithCompletionHandler:^{ handlerRuns++; }];
    pump(0.15);
    [session cancelExport];
    pump(2.0);
    printf("CHECK cancel status %ld error %s handler %d compositorCancel %s outputExists %d\n", (long)session.status,
           session.error ? [[session.error description] UTF8String] : "none", handlerRuns, gCancelCalls > 0 ? "yes" : "no",
           [[NSFileManager defaultManager] fileExistsAtPath:output.path]);
    gCompositorDelay = 0;
}

static void checkTruncated(NSURL *input, NSURL *output)
{
    NSData *bytes = [NSData dataWithContentsOfURL:input];
    NSURL *cut = [NSURL fileURLWithPath:[RevenantFolder stringByAppendingPathComponent:@"defects-cut.mov"]];
    [[bytes subdataWithRange:NSMakeRange(0, bytes.length - 16)] writeToURL:cut atomically:YES];
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(cut, output);
    exportAndWait(session);
    printf("CHECK truncated status %ld outputExists %d\n", (long)session.status, [[NSFileManager defaultManager] fileExistsAtPath:output.path]);
}

static void checkFormat(NSURL *input, NSURL *output)
{
    gLastSourceFormat = 0;
    gSourceFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(input, output);
    exportAndWait(session);
    gSourceFormat = kCVPixelFormatType_32BGRA;
    printf("CHECK format status %ld source %c%c%c%c error %s\n", (long)session.status, gLastSourceFormat >> 24, (gLastSourceFormat >> 16) & 255,
           (gLastSourceFormat >> 8) & 255, gLastSourceFormat & 255, session.error ? [[session.error description] UTF8String] : "none");
}

static void checkMix(NSURL *input, NSURL *output)
{
    AVAssetTrack *track = [[[AVURLAsset URLAssetWithURL:input options:nil] tracksWithMediaType:AVMediaTypeAudio] firstObject];
    AVMutableAudioMixInputParameters *parameters = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
    [parameters setVolume:0.0f atTime:kCMTimeZero];
    AVMutableAudioMix *mix = [AVMutableAudioMix audioMix];
    mix.inputParameters = @[parameters];
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(input, output);
    session.audioMix = mix;
    exportAndWait(session);
    printf("CHECK mix status %ld rms %.1f\n", (long)session.status, rmsOf(output));
}

static void checkTwoAudioTracks(NSURL *input, NSURL *output)
{
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(input, output);
    exportAndWait(session);
    AVURLAsset *result = [AVURLAsset URLAssetWithURL:output options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [result loadValuesAsynchronouslyForKeys:@[@"tracks"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    waitFor(loaded, 30);
    printf("CHECK twoAudio status %ld audioTracks %lu loud %d\n", (long)session.status, (unsigned long)[result tracksWithMediaType:AVMediaTypeAudio].count, rmsOf(output) > 1000);
}

static void checkMetadata(NSURL *input, NSURL *output)
{
    [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
    AVAssetExportSession *session = makeSession(input, output);
    AVMutableMetadataItem *item = [AVMutableMetadataItem metadataItem];
    item.keySpace = AVMetadataKeySpaceCommon;
    item.key = AVMetadataCommonKeyTitle;
    item.value = @"revenant-title";
    session.metadata = @[item];
    session.shouldOptimizeForNetworkUse = YES;
    exportAndWait(session);
    AVURLAsset *result = [AVURLAsset URLAssetWithURL:output options:nil];
    dispatch_semaphore_t loaded = dispatch_semaphore_create(0);
    [result loadValuesAsynchronouslyForKeys:@[@"metadata"] completionHandler:^{ dispatch_semaphore_signal(loaded); }];
    waitFor(loaded, 30);
    NSData *bytes = [NSData dataWithContentsOfURL:output];
    NSData *moov = [@"moov" dataUsingEncoding:NSASCIIStringEncoding];
    NSData *mdat = [@"mdat" dataUsingEncoding:NSASCIIStringEncoding];
    NSUInteger moovAt = [bytes rangeOfData:moov options:0 range:NSMakeRange(0, bytes.length)].location;
    NSUInteger mdatAt = [bytes rangeOfData:mdat options:0 range:NSMakeRange(0, bytes.length)].location;
    printf("CHECK metadata status %ld items %lu title %s moovFirst %d\n", (long)session.status, (unsigned long)result.metadata.count,
           result.metadata.count ? [[result.metadata.firstObject.stringValue description] UTF8String] : "none", moovAt < mdatAt);
}

int main(int argc, char **argv)
{
    setlinebuf(stdout);
    @autoreleasepool {
        RevenantFolder = [NSString stringWithUTF8String:argv[1]];
        NSString *folder = RevenantFolder;
        NSURL *output = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"defects-out.mov"]];
        NSURL *one = writeMovie(@"defects-one.mov", 1);
        NSURL *two = writeMovie(@"defects-two.mov", 2);

        int handlerRuns = 0;
        [[NSFileManager defaultManager] removeItemAtURL:output error:nil];
        checkDroppedSession(one, output, &handlerRuns);
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:20];
        while (handlerRuns == 0 && [until timeIntervalSinceNow] > 0)
            pump(0.05);
        printf("CHECK dropped handler %d\n", handlerRuns);

        checkCancel(one, outputNamed(@"defects-cancel.mov"));
        checkTruncated(one, outputNamed(@"defects-truncated.mov"));
        checkFormat(one, outputNamed(@"defects-format.mov"));
        checkMix(one, outputNamed(@"defects-mix.mov"));
        checkTwoAudioTracks(two, outputNamed(@"defects-twoout.mov"));
        checkMetadata(one, outputNamed(@"defects-metadata.mov"));
        [[NSFileManager defaultManager] removeItemAtURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"defects-cut.mov"]] error:nil];
    }
    return 0;
}
