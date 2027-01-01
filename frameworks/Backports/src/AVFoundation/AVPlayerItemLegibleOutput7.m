#include "../setup.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import "RevenantLegibleOutput.h"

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
    id<AVPlayerItemLegibleOutputPushDelegate> _delegate;
    dispatch_queue_t _delegateQueue;
    NSTimeInterval _advanceInterval;
    BOOL _suppressesPlayerRendering;
    dispatch_queue_t _queue;
    __weak AVPlayerItem *_item;
    NSArray *_cues;
    NSUInteger _next;
    dispatch_source_t _timer;
    CMTime _lastTime;
}

- (instancetype)initWithMediaSubtypesForNativeRepresentation:(NSArray *)subtypes
{
    if ((self = [super init])) {
        _nativeSubtypes = [subtypes copy] ?: @[];
        _queue = dispatch_queue_create("revenant.legible.output", DISPATCH_QUEUE_SERIAL);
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
        self->_next = 0;
        self->_lastTime = kCMTimeZero;
        self->_cues = RevenantReadLegibleCues(item.asset);
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self->_queue);
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0), 20 * NSEC_PER_MSEC, 5 * NSEC_PER_MSEC);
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
    });
}

- (void)revenant_detach
{
    dispatch_async(_queue, ^{
        if (self->_timer) {
            dispatch_source_cancel(self->_timer);
            self->_timer = NULL;
        }
        self->_item = nil;
        self->_cues = nil;
    });
}

- (void)revenant_tick
{
    CMTime now = _item.currentTime;
    if (!CMTIME_IS_VALID(now) || CMTIME_IS_INDEFINITE(now))
        return;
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
}

@end
