#import "RevenantPlaybackEngine.h"
#import "RevenantVideoCompositing.h"
#import <TargetConditionals.h>
#import <objc/runtime.h>

static char RevenantEngineKey;
static NSString *const RevenantOverlayName = @"revenant.playback.overlay";

NSHashTable *RevenantPlayerLayers(void)
{
    static NSHashTable *layers;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ layers = [NSHashTable weakObjectsHashTable]; });
    return layers;
}

NSLock *RevenantPlayerLayersLock(void)
{
    static NSLock *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [[NSLock alloc] init]; });
    return lock;
}

static NSError *RevenantPlaybackFormatError(id compositor)
{
    if ([compositor respondsToSelector:@selector(sourcePixelBufferAttributes)]) {
        NSNumber *format = [compositor sourcePixelBufferAttributes][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format && !RevenantSupportedPixelFormat(format))
            return RevenantCompositionError([NSString stringWithFormat:@"the compositor asks for source pixel format %@; playback supplies 32BGRA, 420v and 420f", format]);
    }
    if ([compositor respondsToSelector:@selector(requiredPixelBufferAttributesForRenderContext)]) {
        NSNumber *format = [compositor requiredPixelBufferAttributesForRenderContext][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format && !RevenantSupportedPixelFormat(format))
            return RevenantCompositionError([NSString stringWithFormat:@"the compositor asks for render pixel format %@; playback supplies 32BGRA, 420v and 420f", format]);
    }
    return nil;
}

static CMTime RevenantFrameStep(AVVideoComposition *composition)
{
    if (CMTIME_IS_VALID(composition.frameDuration) && CMTimeCompare(composition.frameDuration, kCMTimeZero) > 0)
        return composition.frameDuration;
    return CMTimeMake(1, 30);
}

static BOOL RevenantCovers(CMTime last, CMTime time, CMTime step)
{
    if (!CMTIME_IS_VALID(last) || !CMTIME_IS_VALID(time))
        return NO;
    CMTime gap = CMTimeSubtract(time, last);
    return CMTimeCompare(gap, kCMTimeZero) >= 0 && CMTimeCompare(gap, step) < 0;
}

static AVVideoCompositionInstruction *RevenantInstructionAt(AVVideoComposition *composition, CMTime time)
{
    for (id instruction in composition.instructions)
        if (CMTimeRangeContainsTime([instruction timeRange], time))
            return instruction;
    return nil;
}

static void RevenantReleaseBuffer(void *info, const void *data, size_t size)
{
    CVPixelBufferRelease((CVPixelBufferRef)info);
}

static CGImageRef RevenantImageFromBuffer(CVPixelBufferRef buffer)
{
    CVPixelBufferLockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    size_t width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer);
    size_t stride = CVPixelBufferGetBytesPerRow(buffer);
    void *base = CVPixelBufferGetBaseAddress(buffer);
    CVPixelBufferUnlockBaseAddress(buffer, kCVPixelBufferLock_ReadOnly);
    CVPixelBufferRetain(buffer);
    CGDataProviderRef provider = CGDataProviderCreateWithData(buffer, base, stride * height, RevenantReleaseBuffer);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(width, height, 8, 32, stride, space,
                                     kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst, provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    return image;
}

static NSString *RevenantGravityFor(NSString *videoGravity)
{
    if ([videoGravity isEqualToString:AVLayerVideoGravityResize])
        return kCAGravityResize;
    if ([videoGravity isEqualToString:AVLayerVideoGravityResizeAspectFill])
        return kCAGravityResizeAspectFill;
    return kCAGravityResizeAspect;
}

@interface RevenantOverlayLayer : CALayer
@property (nonatomic, weak) RevenantPlaybackEngine *engine;
@end

@implementation RevenantOverlayLayer

@synthesize engine = _engine;

@end

static RevenantOverlayLayer *RevenantOverlayOf(AVPlayerLayer *layer)
{
    for (CALayer *sublayer in layer.sublayers)
        if ([sublayer isKindOfClass:[RevenantOverlayLayer class]])
            return (RevenantOverlayLayer *)sublayer;
    return nil;
}

