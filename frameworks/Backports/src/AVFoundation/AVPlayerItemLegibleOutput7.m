#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "RevenantLegibleOutput.h"

static const NSTimeInterval RevenantLegiblePausedCheck = 0.5;
static const NSTimeInterval RevenantLegibleSelectionCheck = 2.0;
static const NSTimeInterval RevenantLegibleFirstRetry = 0.5;
static const NSTimeInterval RevenantLegibleLongestRetry = 32.0;
static const NSTimeInterval RevenantLegibleJump = 1.0;

@implementation RevenantLegibleCue

@synthesize start = _start;
@synthesize text = _text;
@synthesize sample = _sample;

- (instancetype)initWithStart:(CMTime)start text:(NSString *)text sample:(CMSampleBufferRef)sample
{
    if ((self = [super init])) {
        _start = start;
        _text = [text copy];
        _sample = sample ? (CMSampleBufferRef)CFRetain(sample) : NULL;
    }
    return self;
}

- (void)dealloc
{
    if (_sample)
        CFRelease(_sample);
}

@end

@implementation AVPlayerItemLegibleOutput {
    NSArray *_nativeSubtypes;
    __weak id<AVPlayerItemLegibleOutputPushDelegate> _delegate;
    dispatch_queue_t _delegateQueue;
    NSTimeInterval _advanceInterval;
    BOOL _suppressesPlayerRendering;
    dispatch_queue_t _queue;
    __weak AVPlayerItem *_item;
    NSArray *_cues;
    CMPersistentTrackID _cueTrack;
    BOOL _cuesLoaded;
    BOOL _justLoaded;
    NSInteger _lastCue;
    BOOL _reading;
    NSUInteger _generation;
    NSTimeInterval _retryDelay;
    NSUInteger _next;
    dispatch_source_t _timer;
    CMTime _lastTime;
    BOOL _attached;
}

- (instancetype)initWithMediaSubtypesForNativeRepresentation:(NSArray *)subtypes
{
    if ((self = [super init])) {
        _nativeSubtypes = [subtypes copy] ?: @[];
        _queue = dispatch_queue_create("revenant.legible.output", DISPATCH_QUEUE_SERIAL);
        _cueTrack = kCMPersistentTrackID_Invalid;
    }
    return self;
}

- (instancetype)init
{
    return [self initWithMediaSubtypesForNativeRepresentation:@[]];
}

- (void)dealloc
{
    dispatch_source_t timer = _timer;
    if (timer)
        dispatch_source_cancel(timer);
}

- (id<AVPlayerItemLegibleOutputPushDelegate>)delegate
{
    return _delegate;
}

- (dispatch_queue_t)delegateQueue
{
    return _delegateQueue;
}

- (void)setDelegate:(id<AVPlayerItemLegibleOutputPushDelegate>)delegate queue:(dispatch_queue_t)delegateQueue
{
    _delegate = delegate;
    _delegateQueue = delegateQueue;
}

- (NSTimeInterval)advanceIntervalForDelegateInvocation
{
    return _advanceInterval;
}

- (void)setAdvanceIntervalForDelegateInvocation:(NSTimeInterval)interval
{
    _advanceInterval = interval;
}

- (BOOL)suppressesPlayerRendering
{
    return _suppressesPlayerRendering;
}

- (void)setSuppressesPlayerRendering:(BOOL)suppresses
{
    _suppressesPlayerRendering = suppresses;
}

- (void)revenant_attachToItem:(AVPlayerItem *)item
{
    dispatch_async(_queue, ^{
        self->_item = item;
        self->_attached = YES;
        self->_lastTime = kCMTimeInvalid;
        self->_cueTrack = kCMPersistentTrackID_Invalid;
        [self revenant_forgetCues];
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self->_queue);
        __weak AVPlayerItemLegibleOutput *weakSelf = self;
        dispatch_source_set_event_handler(timer, ^{
            AVPlayerItemLegibleOutput *output = weakSelf;
            if (!output) {
                dispatch_source_cancel(timer);
                return;
            }
            [output revenant_tick];
        });
        self->_timer = timer;
        dispatch_resume(timer);
        [self revenant_tick];
    });
}

- (void)revenant_detach
{
    dispatch_async(_queue, ^{
        self->_attached = NO;
        if (self->_timer) {
            dispatch_source_cancel(self->_timer);
            self->_timer = NULL;
        }
        self->_item = nil;
        [self revenant_forgetCues];
    });
}

- (void)revenant_selectionChanged
{
    dispatch_async(_queue, ^{
        [self revenant_tick];
    });
}

- (void)revenant_arm:(NSTimeInterval)delay
{
    if (!_timer)
        return;
    dispatch_source_set_timer(_timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(delay, 0.001) * NSEC_PER_SEC)),
                              DISPATCH_TIME_FOREVER, 2 * NSEC_PER_MSEC);
}

