#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import "RevenantVideoCompositing.h"

static char revenant_export_state_key;
static NSString *const RevenantCompositionErrorDomain = @"RevenantCompositionErrorDomain";

static NSError *RevenantCompositionError(NSString *reason)
{
    return [NSError errorWithDomain:RevenantCompositionErrorDomain code:1
                           userInfo:@{NSLocalizedDescriptionKey: @"The custom video compositor cannot export on iOS 6", NSLocalizedFailureReasonErrorKey: reason}];
}

static NSError *RevenantCompositionCancelledError(void)
{
    return [NSError errorWithDomain:RevenantCompositionErrorDomain code:2 userInfo:nil];
}

static NSMutableSet *RevenantLiveExports(void)
{
    static NSMutableSet *exports;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ exports = [NSMutableSet set]; });
    return exports;
}

static Class RevenantCompositorClassOf(AVVideoComposition *composition)
{
    if ([composition respondsToSelector:@selector(customVideoCompositorClass)])
        return [composition performSelector:@selector(customVideoCompositorClass)];
    return Nil;
}

static BOOL RevenantSupportedPixelFormat(id format)
{
    OSType type = [format unsignedIntValue];
    return type == kCVPixelFormatType_32BGRA || type == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        || type == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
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

@interface RevenantExportState : NSObject
@property (nonatomic, strong) AVAsset *asset;
@property (nonatomic, strong) AVVideoComposition *composition;
@property (nonatomic, assign) CMTimeRange timeRange;
@property (nonatomic, strong) NSURL *outputURL;
@property (nonatomic, copy) NSString *outputFileType;
@property (nonatomic, strong) AVAudioMix *audioMix;
@property (nonatomic, copy) NSArray *metadata;
@property (nonatomic, assign) BOOL shouldOptimizeForNetworkUse;
@property (nonatomic, copy) void (^handler)(void);
@property (nonatomic, strong) NSLock *lock;
@property (nonatomic, strong) dispatch_semaphore_t finished;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL done;
@property (nonatomic, assign) BOOL signalled;
@property (nonatomic, assign) AVAssetExportSessionStatus status;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, assign) float progress;
@property (nonatomic, strong) id compositor;
@property (nonatomic, strong) AVAsynchronousVideoCompositionRequest *pendingRequest;
@property (nonatomic, strong) AVAssetReader *reader;
@property (nonatomic, strong) AVAssetWriter *writer;
@end

@implementation RevenantExportState

@synthesize asset = _asset;
@synthesize handler = _handler;
@synthesize composition = _composition;
@synthesize timeRange = _timeRange;
@synthesize outputURL = _outputURL;
@synthesize outputFileType = _outputFileType;
@synthesize audioMix = _audioMix;
@synthesize metadata = _metadata;
@synthesize shouldOptimizeForNetworkUse = _shouldOptimizeForNetworkUse;
@synthesize lock = _lock;
@synthesize finished = _finished;
@synthesize cancelled = _cancelled;
@synthesize done = _done;
@synthesize signalled = _signalled;
@synthesize status = _status;
@synthesize error = _error;
@synthesize progress = _progress;
@synthesize compositor = _compositor;
@synthesize pendingRequest = _pendingRequest;
@synthesize reader = _reader;
@synthesize writer = _writer;

- (instancetype)init
{
    if ((self = [super init])) {
        _lock = [[NSLock alloc] init];
        _finished = dispatch_semaphore_create(0);
    }
    return self;
}

- (void)signalFinished
{
    [self.lock lock];
    BOOL first = !self.signalled;
    self.signalled = YES;
    [self.lock unlock];
    if (first)
        dispatch_semaphore_signal(self.finished);
}

- (BOOL)isCancelled
{
    [self.lock lock];
    BOOL cancelled = self.cancelled;
    [self.lock unlock];
    return cancelled;
}

- (void)cancel
{
    [self.lock lock];
    if (self.done || self.cancelled) {
        [self.lock unlock];
        return;
    }
    self.cancelled = YES;
    id compositor = self.compositor;
    AVAsynchronousVideoCompositionRequest *request = self.pendingRequest;
    [self.lock unlock];
    if ([compositor respondsToSelector:@selector(cancelAllPendingVideoCompositionRequests)])
        [compositor cancelAllPendingVideoCompositionRequests];
    [request finishCancelledRequest];
    [self signalFinished];
}

- (void)setPendingRequest:(AVAsynchronousVideoCompositionRequest *)request
{
    [self.lock lock];
    _pendingRequest = request;
    [self.lock unlock];
}

@end

@interface RevenantCompositionSource : NSObject
@property (nonatomic, strong) AVAssetReaderOutput *output;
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