static NSDictionary *RevenantSilentActions(void)
{
    NSNull *none = [NSNull null];
    return @{@"contents": none, @"bounds": none, @"position": none, @"contentsGravity": none, @"backgroundColor": none};
}

static CGColorRef RevenantBlackColor(void)
{
    static CGColorRef black;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ black = CGColorCreateGenericGray(0, 1); });
    return black;
}

@interface RevenantPlaybackPlan : NSObject
@property (nonatomic, strong) AVVideoComposition *composition;
@property (nonatomic, assign) OSType sourceFormat;
@property (nonatomic, assign) OSType renderFormat;
@property (nonatomic, strong) AVAssetTrack *track;
@property (nonatomic, assign) CMTimeRange range;
@property (nonatomic, strong) id compositor;
@property (nonatomic, strong) NSError *error;
@end

@implementation RevenantPlaybackPlan

@synthesize composition = _composition;
@synthesize track = _track;
@synthesize range = _range;
@synthesize compositor = _compositor;
@synthesize error = _error;
@synthesize sourceFormat = _sourceFormat;
@synthesize renderFormat = _renderFormat;
@end

static RevenantPlaybackPlan *RevenantPlanFor(AVVideoComposition *composition, AVAsset *asset)
{
    RevenantPlaybackPlan *plan = [[RevenantPlaybackPlan alloc] init];
    plan.composition = composition;
    Class compositorClass = RevenantCompositorClassOf(composition);
    NSSet *required = RevenantRequiredTrackIDs(composition, asset);
    if (required.count > 1) {
        plan.error = RevenantCompositionError(@"an instruction needs more than one source track at a time, and the system supplies one video frame at a time");
        return plan;
    }
    AVAssetTrack *track = nil;
    for (NSNumber *trackID in required)
        track = [asset trackWithTrackID:trackID.intValue];
    if (!track)
        track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    if (!track || track.naturalSize.width <= 0 || track.naturalSize.height <= 0) {
        plan.error = RevenantCompositionError(@"the item has no video track to composite");
        return plan;
    }
    CGSize size = composition.renderSize;
    if (size.width <= 0 || size.height <= 0) {
        plan.error = RevenantCompositionError(@"the composition has no render size");
        return plan;
    }
    id candidate = [[compositorClass alloc] init];
    plan.error = RevenantPlaybackFormatError(candidate);
    plan.sourceFormat = kCVPixelFormatType_32BGRA;
    plan.renderFormat = kCVPixelFormatType_32BGRA;
    if ([candidate respondsToSelector:@selector(sourcePixelBufferAttributes)]) {
        NSNumber *format = [candidate sourcePixelBufferAttributes][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format)
            plan.sourceFormat = format.unsignedIntValue;
    }
    if ([candidate respondsToSelector:@selector(requiredPixelBufferAttributesForRenderContext)]) {
        NSNumber *format = [candidate requiredPixelBufferAttributesForRenderContext][(id)kCVPixelBufferPixelFormatTypeKey];
        if (format)
            plan.renderFormat = format.unsignedIntValue;
    }
    plan.track = track;
    plan.range = CMTimeRangeMake(kCMTimeZero, asset.duration);
    plan.compositor = candidate;
    return plan;
}

@interface RevenantPlaybackEngine (RevenantPresentation)
- (void)presentFrame;
@end

@interface RevenantDisplayTarget : NSObject
@property (nonatomic, weak) RevenantPlaybackEngine *engine;
@end

