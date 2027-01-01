#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantVideoCompositing.h"

static char revenant_export_status_key;
static char revenant_export_error_key;
static char revenant_export_progress_key;
static NSString *const RevenantCompositionErrorDomain = @"RevenantCompositionErrorDomain";

static NSError *RevenantCompositionError(NSString *reason)
{
    return [NSError errorWithDomain:RevenantCompositionErrorDomain code:1
                           userInfo:@{NSLocalizedDescriptionKey: @"The custom video compositor cannot export on iOS 6", NSLocalizedFailureReasonErrorKey: reason}];
}

static Class RevenantCompositorClassOf(AVVideoComposition *composition)
{
    if ([composition respondsToSelector:@selector(customVideoCompositorClass)])
        return [composition performSelector:@selector(customVideoCompositorClass)];
    return Nil;
}

static CMPersistentTrackID RevenantTrackIDOf(id value)
{
    if ([value isKindOfClass:[NSNumber class]])
        return (CMPersistentTrackID)[value intValue];
    CMPersistentTrackID trackID = kCMPersistentTrackID_Invalid;
    [value getValue:&trackID];
    return trackID;
}

static NSSet *RevenantRequiredTrackIDs(AVVideoComposition *composition, AVAsset *asset)
{
    NSMutableSet *required = [NSMutableSet set];
    for (id instruction in composition.instructions) {
        if ([instruction respondsToSelector:@selector(requiredSourceTrackIDs)]) {
            NSArray *ids = [instruction performSelector:@selector(requiredSourceTrackIDs)];
            for (id value in ids)
                [required addObject:@(RevenantTrackIDOf(value))];
        } else if ([instruction respondsToSelector:@selector(layerInstructions)]) {
            for (AVVideoCompositionLayerInstruction *layer in [instruction layerInstructions])
                [required addObject:@(layer.trackID)];
        }
    }
    if (required.count == 0)
        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeVideo])
            [required addObject:@(track.trackID)];
    return required;
}

@interface RevenantCompositionSource : NSObject
@property (nonatomic, strong) AVAssetReaderTrackOutput *output;
@property (nonatomic, assign) CMSampleBufferRef current;
@property (nonatomic, assign) CMSampleBufferRef pending;
@end

@implementation RevenantCompositionSource

@synthesize output = _output;
@synthesize current = _current;
@synthesize pending = _pending;

- (void)dealloc
{
    if (_current)
        CFRelease(_current);
    if (_pending)
        CFRelease(_pending);
}

- (void)prime
{
    _pending = [self.output copyNextSampleBuffer];
}

- (void)advanceTo:(CMTime)time
{
    while (_pending && CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(_pending), time) <= 0) {
        if (_current)
            CFRelease(_current);
        _current = _pending;
        _pending = [self.output copyNextSampleBuffer];
    }
}

@end

static CMSampleBufferRef RevenantShiftedAudio(CMSampleBufferRef audio, CMTime offset)
{
    CMSampleTimingInfo timing;
    CMSampleBufferGetSampleTimingInfo(audio, 0, &timing);
    timing.presentationTimeStamp = CMTimeSubtract(timing.presentationTimeStamp, offset);
    timing.decodeTimeStamp = kCMTimeInvalid;
    CMSampleBufferRef shifted = NULL;
    CMSampleBufferCreateCopyWithNewTiming(kCFAllocatorDefault, audio, 1, &timing, &shifted);
    return shifted;
}

