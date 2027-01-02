#import "RevenantVideoCompositing.h"

@implementation AVAsynchronousVideoCompositionRequest {
    AVVideoCompositionRenderContext *_renderContext;
    CMTime _compositionTime;
    id _instruction;
    NSDictionary *_sources;
    NSDictionary *_samples;
    dispatch_semaphore_t _finished;
    NSLock *_lock;
    BOOL _done;
    BOOL _cancelled;
    CVPixelBufferRef _composed;
    NSError *_error;
    void (^_completion)(void);
}

- (instancetype)initWithRevenantRenderContext:(AVVideoCompositionRenderContext *)renderContext
                                          time:(CMTime)time
                                   instruction:(id)instruction
                                       sources:(NSDictionary *)sources
                                       samples:(NSDictionary *)samples
{
    if ((self = [super init])) {
        _renderContext = renderContext;
        _compositionTime = time;
        _instruction = instruction;
        _sources = sources;
        _samples = samples;
        _finished = dispatch_semaphore_create(0);
        _lock = [[NSLock alloc] init];
    }
    return self;
}

- (void)dealloc
{
    if (_composed)
        CVPixelBufferRelease(_composed);
}

- (AVVideoCompositionRenderContext *)renderContext
{
    return _renderContext;
}

- (CMTime)compositionTime
{
    return _compositionTime;
}

- (NSArray<NSNumber *> *)sourceTrackIDs
{
    return [[_sources allKeys] sortedArrayUsingSelector:@selector(compare:)];
}

- (NSArray<NSNumber *> *)sourceSampleDataTrackIDs
{
    return @[];
}

- (id)videoCompositionInstruction
{
    return _instruction;
}

- (CVPixelBufferRef)sourceFrameByTrackID:(CMPersistentTrackID)trackID
{
    NSValue *value = _sources[@(trackID)];
    return value ? (CVPixelBufferRef)value.pointerValue : NULL;
}

- (CMSampleBufferRef)sourceSampleBufferByTrackID:(CMPersistentTrackID)trackID
{
    NSValue *value = _samples[@(trackID)];
    return value ? (CMSampleBufferRef)value.pointerValue : NULL;
}

- (void)finishWithComposedVideoFrame:(CVPixelBufferRef)composedVideoFrame
{
    [_lock lock];
    if (!_done) {
        _done = YES;
        if (composedVideoFrame)
            _composed = (CVPixelBufferRef)CFRetain(composedVideoFrame);
        dispatch_semaphore_signal(_finished);
    }
    [_lock unlock];
    [self runCompletion];
}

- (void)finishWithError:(NSError *)error
{
    [_lock lock];
    if (!_done) {
        _done = YES;
        _error = error;
        dispatch_semaphore_signal(_finished);
    }
    [_lock unlock];
    [self runCompletion];
}

- (void)finishCancelledRequest
{
    [_lock lock];
    if (!_done) {
        _done = YES;
        _cancelled = YES;
        dispatch_semaphore_signal(_finished);
    }
    [_lock unlock];
    [self runCompletion];
}

- (void)runCompletion
{
    [_lock lock];
    void (^completion)(void) = _completion;
    _completion = nil;
    [_lock unlock];
    if (completion)
        completion();
}

- (void)revenant_setCompletion:(void (^)(void))completion
{
    [_lock lock];
    _completion = [completion copy];
    BOOL done = _done;
    [_lock unlock];
    if (done)
        [self runCompletion];
}

- (CVPixelBufferRef)revenant_composedFrame
{
    return _composed;
}

- (NSError *)revenant_error
{
    return _error;
}

- (BOOL)revenant_isCancelled
{
    return _cancelled;
}

- (BOOL)revenant_isFinished
{
    [_lock lock];
    BOOL done = _done;
    [_lock unlock];
    return done;
}

- (void)revenant_waitUntilFinished
{
    dispatch_semaphore_wait(_finished, DISPATCH_TIME_FOREVER);
    dispatch_semaphore_signal(_finished);
}

@end