static id RevenantStartTicking(id target)
{
#if TARGET_OS_IPHONE
    CADisplayLink *link = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
    [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    return link;
#else
    NSTimer *timer = [NSTimer timerWithTimeInterval:1.0 / 60.0 target:target selector:@selector(tick:) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    return timer;
#endif
}

@implementation RevenantDisplayTarget

@synthesize engine = _engine;

- (void)tick:(id)sender
{
    RevenantPlaybackEngine *engine = self.engine;
    if (!engine) {
        [sender invalidate];
        return;
    }
    [engine presentFrame];
}

@end

static dispatch_queue_t RevenantRenderQueue(void)
{
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("revenant.playback.render", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

@interface RevenantReadyFrame : NSObject
@property (nonatomic, assign) CMTime time;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) CVPixelBufferRef buffer;
@end

@implementation RevenantReadyFrame

@synthesize time = _time;
@synthesize generation = _generation;
@synthesize buffer = _buffer;

- (void)dealloc
{
    if (_buffer)
        CVPixelBufferRelease(_buffer);
}

@end

@interface RevenantPlaybackJob : NSObject
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) CMTime time;
@property (nonatomic, assign) CVPixelBufferRef source;
@property (nonatomic, strong) AVAsynchronousVideoCompositionRequest *request;
@end

@implementation RevenantPlaybackJob

@synthesize generation = _generation;
@synthesize time = _time;
@synthesize source = _source;
@synthesize request = _request;

- (void)dealloc
{
    if (_source)
        CVPixelBufferRelease(_source);
}

@end

static BOOL RevenantOffers(NSArray *jobs, NSUInteger generation, CMTime frameTime, CMTime now, CMTime step)
{
    if (RevenantCovers(frameTime, now, step))
        return YES;
    CMTime half = CMTimeMultiplyByFloat64(step, 0.5);
    for (id job in jobs) {
        RevenantPlaybackJob *pending = job;
        if (pending.generation == generation && RevenantCovers(pending.time, now, step) && !RevenantCovers(pending.time, now, half))
            return YES;
    }
    return NO;
}

@implementation RevenantPlaybackEngine {
    __weak AVPlayerItem *_item;
    AVVideoComposition *_composition;
    AVVideoComposition *_requested;
    NSUInteger _generation;
    NSUInteger _adoption;
    AVPlayerItemVideoOutput *_source;
    BOOL _sourceAttached;
    id _compositor;
    AVVideoCompositionRenderContext *_context;
    CVPixelBufferPoolRef _pool;
    CGSize _poolSize;
    CMPersistentTrackID _sourceTrackID;
    NSMutableArray *_ready;
    NSError *_error;
    NSLock *_lock;
    id _link;
    CFAbsoluteTime _lastRead;
    NSMutableArray *_jobs;
    OSType _sourceFormat;
    OSType _renderFormat;
    OSType _poolFormat;
    CMTime _requestedTime;
    CMTime _position;
    CMTime _delivered;
    CMTime _presented;
    NSHashTable *_layers;
}

- (instancetype)initWithItem:(AVPlayerItem *)item
{
    if ((self = [super init])) {
        _item = item;
        _lock = [[NSLock alloc] init];
        _requestedTime = kCMTimeInvalid;
        _position = kCMTimeInvalid;
        _delivered = kCMTimeInvalid;
        _presented = kCMTimeInvalid;
        _ready = [NSMutableArray array];
        _jobs = [NSMutableArray array];
        _layers = [NSHashTable weakObjectsHashTable];
    }
    return self;
}

- (void)dealloc
{
    id link = _link;
    if (link)
        dispatch_async(dispatch_get_main_queue(), ^{ [link invalidate]; });
    if (_pool)
        CVPixelBufferPoolRelease(_pool);
}

- (AVVideoComposition *)composition
{
    [_lock lock];
    AVVideoComposition *composition = _composition;
    [_lock unlock];
    return composition;
}

- (AVVideoComposition *)requestedComposition
{
    [_lock lock];
    AVVideoComposition *composition = _requested;
    [_lock unlock];
    return composition;
}

- (AVPlayerItemVideoOutput *)sourceOutput
{
    return _source;
}

- (NSError *)error
{
    [_lock lock];
    NSError *error = _error;
    [_lock unlock];
    return error;
}

- (void)useComposition:(AVVideoComposition *)composition
{
    AVPlayerItem *item = _item;
    if (!item)
        return;
    AVAsset *asset = item.asset;
    [_lock lock];
    _requested = composition;
    _generation++;
    NSUInteger adoption = ++_adoption;
    [_lock unlock];
    __weak RevenantPlaybackEngine *weakSelf = self;
    [asset loadValuesAsynchronouslyForKeys:@[@"tracks", @"duration"] completionHandler:^{
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            RevenantPlaybackPlan *plan = RevenantPlanFor(composition, asset);
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf adopt:plan adoption:adoption];
            });
        });
    }];
}