static NSError *RevenantRunCompositionExport(AVAssetExportSession *session, void (^progress)(float))
{
    AVAsset *asset = session.asset;
    AVVideoComposition *composition = session.videoComposition;
    Class compositorClass = RevenantCompositorClassOf(composition);
    CMTimeRange range = CMTIMERANGE_IS_VALID(session.timeRange) && session.timeRange.duration.value > 0 ? session.timeRange : CMTimeRangeMake(kCMTimeZero, asset.duration);
    CGSize renderSize = composition.renderSize;
    if (renderSize.width <= 0 || renderSize.height <= 0)
        return RevenantCompositionError(@"the composition has no render size");

    id compositor = [[compositorClass alloc] init];
    if (!compositor)
        return RevenantCompositionError(@"the custom compositor class cannot be instantiated");
    NSDictionary *sourceAttributes = [compositor respondsToSelector:@selector(sourcePixelBufferAttributes)] ? [compositor sourcePixelBufferAttributes] : nil;
    NSNumber *format = sourceAttributes[(id)kCVPixelBufferPixelFormatTypeKey];
    if (format && format.unsignedIntValue != kCVPixelFormatType_32BGRA)
        return RevenantCompositionError([NSString stringWithFormat:@"the compositor asks for pixel format %@; this export supplies 32BGRA source frames only", format]);

    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader)
        return error;
    reader.timeRange = range;
    NSMutableDictionary *sources = [NSMutableDictionary dictionary];
    for (NSNumber *trackID in RevenantRequiredTrackIDs(composition, asset)) {
        AVAssetTrack *track = [asset trackWithTrackID:trackID.intValue];
        if (!track)
            continue;
        RevenantCompositionSource *source = [[RevenantCompositionSource alloc] init];
        source.output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track
                                                                    outputSettings:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA)}];
        [reader addOutput:source.output];
        sources[trackID] = source;
    }
    AVAssetReaderTrackOutput *audioOutput = nil;
    AVAssetTrack *audioTrack = [[asset tracksWithMediaType:AVMediaTypeAudio] firstObject];
    if (audioTrack) {
        audioOutput = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:audioTrack outputSettings:nil];
        [reader addOutput:audioOutput];
    }

    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:session.outputURL fileType:session.outputFileType error:&error];
    if (!writer)
        return error;
    int width = (int)renderSize.width, height = (int)renderSize.height;
    float rate = composition.frameDuration.timescale ? 1.0f / CMTimeGetSeconds(composition.frameDuration) : 30.0f;
    AVAssetWriterInput *videoInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @(width), AVVideoHeightKey: @(height),
        AVVideoCompressionPropertiesKey: @{AVVideoProfileLevelKey: AVVideoProfileLevelH264Baseline30,
                                           AVVideoAverageBitRateKey: @((long long)(width * height * 2 * rate))}}];
    videoInput.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:videoInput
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA), (id)kCVPixelBufferWidthKey: @(width), (id)kCVPixelBufferHeightKey: @(height)}];
    [writer addInput:videoInput];
    AVAssetWriterInput *audioInput = nil;
    RevenantCompositionSource *audioSource = nil;
    if (audioOutput) {
        audioInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:nil];
        audioInput.expectsMediaDataInRealTime = NO;
        [writer addInput:audioInput];
        audioSource = [[RevenantCompositionSource alloc] init];
        audioSource.output = audioOutput;
    }
    if (![reader startReading])
        return reader.error ?: RevenantCompositionError(@"the reader did not start");
    if (![writer startWriting])
        return writer.error ?: RevenantCompositionError(@"the writer did not start");
    [writer startSessionAtSourceTime:kCMTimeZero];

    AVVideoCompositionRenderContext *context = [[AVVideoCompositionRenderContext alloc] initWithRevenantComposition:composition
        size:renderSize renderScale:1.0f pool:adaptor.pixelBufferPool];
    if ([compositor respondsToSelector:@selector(renderContextChanged:)])
        [compositor renderContextChanged:context];
    for (RevenantCompositionSource *source in sources.allValues)
        [source prime];
    [audioSource prime];

    NSArray *instructions = [composition.instructions sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        return CMTimeCompare([a timeRange].start, [b timeRange].start);
    }];
    CMTime step = CMTimeCompare(composition.frameDuration, kCMTimeZero) > 0 ? composition.frameDuration : CMTimeMake(1, 30);
    double total = CMTimeGetSeconds(range.duration);
    __block NSError *failure = nil;
    __block NSUInteger framesWritten = 0;
    __block NSUInteger instructionIndex = 0;
    __block BOOL inInstruction = NO;
    __block CMTime time = kCMTimeZero, instructionEnd = kCMTimeZero;
    __block id currentInstruction = nil;
    __block BOOL videoDone = NO, audioDone = audioSource == nil;
    dispatch_queue_t queue = dispatch_queue_create("revenant.composition.export", DISPATCH_QUEUE_SERIAL);
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);

    BOOL (^nextFrame)(CMTime *, id *) = ^BOOL(CMTime *outTime, id *outInstruction) {
        for (;;) {
            if (!inInstruction) {
                if (instructionIndex >= instructions.count)
                    return NO;
                id instruction = instructions[instructionIndex++];
                CMTimeRange instructionRange = [instruction timeRange];
                CMTime start = CMTimeMaximum(instructionRange.start, range.start);
                CMTime end = CMTimeMinimum(CMTimeRangeGetEnd(instructionRange), CMTimeRangeGetEnd(range));
                if (CMTimeCompare(start, end) >= 0)
                    continue;
                time = start;
                instructionEnd = end;
                currentInstruction = instruction;
                inInstruction = YES;
            }
            if (CMTimeCompare(time, instructionEnd) >= 0) {
                inInstruction = NO;
                continue;
            }
            *outTime = time;
            *outInstruction = currentInstruction;
            time = CMTimeAdd(time, step);
            return YES;
        }
    };
    void (^signalIfDone)(void) = ^{
        if (videoDone && audioDone)
            dispatch_semaphore_signal(finished);
    };
    void (^abandon)(void) = ^{
        if (!videoDone) {
            videoDone = YES;
            [videoInput markAsFinished];
        }
        if (!audioDone) {
            audioDone = YES;
            [audioInput markAsFinished];
        }
        signalIfDone();
    };

    [videoInput requestMediaDataWhenReadyOnQueue:queue usingBlock:^{
        while (!videoDone && videoInput.readyForMoreMediaData) {
            CMTime frameTime;
            id instruction;
            if (failure || !nextFrame(&frameTime, &instruction)) {
                if (!failure && framesWritten == 0)
                    failure = RevenantCompositionError(@"the composition names no frame in the export range");
                videoDone = YES;
                [videoInput markAsFinished];
                signalIfDone();
                return;
            }
            NSMutableDictionary *frames = [NSMutableDictionary dictionary];
            NSMutableDictionary *samples = [NSMutableDictionary dictionary];
            for (NSNumber *trackID in sources) {
                RevenantCompositionSource *source = sources[trackID];
                [source advanceTo:frameTime];
                if (source.current) {
                    samples[trackID] = [NSValue valueWithPointer:source.current];
                    frames[trackID] = [NSValue valueWithPointer:CMSampleBufferGetImageBuffer(source.current)];
                }
            }
            AVAsynchronousVideoCompositionRequest *request = [[AVAsynchronousVideoCompositionRequest alloc]
                initWithRevenantRenderContext:context time:frameTime instruction:instruction sources:frames samples:samples];
            [compositor startVideoCompositionRequest:request];
            [request revenant_waitUntilFinished];
            if ([request revenant_error]) {
                failure = [request revenant_error];
                abandon();
                return;
            }
            if (![request revenant_isCancelled]) {
                CVPixelBufferRef composed = [request revenant_composedFrame];
                if (!composed) {
                    failure = RevenantCompositionError(@"the compositor finished a request without a frame");
                    abandon();
                    return;
                }
                if (![adaptor appendPixelBuffer:composed withPresentationTime:CMTimeSubtract(frameTime, range.start)]) {
                    failure = writer.error ?: RevenantCompositionError(@"the writer refused a composed frame");
                    abandon();
                    return;
                }
                framesWritten++;
            }
            if (progress && total > 0)
                progress((float)(CMTimeGetSeconds(CMTimeSubtract(frameTime, range.start)) / total));
        }
    }];

    if (audioInput) {
        [audioInput requestMediaDataWhenReadyOnQueue:queue usingBlock:^{
            while (!audioDone && audioInput.readyForMoreMediaData) {
                if (!audioSource.pending) {
                    audioDone = YES;
                    [audioInput markAsFinished];
                    signalIfDone();
                    return;
                }
                CMSampleBufferRef shifted = RevenantShiftedAudio(audioSource.pending, range.start);
                BOOL appended = [audioInput appendSampleBuffer:shifted];
                CFRelease(shifted);
                CFRelease(audioSource.pending);
                audioSource.pending = [audioOutput copyNextSampleBuffer];
                if (!appended) {
                    if (!failure)
                        failure = writer.error ?: RevenantCompositionError(@"the writer refused an audio sample");
                    abandon();
                    return;
                }
            }
        }];
    }

    dispatch_semaphore_wait(finished, DISPATCH_TIME_FOREVER);
    if (failure) {
        [reader cancelReading];
        [writer cancelWriting];
        return failure;
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    if (writer.status != AVAssetWriterStatusCompleted)
        return writer.error ?: RevenantCompositionError([NSString stringWithFormat:@"the writer ended with status %ld", (long)writer.status]);
    if (progress)
        progress(1.0f);
    return nil;
}

