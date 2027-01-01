#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "RevenantLegibleOutput.h"

static const NSTimeInterval RevenantLegiblePausedCheck = 0.5;
static const NSTimeInterval RevenantLegibleSelectionCheck = 2.0;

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
        self->_cues = @[];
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
        self->_cues = nil;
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

- (void)revenant_tick
{
    AVPlayerItem *item = _item;
    if (!_attached || !item)
        return;
    CMPersistentTrackID track = [self revenant_selectedTrackID:item];
    if (track != _cueTrack) {
        _cueTrack = track;
        _next = 0;
        _lastTime = kCMTimeInvalid;
        _cues = RevenantReadLegibleCues(item.asset, track);
    }
    CMTime now = item.currentTime;
    if (!CMTIME_IS_VALID(now) || CMTIME_IS_INDEFINITE(now)) {
        [self revenant_arm:RevenantLegiblePausedCheck];
        return;
    }
    BOOL progressed = CMTIME_IS_VALID(_lastTime) && CMTimeCompare(now, _lastTime) != 0;
    if (CMTimeCompare(now, _lastTime) < 0) {
        NSUInteger index = 0;
        while (index < _cues.count && CMTimeCompare(((RevenantLegibleCue *)_cues[index]).start, now) <= 0)
            index++;
        _next = index;
    }
    _lastTime = now;
    CMTime horizon = CMTimeAdd(now, CMTimeMakeWithSeconds(_advanceInterval, 1000));
    while (_next < _cues.count) {
        RevenantLegibleCue *cue = _cues[_next];
        if (CMTimeCompare(cue.start, horizon) > 0)
            break;
        _next++;
        NSArray *natives = (_nativeSubtypes.count && cue.sample) ? @[(__bridge id)cue.sample] : @[];
        NSAttributedString *text = [[NSAttributedString alloc] initWithString:cue.text];
        id<AVPlayerItemLegibleOutputPushDelegate> delegate = _delegate;
        dispatch_queue_t queue = _delegateQueue;
        CMTime start = cue.start;
        if (delegate && queue)
            dispatch_async(queue, ^{
                [delegate legibleOutput:self didOutputAttributedStrings:@[text] nativeSampleBuffers:natives forItemTime:start];
            });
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