- (void)adopt:(RevenantPlaybackPlan *)plan adoption:(NSUInteger)adoption
{
    [_lock lock];
    BOOL current = adoption == _adoption;
    [_lock unlock];
    if (!current)
        return;
    if (plan.error) {
        [self failWith:plan.error];
        return;
    }
    AVPlayerItem *item = _item;
    AVVideoComposition *composition = plan.composition;
    CGSize size = composition.renderSize;
    AVAssetTrack *track = plan.track;
    if (!_source || _sourceFormat != plan.sourceFormat) {
        if (_sourceAttached) {
            [item removeOutput:_source];
            _sourceAttached = NO;
        }
        _source = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey: @(plan.sourceFormat)}];
        _sourceFormat = plan.sourceFormat;
    }

    [_lock lock];
    [self cancelPendingLocked];
    _composition = composition;
    _sourceTrackID = track.trackID;
    _error = nil;
    [_ready removeAllObjects];
    _delivered = kCMTimeInvalid;
    _renderFormat = plan.renderFormat;
    if (!_pool || _poolSize.width != size.width || _poolSize.height != size.height || _poolFormat != plan.renderFormat) {
        if (_pool)
            CVPixelBufferPoolRelease(_pool);
        NSDictionary *attributes = @{(id)kCVPixelBufferPixelFormatTypeKey: @(plan.renderFormat),
                                     (id)kCVPixelBufferWidthKey: @((int)size.width), (id)kCVPixelBufferHeightKey: @((int)size.height)};
        CVPixelBufferPoolCreate(kCFAllocatorDefault, NULL, (__bridge CFDictionaryRef)attributes, &_pool);
        _poolSize = size;
        _poolFormat = plan.renderFormat;
    }
    _compositor = plan.compositor;
    _context = [[AVVideoCompositionRenderContext alloc] initWithRevenantComposition:composition size:size renderScale:1.0f pool:_pool];
    id compositor = _compositor;
    AVVideoCompositionRenderContext *context = _context;
    [_lock unlock];

    if ([compositor respondsToSelector:@selector(renderContextChanged:)])
        [compositor renderContextChanged:context];

    AVMutableVideoCompositionLayerInstruction *layer = [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = plan.range;
    instruction.layerInstructions = @[layer];
    AVMutableVideoComposition *identity = [AVMutableVideoComposition videoComposition];
    identity.renderSize = track.naturalSize;
    identity.frameDuration = RevenantFrameStep(composition);
    identity.instructions = @[instruction];
    if (!_sourceAttached) {
        [item addOutput:_source];
        RevenantSetSourceOutput(item, _source);
        _sourceAttached = YES;
    }
    [item revenant_setVideoComposition:identity];
    for (AVPlayerLayer *playerLayer in [self layersShowingItem:item])
        [self attachLayer:playerLayer];
}

- (NSArray *)layersShowingItem:(AVPlayerItem *)item
{
    NSMutableArray *found = [NSMutableArray array];
    [RevenantPlayerLayersLock() lock];
    for (AVPlayerLayer *layer in RevenantPlayerLayers())
        if (layer.player.currentItem == item)
            [found addObject:layer];
    [RevenantPlayerLayersLock() unlock];
    return found;
}

- (void)failWith:(NSError *)error
{
    [_lock lock];
    _error = error;
    [_lock unlock];
    AVPlayerItem *item = _item;
    [item willChangeValueForKey:@"status"];
    [item didChangeValueForKey:@"status"];
    [item willChangeValueForKey:@"error"];
    [item didChangeValueForKey:@"error"];
    for (AVPlayerLayer *layer in [self layersShowingItem:item])
        [self attachLayer:layer];
    for (AVPlayerLayer *layer in [_layers allObjects]) {
        RevenantOverlayLayer *overlay = RevenantOverlayOf(layer);
        overlay.contents = nil;
        overlay.backgroundColor = RevenantBlackColor();
    }
}

- (void)stop
{
    [self stopLink];
    [_lock lock];
    [self cancelPendingLocked];
    _adoption++;
    _requested = nil;
    _compositor = nil;
    _composition = nil;
    _context = nil;
    [_ready removeAllObjects];
    _error = nil;
    [_lock unlock];
    for (AVPlayerLayer *layer in [_layers allObjects])
        [self detachLayer:layer];
    AVPlayerItem *item = _item;
    if (item && _sourceAttached) {
        [item removeOutput:_source];
        RevenantSetSourceOutput(item, nil);
        _sourceAttached = NO;
    }
}