@implementation AVAssetExportSession (RevenantCustomCompositor9)

- (AVAssetExportSessionStatus)revenant_status
{
    NSNumber *status = objc_getAssociatedObject(self, &revenant_export_status_key);
    return status ? (AVAssetExportSessionStatus)status.integerValue : [self revenant_status];
}

- (NSError *)revenant_error
{
    NSNumber *status = objc_getAssociatedObject(self, &revenant_export_status_key);
    return status ? objc_getAssociatedObject(self, &revenant_export_error_key) : [self revenant_error];
}

- (float)revenant_progress
{
    NSNumber *progress = objc_getAssociatedObject(self, &revenant_export_progress_key);
    return progress ? progress.floatValue : [self revenant_progress];
}

- (void)revenant_exportAsynchronouslyWithCompletionHandler:(void (^)(void))handler
{
    if (!RevenantCompositorClassOf(self.videoComposition)) {
        [self revenant_exportAsynchronouslyWithCompletionHandler:handler];
        return;
    }
    objc_setAssociatedObject(self, &revenant_export_status_key, @(AVAssetExportSessionStatusExporting), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, &revenant_export_error_key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(self, &revenant_export_progress_key, @(0.0f), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak AVAssetExportSession *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        AVAssetExportSession *session = weakSelf;
        if (!session)
            return;
        NSError *error = RevenantRunCompositionExport(session, ^(float fraction) {
            objc_setAssociatedObject(session, &revenant_export_progress_key, @(fraction), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        });
        objc_setAssociatedObject(session, &revenant_export_error_key, error, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(session, &revenant_export_status_key,
                                 @(error ? AVAssetExportSessionStatusFailed : AVAssetExportSessionStatusCompleted), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (handler)
            dispatch_async(dispatch_get_main_queue(), handler);
    });
}

@end

REVENANT_SETUP(load, revenant_install_custom_compositor_export9)
{
    Class cls = [AVAssetExportSession class];
    Method original = class_getInstanceMethod(cls, @selector(exportAsynchronouslyWithCompletionHandler:));
    Method replacement = class_getInstanceMethod(cls, @selector(revenant_exportAsynchronouslyWithCompletionHandler:));
    if (original && replacement)
        method_exchangeImplementations(original, replacement);
    Method status = class_getInstanceMethod(cls, @selector(status));
    Method replacementStatus = class_getInstanceMethod(cls, @selector(revenant_status));
    if (status && replacementStatus)
        method_exchangeImplementations(status, replacementStatus);
    Method error = class_getInstanceMethod(cls, @selector(error));
    Method replacementError = class_getInstanceMethod(cls, @selector(revenant_error));
    if (error && replacementError)
        method_exchangeImplementations(error, replacementError);
    Method progress = class_getInstanceMethod(cls, @selector(progress));
    Method replacementProgress = class_getInstanceMethod(cls, @selector(revenant_progress));
    if (progress && replacementProgress)
        method_exchangeImplementations(progress, replacementProgress);
}