- (CMPersistentTrackID)revenant_selectedTrackID:(AVPlayerItem *)item
{
    AVMediaSelectionGroup *group = [item.asset mediaSelectionGroupForMediaCharacteristic:AVMediaCharacteristicLegible];
    if (!group)
        return kCMPersistentTrackID_Invalid;
    AVMediaSelectionOption *selected = nil;
    if ([item respondsToSelector:@selector(selectedMediaOptionInMediaSelectionGroup:)])
        selected = [item selectedMediaOptionInMediaSelectionGroup:group];
    else if ([item respondsToSelector:@selector(currentMediaSelection)])
        selected = [[item currentMediaSelection] selectedMediaOptionInMediaSelectionGroup:group];
    if (!selected || ![selected respondsToSelector:@selector(trackID)])
        return kCMPersistentTrackID_Invalid;
    return (CMPersistentTrackID)[(id)selected trackID];
}

- (void)revenant_deliver:(RevenantLegibleCue *)cue
{
    NSArray *strings = cue.text.length ? @[[[NSAttributedString alloc] initWithString:cue.text]] : @[];
    NSArray *natives = (_nativeSubtypes.count && cue.sample && strings.count) ? @[(__bridge id)cue.sample] : @[];
    id<AVPlayerItemLegibleOutputPushDelegate> delegate = _delegate;
    dispatch_queue_t queue = _delegateQueue;
    CMTime start = cue.start;
    if (delegate && queue)
        dispatch_async(queue, ^{
            [delegate legibleOutput:self didOutputAttributedStrings:strings nativeSampleBuffers:natives forItemTime:start];
        });
}

- (void)revenant_forgetCues
{
    _cues = nil;
    _cuesLoaded = NO;
    _justLoaded = NO;
    _reading = NO;
    _generation++;
    _next = 0;
    _lastCue = -1;
    _retryDelay = RevenantLegibleFirstRetry;
}

- (void)revenant_startReadForTrack:(CMPersistentTrackID)track asset:(AVAsset *)asset
{
    if (_reading)
        return;
    _reading = YES;
    NSUInteger generation = _generation;
    __weak AVPlayerItemLegibleOutput *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *cues = RevenantReadLegibleCues(asset, track);
        AVPlayerItemLegibleOutput *output = weakSelf;
        if (!output)
            return;
        dispatch_async(output->_queue, ^{
            [output revenant_readFinished:cues generation:generation];
        });
    });
}

- (void)revenant_readFinished:(NSArray *)cues generation:(NSUInteger)generation
{
    if (generation != _generation)
        return;
    _reading = NO;
    if (!cues) {
        [self revenant_arm:_retryDelay];
        _retryDelay = MIN(_retryDelay * 2, RevenantLegibleLongestRetry);
        return;
    }
    _cues = cues;
    _cuesLoaded = YES;
    _justLoaded = YES;
    _next = 0;
    [self revenant_tick];
}

- (void)revenant_tick
{
    AVPlayerItem *item = _item;
    if (!_attached || !item)
        return;
    if (item.status != AVPlayerItemStatusReadyToPlay) {
        [self revenant_arm:RevenantLegiblePausedCheck];
        return;
    }
    CMPersistentTrackID track = [self revenant_selectedTrackID:item];
    if (track != _cueTrack) {
        _cueTrack = track;
        _lastTime = kCMTimeInvalid;
        [self revenant_forgetCues];
    }
    if (!_cuesLoaded) {
        if (track == kCMPersistentTrackID_Invalid) {
            _cues = @[];
            _cuesLoaded = YES;
        } else {
            [self revenant_startReadForTrack:track asset:item.asset];
            return;
        }
    }
    CMTime now = item.currentTime;
    if (!CMTIME_IS_VALID(now) || CMTIME_IS_INDEFINITE(now)) {
        [self revenant_arm:RevenantLegiblePausedCheck];
        return;
    }
    BOOL progressed = CMTIME_IS_VALID(_lastTime) && CMTimeCompare(now, _lastTime) != 0;
    BOOL jumped = !CMTIME_IS_VALID(_lastTime) || CMTimeCompare(now, _lastTime) < 0
        || CMTimeGetSeconds(CMTimeSubtract(now, _lastTime)) > RevenantLegibleJump;
    if (_justLoaded || jumped) {
        _justLoaded = NO;
        NSInteger active = -1;
        for (NSUInteger index = 0; index < _cues.count; index++) {
            if (CMTimeCompare(((RevenantLegibleCue *)_cues[index]).start, now) > 0)
                break;
            active = (NSInteger)index;
        }
        if (active >= 0 && active != _lastCue)
            [self revenant_deliver:_cues[(NSUInteger)active]];
        _lastCue = active;
        _next = active >= 0 ? (NSUInteger)active + 1 : 0;
    }
    _lastTime = now;
    CMTime horizon = CMTimeAdd(now, CMTimeMakeWithSeconds(_advanceInterval, 1000));
    while (_next < _cues.count) {
        RevenantLegibleCue *cue = _cues[_next];
        if (CMTimeCompare(cue.start, horizon) > 0)
            break;
        _lastCue = (NSInteger)_next;
        _next++;
        [self revenant_deliver:cue];
    }
    if (_next >= _cues.count) {
        [self revenant_arm:RevenantLegibleSelectionCheck];
        return;
    }
    if (!progressed) {
        [self revenant_arm:RevenantLegiblePausedCheck];
        return;
    }
    RevenantLegibleCue *next = _cues[_next];
    NSTimeInterval untilNext = CMTimeGetSeconds(CMTimeSubtract(next.start, CMTimeAdd(now, CMTimeMakeWithSeconds(_advanceInterval, 1000))));
    [self revenant_arm:untilNext];
}

@end