- (void)attachLayer:(AVPlayerLayer *)layer
{
    RevenantOverlayLayer *overlay = RevenantOverlayOf(layer);
    if (!overlay) {
        overlay = [RevenantOverlayLayer layer];
        overlay.name = RevenantOverlayName;
        overlay.actions = RevenantSilentActions();
        [layer addSublayer:overlay];
    }
    overlay.engine = self;
    overlay.frame = layer.bounds;
    overlay.contentsGravity = RevenantGravityFor(layer.videoGravity);
    overlay.backgroundColor = [self error] ? RevenantBlackColor() : NULL;
    _presented = kCMTimeInvalid;
    [_layers addObject:layer];
    [self ensureLink];
}

- (void)noteRead
{
    [_lock lock];
    _lastRead = CFAbsoluteTimeGetCurrent();
    [_lock unlock];
    [self ensureLink];
}

- (void)ensureLink
{
    if (![NSThread isMainThread]) {
        __weak RevenantPlaybackEngine *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf ensureLink]; });
        return;
    }
    if (_link || !self.composition)
        return;
    RevenantDisplayTarget *target = [[RevenantDisplayTarget alloc] init];
    target.engine = self;
    _link = RevenantStartTicking(target);
}

- (void)stopLink
{
    if (![NSThread isMainThread]) {
        __weak RevenantPlaybackEngine *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf stopLink]; });
        return;
    }
    [_link invalidate];
    _link = nil;
}

- (void)detachLayer:(AVPlayerLayer *)layer
{
    [_layers removeObject:layer];
    for (CALayer *sublayer in [layer.sublayers copy])
        if ([sublayer isKindOfClass:[RevenantOverlayLayer class]] && [(RevenantOverlayLayer *)sublayer engine] == self)
            [sublayer removeFromSuperlayer];
}

- (void)presentFrame
{
    AVPlayerItem *item = _item;
    if (!item || !self.composition)
        return;
    [_lock lock];
    CFAbsoluteTime lastRead = _lastRead;
    [_lock unlock];
    if (_layers.count == 0 && CFAbsoluteTimeGetCurrent() - lastRead > 1.0) {
        [self stopLink];
        return;
    }
    for (AVPlayerLayer *layer in [_layers allObjects])
        if (layer.player.currentItem != item)
            [self detachLayer:layer];
    for (AVPlayerLayer *layer in [self layersShowingItem:item])
        if (![_layers containsObject:layer])
            [self attachLayer:layer];
    NSArray *layers = [_layers allObjects];
    for (AVPlayerLayer *layer in layers) {
        RevenantOverlayLayer *overlay = RevenantOverlayOf(layer);
        overlay.frame = layer.bounds;
        overlay.contentsGravity = RevenantGravityFor(layer.videoGravity);
    }
    CMTime now = item.currentTime;
    if (!CMTIME_IS_VALID(now))
        return;
    [self requestFramesAheadOfItemTime:now];
    [_lock lock];
    RevenantReadyFrame *ready = _error ? nil : [self readyFrameAtTimeLocked:now];
    BOOL fresh = ready && ready.generation == _generation && _composition && RevenantOffers(_jobs, _generation, ready.time, now, RevenantFrameStep(_composition))
        && (!CMTIME_IS_VALID(_presented) || CMTimeCompare(ready.time, _presented) != 0);
    CVPixelBufferRef frame = fresh ? (CVPixelBufferRef)CFRetain(ready.buffer) : NULL;
    CMTime frameTime = fresh ? ready.time : kCMTimeInvalid;
    OSType renderFormat = _renderFormat;
    [_lock unlock];
    if (!frame)
        return;
    _presented = frameTime;
    if (layers.count) {
        CVPixelBufferRef displayed = renderFormat == kCVPixelFormatType_32BGRA ? (CVPixelBufferRef)CFRetain(frame) : RevenantConvertPixelBuffer(frame, kCVPixelFormatType_32BGRA);
        CGImageRef image = displayed ? RevenantImageFromBuffer(displayed) : NULL;
        if (displayed)
            CVPixelBufferRelease(displayed);
        for (AVPlayerLayer *layer in layers)
            RevenantOverlayOf(layer).contents = (__bridge id)image;
        if (image)
            CGImageRelease(image);
    }
    CVPixelBufferRelease(frame);
}