- (void)drain
{
    while (_pending) {
        CFRelease(_pending);
        _pending = [self.output copyNextSampleBuffer];
    }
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
    if (CMSampleBufferCreateCopyWithNewTiming(kCFAllocatorDefault, audio, 1, &timing, &shifted) != noErr)
        return NULL;
    return shifted;
}

static NSError *RevenantReaderFailure(AVAssetReader *reader)
{
    if (reader.status == AVAssetReaderStatusFailed)
        return reader.error ?: RevenantCompositionError(@"the reader failed before the end of the media");
    return nil;
}

static NSError *RevenantRunCompositionExport(RevenantExportState *state)
{
    AVAsset *asset = state.asset;
    AVVideoComposition *composition = state.composition;
    Class compositorClass = RevenantCompositorClassOf(composition);
    CMTimeRange range = state.timeRange;
    CGSize renderSize = composition.renderSize;
    if (renderSize.width <= 0 || renderSize.height <= 0)
        return RevenantCompositionError(@"the composition has no render size");

    id compositor = [[compositorClass alloc] init];
    if (!compositor)
        return RevenantCompositionError(@"the custom compositor class cannot be instantiated");
    [state.lock lock];
    state.compositor = compositor;
    [state.lock unlock];

    OSType sourceFormat = kCVPixelFormatType_32BGRA;
    if ([compositor respondsToSelector:@selector(sourcePixelBufferAttributes)]) {
        NSNumber *format = [compositor sourcePixelBufferAttributes][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format) {
            if (!RevenantSupportedPixelFormat(format))
                return RevenantCompositionError([NSString stringWithFormat:@"the compositor asks for source pixel format %@; this export supplies 32BGRA, 420v and 420f", format]);
            sourceFormat = format.unsignedIntValue;
        }
    }
    OSType outputFormat = kCVPixelFormatType_32BGRA;
    if ([compositor respondsToSelector:@selector(requiredPixelBufferAttributesForRenderContext)]) {
        NSNumber *format = [compositor requiredPixelBufferAttributesForRenderContext][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format) {
            if (!RevenantSupportedPixelFormat(format))
                return RevenantCompositionError([NSString stringWithFormat:@"the compositor asks for render pixel format %@; this export supplies 32BGRA, 420v and 420f", format]);
            outputFormat = format.unsignedIntValue;
        }
    }

    NSError *error = nil;
    AVAssetReader *reader = [AVAssetReader assetReaderWithAsset:asset error:&error];
    if (!reader)
        return error;
    [state.lock lock];
    state.reader = reader;
    [state.lock unlock];
    reader.timeRange = range;
    NSMutableDictionary *sources = [NSMutableDictionary dictionary];
    for (NSNumber *trackID in RevenantRequiredTrackIDs(composition, asset)) {
        AVAssetTrack *track = [asset trackWithTrackID:trackID.intValue];
        if (!track)
            continue;
        RevenantCompositionSource *source = [[RevenantCompositionSource alloc] init];
        source.output = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:track
                                                                    outputSettings:@{(id)kCVPixelBufferPixelFormatTypeKey: @(sourceFormat)}];
        [reader addOutput:source.output];
        sources[trackID] = source;
    }

    NSArray *audioTracks = [asset tracksWithMediaType:AVMediaTypeAudio];
    BOOL mixed = state.audioMix != nil || audioTracks.count > 1;
    AVAssetReaderOutput *audioOutput = nil;
    NSDictionary *audioSettings = nil;
    if (audioTracks.count && mixed) {
        AVAssetReaderAudioMixOutput *mixOutput = [[AVAssetReaderAudioMixOutput alloc] initWithAudioTracks:audioTracks audioSettings:@{
            AVFormatIDKey: @(kAudioFormatLinearPCM), AVLinearPCMBitDepthKey: @16, AVLinearPCMIsFloatKey: @NO,
            AVLinearPCMIsBigEndianKey: @NO, AVLinearPCMIsNonInterleaved: @NO, AVNumberOfChannelsKey: @2, AVSampleRateKey: @44100}];
        AVAudioMix *mix = state.audioMix;
        if (!mix) {
            NSMutableArray *parameters = [NSMutableArray array];
            for (AVAssetTrack *track in audioTracks) {
                AVMutableAudioMixInputParameters *input = [AVMutableAudioMixInputParameters audioMixInputParametersWithTrack:track];
                [input setVolume:1.0f atTime:kCMTimeZero];
                [parameters addObject:input];
            }
            AVMutableAudioMix *defaultMix = [AVMutableAudioMix audioMix];
            defaultMix.inputParameters = parameters;
            mix = defaultMix;
        }
        mixOutput.audioMix = mix;
        audioOutput = mixOutput;
        audioSettings = @{AVFormatIDKey: @(kAudioFormatMPEG4AAC), AVNumberOfChannelsKey: @2, AVSampleRateKey: @44100, AVEncoderBitRateKey: @128000};
    } else if (audioTracks.count) {
        audioOutput = [AVAssetReaderTrackOutput assetReaderTrackOutputWithTrack:audioTracks.firstObject outputSettings:nil];
    }
    if (audioOutput)
        [reader addOutput:audioOutput];

    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:state.outputURL fileType:state.outputFileType error:&error];
    if (!writer)
        return error;
    [state.lock lock];
    state.writer = writer;
    [state.lock unlock];
    if (state.metadata && [writer respondsToSelector:@selector(setMetadata:)])
        writer.metadata = state.metadata;
    writer.shouldOptimizeForNetworkUse = state.shouldOptimizeForNetworkUse;
    int width = (int)renderSize.width, height = (int)renderSize.height;
    float rate = composition.frameDuration.timescale ? 1.0f / CMTimeGetSeconds(composition.frameDuration) : 30.0f;
    AVAssetWriterInput *videoInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:@{
        AVVideoCodecKey: AVVideoCodecH264, AVVideoWidthKey: @(width), AVVideoHeightKey: @(height),
        AVVideoCompressionPropertiesKey: @{AVVideoProfileLevelKey: AVVideoProfileLevelH264Baseline30,
                                           AVVideoAverageBitRateKey: @((long long)(width * height * 2 * rate))}}];
    videoInput.expectsMediaDataInRealTime = NO;
    AVAssetWriterInputPixelBufferAdaptor *adaptor = [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:videoInput
        sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(outputFormat), (id)kCVPixelBufferWidthKey: @(width), (id)kCVPixelBufferHeightKey: @(height)}];
    [writer addInput:videoInput];
    AVAssetWriterInput *audioInput = nil;
    RevenantCompositionSource *audioSource = nil;
    if (audioOutput) {
        audioInput = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:audioSettings];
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
    void (^abandon)(void) = ^{
        if (!videoDone) {
            videoDone = YES;
            [videoInput markAsFinished];
        }
        if (!audioDone) {
            audioDone = YES;
            [audioInput markAsFinished];
        }
        if (videoDone && audioDone)
            [state signalFinished];
    };

    [videoInput requestMediaDataWhenReadyOnQueue:queue usingBlock:^{
        while (!videoDone && videoInput.readyForMoreMediaData) {
            if ([state isCancelled]) {
                abandon();
                return;
            }
            NSError *readerError = RevenantReaderFailure(reader);
            if (readerError && !failure)
                failure = readerError;
            CMTime frameTime;
            id instruction;
            if (failure || !nextFrame(&frameTime, &instruction)) {
                if (!failure && framesWritten == 0)
                    failure = RevenantCompositionError(@"the composition names no frame in the export range");
                abandon();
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
            [state setPendingRequest:request];
            if ([state isCancelled]) {
                [request finishCancelledRequest];
                [state setPendingRequest:nil];
                abandon();
                return;
            }
            [compositor startVideoCompositionRequest:request];
            [request revenant_waitUntilFinished];
            [state setPendingRequest:nil];
            if ([state isCancelled]) {
                abandon();
                return;
            }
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
            [state.lock lock];
            state.progress = (float)(CMTimeGetSeconds(CMTimeSubtract(frameTime, range.start)) / total);
            [state.lock unlock];
        }
    }];

    if (audioInput) {
        [audioInput requestMediaDataWhenReadyOnQueue:queue usingBlock:^{
            while (!audioDone && audioInput.readyForMoreMediaData) {
                if ([state isCancelled]) {
                    abandon();
                    return;
                }
                NSError *readerError = RevenantReaderFailure(reader);
                if (readerError && !failure)
                    failure = readerError;
                if (failure || !audioSource.pending) {
                    if (!failure) {
                        failure = RevenantReaderFailure(reader);
                    }
                    abandon();
                    return;
                }
                CMSampleBufferRef shifted = RevenantShiftedAudio(audioSource.pending, range.start);
                if (!shifted) {
                    failure = RevenantCompositionError(@"an audio sample could not be retimed");
                    abandon();
                    return;
                }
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

    dispatch_semaphore_wait(state.finished, DISPATCH_TIME_FOREVER);
    if ([state isCancelled]) {
        dispatch_sync(queue, ^{});
        [reader cancelReading];
        [writer cancelWriting];
        return RevenantCompositionCancelledError();
    }
    if (failure) {
        [reader cancelReading];
        [writer cancelWriting];
        return failure;
    }
    for (RevenantCompositionSource *source in sources.allValues)
        [source drain];
    if (audioSource)
        [audioSource drain];
    if (reader.status != AVAssetReaderStatusCompleted) {
        [writer cancelWriting];
        return reader.error ?: RevenantCompositionError([NSString stringWithFormat:@"the reader ended with status %ld instead of completed", (long)reader.status]);
    }
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    [writer finishWritingWithCompletionHandler:^{ dispatch_semaphore_signal(done); }];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
    if (writer.status != AVAssetWriterStatusCompleted)
        return writer.error ?: RevenantCompositionError([NSString stringWithFormat:@"the writer ended with status %ld", (long)writer.status]);
    return nil;
}

static void RevenantFinishExport(AVAssetExportSession *session, RevenantExportState *state, NSError *error)
{
    [state.lock lock];
    state.done = YES;
    BOOL cancelled = state.cancelled;
    [state.lock unlock];
    if (cancelled || ([error.domain isEqualToString:RevenantCompositionErrorDomain] && error.code == 2)) {
        [[NSFileManager defaultManager] removeItemAtURL:state.outputURL error:nil];
        state.status = AVAssetExportSessionStatusCancelled;
        state.error = nil;
    } else if (error) {
        [[NSFileManager defaultManager] removeItemAtURL:state.outputURL error:nil];
        state.status = AVAssetExportSessionStatusFailed;
        state.error = error;
    } else {
        state.status = AVAssetExportSessionStatusCompleted;
        state.error = nil;
        state.progress = 1.0f;
    }
    void (^handler)(void) = state.handler;
    state.handler = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (handler)
            handler();
        @synchronized (RevenantLiveExports()) {
            [RevenantLiveExports() removeObject:session];
        }
    });
}

@implementation AVAssetExportSession (RevenantCustomCompositor9)

- (AVAssetExportSessionStatus)revenant_status
{
    RevenantExportState *state = objc_getAssociatedObject(self, &revenant_export_state_key);
    return state ? state.status : [self revenant_status];
}

- (NSError *)revenant_error
{
    RevenantExportState *state = objc_getAssociatedObject(self, &revenant_export_state_key);
    return state ? state.error : [self revenant_error];
}

- (float)revenant_progress
{
    RevenantExportState *state = objc_getAssociatedObject(self, &revenant_export_state_key);
    return state ? state.progress : [self revenant_progress];
}

- (void)revenant_exportAsynchronouslyWithCompletionHandler:(void (^)(void))handler
{
    if (!RevenantCompositorClassOf(self.videoComposition)) {
        [self revenant_exportAsynchronouslyWithCompletionHandler:handler];
        return;
    }
    RevenantExportState *state = [[RevenantExportState alloc] init];
    state.asset = self.asset;
    state.composition = self.videoComposition;
    CMTimeRange range = self.timeRange;
    state.timeRange = CMTIMERANGE_IS_VALID(range) && range.duration.value > 0 ? range : CMTimeRangeMake(kCMTimeZero, self.asset.duration);
    state.outputURL = self.outputURL;
    state.outputFileType = self.outputFileType;
    state.audioMix = self.audioMix;
    state.metadata = self.metadata;
    state.shouldOptimizeForNetworkUse = self.shouldOptimizeForNetworkUse;
    state.handler = handler;
    state.status = AVAssetExportSessionStatusExporting;
    objc_setAssociatedObject(self, &revenant_export_state_key, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @synchronized (RevenantLiveExports()) {
        [RevenantLiveExports() addObject:self];
    }
    AVAssetExportSession *session = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *error = RevenantRunCompositionExport(state);
        RevenantFinishExport(session, state, error);
    });
}

- (void)revenant_cancelExport
{
    RevenantExportState *state = objc_getAssociatedObject(self, &revenant_export_state_key);
    if (!state) {
        [self revenant_cancelExport];
        return;
    }
    [state cancel];
}

@end

REVENANT_SETUP(load, revenant_install_custom_compositor_export9)
{
    Class cls = [AVAssetExportSession class];
    struct { SEL original; SEL replacement; } pairs[] = {
        {@selector(exportAsynchronouslyWithCompletionHandler:), @selector(revenant_exportAsynchronouslyWithCompletionHandler:)},
        {@selector(cancelExport), @selector(revenant_cancelExport)},
        {@selector(status), @selector(revenant_status)},
        {@selector(error), @selector(revenant_error)},
        {@selector(progress), @selector(revenant_progress)},
    };
    for (size_t index = 0; index < sizeof(pairs) / sizeof(pairs[0]); index++) {
        Method original = class_getInstanceMethod(cls, pairs[index].original);
        Method replacement = class_getInstanceMethod(cls, pairs[index].replacement);
        if (original && replacement)
            method_exchangeImplementations(original, replacement);
    }
}