- (RevenantReadyFrame *)readyFrameAtTimeLocked:(CMTime)time
{
    RevenantReadyFrame *before = nil;
    for (RevenantReadyFrame *frame in _ready)
        if (CMTimeCompare(frame.time, time) <= 0)
            before = frame;
    return before ?: [_ready lastObject];
}

- (void)cancelPendingLocked
{
    _generation++;
    _requestedTime = kCMTimeInvalid;
    _position = kCMTimeInvalid;
    id compositor = _compositor;
    if (!compositor)
        return;
    dispatch_async(RevenantRenderQueue(), ^{
        if ([compositor respondsToSelector:@selector(cancelAllPendingVideoCompositionRequests)])
            [compositor cancelAllPendingVideoCompositionRequests];
    });
}

- (CVPixelBufferRef)sourceFrameAtTimeLocked:(CMTime)time shown:(CMTime *)shown
{
    CMTime step = RevenantFrameStep(_composition);
    CMTime displayed = kCMTimeInvalid;
    CVPixelBufferRef source = [_source copyPixelBufferForItemTime:time itemTimeForDisplay:&displayed];
    while (source && CMTIME_IS_VALID(displayed) && CMTimeCompare(CMTimeAdd(displayed, step), time) <= 0
           && [_source hasNewPixelBufferForItemTime:time]) {
        CVPixelBufferRelease(source);
        source = [_source copyPixelBufferForItemTime:time itemTimeForDisplay:&displayed];
    }
    *shown = displayed;
    return source;
}

- (void)requestFramesAheadOfItemTime:(CMTime)time
{
    [_lock lock];
    if (!_composition || !CMTIME_IS_VALID(time)) {
        [_lock unlock];
        return;
    }
    CMTime step = RevenantFrameStep(_composition);
    if (CMTIME_IS_VALID(_position)) {
        CMTime gap = CMTimeSubtract(time, _position);
        if (CMTimeCompare(gap, CMTimeMultiplyByFloat64(step, -0.5)) < 0 || CMTimeCompare(gap, CMTimeMultiply(step, 2)) > 0)
            [self cancelPendingLocked];
    }
    _position = time;
    [_lock unlock];
    [self requestFrameForItemTime:time];
    [self requestFrameForItemTime:CMTimeAdd(time, step)];
}

- (void)requestFrameForItemTime:(CMTime)time
{
    [_lock lock];
    if (_error || !_composition || !CMTIME_IS_VALID(time)) {
        [_lock unlock];
        return;
    }
    CMTime step = RevenantFrameStep(_composition);
    if (_jobs.count >= 2 || (CMTIME_IS_VALID(_requestedTime) && RevenantCovers(_requestedTime, time, step))) {
        [_lock unlock];
        return;
    }
    CMTime shown = kCMTimeInvalid;
    CVPixelBufferRef source = [self sourceFrameAtTimeLocked:time shown:&shown];
    if (!source) {
        [_lock unlock];
        return;
    }
    CMTime frameTime = CMTIME_IS_VALID(shown) ? shown : time;
    AVVideoCompositionInstruction *instruction = RevenantInstructionAt(_composition, frameTime);
    BOOL notYet = CMTIME_IS_VALID(shown) && CMTimeCompare(shown, time) > 0;
    if (notYet || !instruction || (CMTIME_IS_VALID(_requestedTime) && CMTimeCompare(frameTime, _requestedTime) <= 0)) {
        CVPixelBufferRelease(source);
        [_lock unlock];
        return;
    }
    NSDictionary *frames = @{@(_sourceTrackID): [NSValue valueWithPointer:source]};
    AVAsynchronousVideoCompositionRequest *request = [[AVAsynchronousVideoCompositionRequest alloc]
        initWithRevenantRenderContext:_context time:frameTime instruction:instruction sources:frames samples:@{}];
    RevenantPlaybackJob *job = [[RevenantPlaybackJob alloc] init];
    job.generation = _generation;
    job.time = frameTime;
    job.source = source;
    job.request = request;
    [_jobs addObject:job];
    _requestedTime = frameTime;
    id compositor = _compositor;
    [_lock unlock];

    [request revenant_setCompletion:^{ [self finishJob:job]; }];
    dispatch_async(RevenantRenderQueue(), ^{
        [self startJob:job compositor:compositor];
    });
}

- (void)startJob:(RevenantPlaybackJob *)job compositor:(id)compositor
{
    [_lock lock];
    BOOL stale = job.generation != _generation;
    [_lock unlock];
    if (stale) {
        [job.request finishCancelledRequest];
        return;
    }
    [compositor startVideoCompositionRequest:job.request];
}

- (void)finishJob:(RevenantPlaybackJob *)job
{
    AVAsynchronousVideoCompositionRequest *request = job.request;
    NSError *error = [request revenant_error];
    BOOL cancelled = [request revenant_isCancelled];
    CVPixelBufferRef composed = (!error && !cancelled) ? [request revenant_composedFrame] : NULL;
    if (!error && !cancelled && !composed)
        error = RevenantCompositionError(@"the compositor finished a request without a frame");
    [_lock lock];
    [_jobs removeObjectIdenticalTo:job];
    BOOL current = job.generation == _generation;
    BOOL failed = error && current && !_error;
    if (failed)
        _error = error;
    RevenantReadyFrame *newest = _ready.lastObject;
    BOOL late = newest && newest.generation == job.generation && CMTimeCompare(job.time, newest.time) <= 0;
    if (composed && current && !late) {
        RevenantReadyFrame *frame = [[RevenantReadyFrame alloc] init];
        frame.time = job.time;
        frame.generation = job.generation;
        frame.buffer = (CVPixelBufferRef)CFRetain(composed);
        [_ready addObject:frame];
        if (_ready.count > 2)
            [_ready removeObjectAtIndex:0];
    }
    [_lock unlock];
    if (job.source) {
        CVPixelBufferRelease(job.source);
        job.source = NULL;
    }
    if (failed)
        dispatch_async(dispatch_get_main_queue(), ^{ [self failWith:error]; });
}

- (BOOL)hasComposedFrameForItemTime:(CMTime)time
{
    [self requestFramesAheadOfItemTime:time];
    [_lock lock];
    RevenantReadyFrame *frame = _error ? nil : [self readyFrameAtTimeLocked:time];
    BOOL fresh = frame && _composition && frame.generation == _generation && CMTimeCompare(frame.time, time) <= 0
        && RevenantOffers(_jobs, _generation, frame.time, time, RevenantFrameStep(_composition))
        && (!CMTIME_IS_VALID(_delivered) || CMTimeCompare(frame.time, _delivered) != 0);
    [_lock unlock];
    return fresh;
}

- (CVPixelBufferRef)copyComposedFrameForItemTime:(CMTime)time displayTime:(CMTime *)displayTime pixelFormat:(OSType)format
{
    [self requestFramesAheadOfItemTime:time];
    [_lock lock];
    RevenantReadyFrame *frame = _error ? nil : [self readyFrameAtTimeLocked:time];
    CVPixelBufferRef buffer = frame ? (CVPixelBufferRef)CFRetain(frame.buffer) : NULL;
    if (frame) {
        if (displayTime)
            *displayTime = frame.time;
        _delivered = frame.time;
    }
    OSType renderFormat = _renderFormat;
    [_lock unlock];
    if (buffer && format && format != renderFormat) {
        CVPixelBufferRef converted = RevenantConvertPixelBuffer(buffer, format);
        if (converted) {
            CVPixelBufferRelease(buffer);
            buffer = converted;
        }
    }
    return buffer;
}

@end

void RevenantDetachOverlay(AVPlayerLayer *layer)
{
    RevenantOverlayLayer *overlay = RevenantOverlayOf(layer);
    [overlay.engine detachLayer:layer];
}

RevenantPlaybackEngine *RevenantEngineOfItem(AVPlayerItem *item)
{
    return item ? objc_getAssociatedObject(item, &RevenantEngineKey) : nil;
}

void RevenantSetEngineOfItem(AVPlayerItem *item, RevenantPlaybackEngine *engine)
{
    objc_setAssociatedObject(item, &RevenantEngineKey, engine, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
