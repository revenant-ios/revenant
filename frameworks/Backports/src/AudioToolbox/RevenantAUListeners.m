#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <mach/mach_time.h>
#import <string.h>

static const OSStatus revenant_paramErr = -50;

@interface RevenantAUListener : NSObject
@property (nonatomic, assign) AUParameterListenerProc proc;
@property (nonatomic, assign) AUEventListenerProc eventProc;
@property (nonatomic, assign) void *userData;
@property (nonatomic, copy) AUParameterListenerBlock block;
@property (nonatomic, copy) AUEventListenerBlock eventBlock;
@property (nonatomic, strong) NSObject<OS_dispatch_queue> *queue;
@property (nonatomic, assign) CFRunLoopRef runLoop;
@property (nonatomic, copy) NSString *runLoopMode;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *registrations;
@property (nonatomic, assign) Float32 interval;
@property (nonatomic, assign) Float32 granularity;
@property (nonatomic, assign) BOOL events;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *pending;
@property (nonatomic, assign) BOOL scheduled;
@end

@implementation RevenantAUListener
@synthesize proc = _proc, eventProc = _eventProc, userData = _userData, block = _block, eventBlock = _eventBlock, queue = _queue,
    runLoop = _runLoop, runLoopMode = _runLoopMode, registrations = _registrations, interval = _interval,
    granularity = _granularity, events = _events, pending = _pending, scheduled = _scheduled;
@end

static NSMutableArray<RevenantAUListener *> *revenant_au_listeners(void)
{
    static NSMutableArray<RevenantAUListener *> *listeners;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        listeners = [NSMutableArray array];
    });
    return listeners;
}

static NSObject *revenant_au_lock(void)
{
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lock = [[NSObject alloc] init];
    });
    return lock;
}

static RevenantAUListener *revenant_au_object(AUParameterListenerRef ref)
{
    return (__bridge RevenantAUListener *)(void *)ref;
}

static AUParameterListenerRef revenant_au_reference(RevenantAUListener *listener)
{
    return (AUParameterListenerRef)(__bridge void *)listener;
}

static AudioUnitEvent revenant_au_parameter_event(const AudioUnitParameter *parameter)
{
    AudioUnitEvent event;
    memset(&event, 0, sizeof(event));
    event.mEventType = kAudioUnitEvent_ParameterValueChange;
    event.mArgument.mParameter = *parameter;
    return event;
}

static BOOL revenant_au_same_event(const AudioUnitEvent *left, const AudioUnitEvent *right)
{
    if (left->mEventType != right->mEventType) {
        return NO;
    }
    if (left->mEventType == kAudioUnitEvent_PropertyChange) {
        const AudioUnitProperty *a = &left->mArgument.mProperty;
        const AudioUnitProperty *b = &right->mArgument.mProperty;
        return a->mAudioUnit == b->mAudioUnit && a->mPropertyID == b->mPropertyID && a->mScope == b->mScope && a->mElement == b->mElement;
    }
    const AudioUnitParameter *a = &left->mArgument.mParameter;
    const AudioUnitParameter *b = &right->mArgument.mParameter;
    return a->mAudioUnit == b->mAudioUnit && a->mParameterID == b->mParameterID && a->mScope == b->mScope && a->mElement == b->mElement;
}

static NSData *revenant_au_event_data(const AudioUnitEvent *event)
{
    return [NSData dataWithBytes:event length:sizeof(AudioUnitEvent)];
}

static AudioUnitEvent revenant_au_event_from(NSData *data)
{
    AudioUnitEvent event;
    [data getBytes:&event length:sizeof(AudioUnitEvent)];
    return event;
}

static BOOL revenant_au_registered(NSArray<NSDictionary *> *registrations, void *object, const AudioUnitEvent *event)
{
    for (NSDictionary *registration in registrations) {
        AudioUnitEvent stored = revenant_au_event_from(registration[@"event"]);
        if ([registration[@"object"] pointerValue] == object && revenant_au_same_event(&stored, event)) {
            return YES;
        }
    }
    return NO;
}

static void revenant_au_call(RevenantAUListener *listener, void *object, const AudioUnitEvent *event, UInt64 hostTime,
    AudioUnitParameterValue value)
{
    if (listener.events) {
        if (listener.eventBlock) {
            listener.eventBlock(object, event, hostTime, value);
        } else if (listener.eventProc) {
            listener.eventProc(listener.userData, object, event, hostTime, value);
        }
        return;
    }
    AudioUnitParameter parameter = event->mArgument.mParameter;
    if (listener.block) {
        listener.block(object, &parameter, value);
    } else if (listener.proc) {
        listener.proc(listener.userData, object, &parameter, value);
    }
}

static void revenant_au_deliver(RevenantAUListener *listener, void *object, const AudioUnitEvent *event, UInt64 hostTime,
    AudioUnitParameterValue value)
{
    AudioUnitEvent copy = *event;
    void (^call)(void) = ^{
        revenant_au_call(listener, object, &copy, hostTime, value);
    };
    if (listener.runLoop && CFRunLoopGetCurrent() != listener.runLoop) {
        CFStringRef mode = listener.runLoopMode ? (__bridge CFStringRef)listener.runLoopMode : kCFRunLoopCommonModes;
        CFRunLoopPerformBlock(listener.runLoop, mode, call);
        CFRunLoopWakeUp(listener.runLoop);
    } else if (listener.queue && !(listener.queue == dispatch_get_main_queue() && [NSThread isMainThread])) {
        dispatch_async(listener.queue, call);
    } else {
        call();
    }
}

static void revenant_au_fire(RevenantAUListener *listener);

static void revenant_au_schedule_fire(RevenantAUListener *listener)
{
    if (listener.runLoop) {
        CFRunLoopTimerRef timer = CFRunLoopTimerCreateWithHandler(kCFAllocatorDefault,
            CFAbsoluteTimeGetCurrent() + listener.interval, 0, 0, 0, ^(CFRunLoopTimerRef timer) {
                revenant_au_fire(listener);
            });
        CFRunLoopAddTimer(listener.runLoop, timer, listener.runLoopMode ? (__bridge CFStringRef)listener.runLoopMode : kCFRunLoopCommonModes);
        CFRelease(timer);
        return;
    }
    dispatch_queue_t queue = listener.queue ?: dispatch_get_main_queue();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(listener.interval * NSEC_PER_SEC)), queue, ^{
        revenant_au_fire(listener);
    });
}

static void revenant_au_fire(RevenantAUListener *listener)
{
    NSArray<NSDictionary *> *deliveries;
    @synchronized (revenant_au_lock()) {
        deliveries = [listener.pending copy];
        listener.pending = [NSMutableArray array];
        listener.scheduled = NO;
    }
    for (NSDictionary *delivery in deliveries) {
        AudioUnitEvent event = revenant_au_event_from(delivery[@"event"]);
        revenant_au_deliver(listener, [delivery[@"object"] pointerValue], &event, [delivery[@"host"] unsignedLongLongValue],
            [delivery[@"value"] floatValue]);
    }
}

static void revenant_au_schedule(RevenantAUListener *listener, void *object, const AudioUnitEvent *event, UInt64 hostTime,
    AudioUnitParameterValue value)
{
    BOOL coalesce = listener.interval > 0 && (!listener.events || listener.granularity > 0);
    if (!coalesce) {
        revenant_au_deliver(listener, object, event, hostTime, value);
        return;
    }
    @synchronized (revenant_au_lock()) {
        NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
        for (NSDictionary *delivery in listener.pending) {
            AudioUnitEvent stored = revenant_au_event_from(delivery[@"event"]);
            if ([delivery[@"object"] pointerValue] != object || !revenant_au_same_event(&stored, event)) {
                [kept addObject:delivery];
            }
        }
        [kept addObject:@{@"object": [NSValue valueWithPointer:object],
            @"event": revenant_au_event_data(event),
            @"host": @(hostTime),
            @"value": @(value)}];
        listener.pending = kept;
        if (listener.scheduled) {
            return;
        }
        listener.scheduled = YES;
    }
    revenant_au_schedule_fire(listener);
}

static void revenant_au_notify(AUParameterListenerRef sender, void *sendingObject, const AudioUnitEvent *event)
{
    AudioUnitParameterValue value = 0;
    if (event->mEventType == kAudioUnitEvent_ParameterValueChange) {
        const AudioUnitParameter *parameter = &event->mArgument.mParameter;
        AudioUnitGetParameter(parameter->mAudioUnit, parameter->mParameterID, parameter->mScope, parameter->mElement, &value);
    }
    UInt64 hostTime = mach_absolute_time();
    NSMutableArray<RevenantAUListener *> *listeners = [NSMutableArray array];
    NSMutableArray<NSValue *> *objects = [NSMutableArray array];
    @synchronized (revenant_au_lock()) {
        for (RevenantAUListener *listener in revenant_au_listeners()) {
            BOOL sending = sender != NULL && revenant_au_reference(listener) == sender;
            for (NSDictionary *registration in listener.registrations) {
                AudioUnitEvent stored = revenant_au_event_from(registration[@"event"]);
                if (!revenant_au_same_event(&stored, event)) {
                    continue;
                }
                void *object = [registration[@"object"] pointerValue];
                if (sending && object == sendingObject) {
                    continue;
                }
                [listeners addObject:listener];
                [objects addObject:[NSValue valueWithPointer:object]];
            }
        }
    }
    for (NSUInteger index = 0; index < listeners.count; index++) {
        void *object = [objects[index] pointerValue];
        revenant_au_schedule(listeners[index], object, event, hostTime, value);
    }
}

static RevenantAUListener *revenant_au_create(Float32 interval, Float32 granularity, BOOL events)
{
    RevenantAUListener *listener = [[RevenantAUListener alloc] init];
    listener.interval = interval;
    listener.granularity = granularity;
    listener.events = events;
    listener.pending = [NSMutableArray array];
    listener.registrations = [NSMutableArray array];
    return listener;
}

static OSStatus revenant_au_publish(RevenantAUListener *listener, AUParameterListenerRef *outListener)
{
    @synchronized (revenant_au_lock()) {
        [revenant_au_listeners() addObject:listener];
    }
    *outListener = revenant_au_reference(listener);
    return noErr;
}

static OSStatus revenant_au_add(AUParameterListenerRef inListener, void *inObject, const AudioUnitEvent *inEvent)
{
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil || inEvent == NULL) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        [listener.registrations addObject:@{@"object": [NSValue valueWithPointer:inObject], @"event": revenant_au_event_data(inEvent)}];
    }
    return noErr;
}

static OSStatus revenant_au_remove(AUParameterListenerRef inListener, void *inObject, const AudioUnitEvent *inEvent)
{
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil || inEvent == NULL) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
        for (NSDictionary *registration in listener.registrations) {
            AudioUnitEvent stored = revenant_au_event_from(registration[@"event"]);
            BOOL same = [registration[@"object"] pointerValue] == inObject && revenant_au_same_event(&stored, inEvent);
            if (!same) {
                [kept addObject:registration];
            }
        }
        listener.registrations = kept;
    }
    return noErr;
}

OSStatus AUListenerCreate(AUParameterListenerProc inProc, void *inUserData, CFRunLoopRef inRunLoop, CFStringRef inRunLoopMode,
    Float32 inNotificationInterval, AUParameterListenerRef *outListener)
{
    if (inProc == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = revenant_au_create(inNotificationInterval, 0, NO);
    listener.proc = inProc;
    listener.userData = inUserData;
    listener.runLoop = inRunLoop;
    listener.runLoopMode = (__bridge NSString *)inRunLoopMode;
    return revenant_au_publish(listener, outListener);
}

OSStatus AUListenerCreateWithDispatchQueue(AUParameterListenerRef *outListener, Float32 inNotificationInterval,
    dispatch_queue_t inDispatchQueue, AUParameterListenerBlock inBlock)
{
    if (inBlock == NULL || inDispatchQueue == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = revenant_au_create(inNotificationInterval, 0, NO);
    listener.block = inBlock;
    listener.queue = inDispatchQueue;
    return revenant_au_publish(listener, outListener);
}

OSStatus AUEventListenerCreate(AUEventListenerProc inProc, void *inUserData, CFRunLoopRef inRunLoop, CFStringRef inRunLoopMode,
    Float32 inNotificationInterval, Float32 inValueChangeGranularity, AUEventListenerRef *outListener)
{
    if (inProc == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = revenant_au_create(inNotificationInterval, inValueChangeGranularity, YES);
    listener.eventProc = inProc;
    listener.userData = inUserData;
    listener.runLoop = inRunLoop;
    listener.runLoopMode = (__bridge NSString *)inRunLoopMode;
    return revenant_au_publish(listener, outListener);
}

OSStatus AUEventListenerCreateWithDispatchQueue(AUEventListenerRef *outListener, Float32 inNotificationInterval,
    Float32 inValueChangeGranularity, dispatch_queue_t inDispatchQueue, AUEventListenerBlock inBlock)
{
    if (inBlock == NULL || inDispatchQueue == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = revenant_au_create(inNotificationInterval, inValueChangeGranularity, YES);
    listener.eventBlock = inBlock;
    listener.queue = inDispatchQueue;
    return revenant_au_publish(listener, outListener);
}

OSStatus AUListenerDispose(AUParameterListenerRef inListener)
{
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        [revenant_au_listeners() removeObjectIdenticalTo:listener];
    }
    return noErr;
}

OSStatus AUListenerAddParameter(AUParameterListenerRef inListener, void *inObject, const AudioUnitParameter *inParameter)
{
    if (inParameter == NULL) {
        return revenant_paramErr;
    }
    AudioUnitEvent event = revenant_au_parameter_event(inParameter);
    return revenant_au_add(inListener, inObject, &event);
}

OSStatus AUListenerRemoveParameter(AUParameterListenerRef inListener, void *inObject, const AudioUnitParameter *inParameter)
{
    if (inParameter == NULL) {
        return revenant_paramErr;
    }
    AudioUnitEvent event = revenant_au_parameter_event(inParameter);
    return revenant_au_remove(inListener, inObject, &event);
}

OSStatus AUEventListenerAddEventType(AUEventListenerRef inListener, void *inObject, const AudioUnitEvent *inEvent)
{
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil || inEvent == NULL) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        if (revenant_au_registered(listener.registrations, inObject, inEvent)) {
            return revenant_paramErr;
        }
    }
    return revenant_au_add(inListener, inObject, inEvent);
}

OSStatus AUEventListenerRemoveEventType(AUEventListenerRef inListener, void *inObject, const AudioUnitEvent *inEvent)
{
    return revenant_au_remove(inListener, inObject, inEvent);
}

OSStatus AUParameterSet(AUParameterListenerRef inSendingListener, void *inSendingObject, const AudioUnitParameter *inParameter,
    AudioUnitParameterValue inValue, UInt32 inBufferOffsetInFrames)
{
    if (inParameter == NULL) {
        return revenant_paramErr;
    }
    OSStatus status = AudioUnitSetParameter(inParameter->mAudioUnit, inParameter->mParameterID, inParameter->mScope,
        inParameter->mElement, inValue, inBufferOffsetInFrames);
    if (status != noErr) {
        return status;
    }
    AudioUnitEvent event = revenant_au_parameter_event(inParameter);
    revenant_au_notify(inSendingListener, inSendingObject, &event);
    return noErr;
}

OSStatus AUParameterListenerNotify(AUParameterListenerRef inSendingListener, void *inSendingObject, const AudioUnitParameter *inParameter)
{
    if (inParameter == NULL) {
        return revenant_paramErr;
    }
    AudioUnitEvent event = revenant_au_parameter_event(inParameter);
    revenant_au_notify(inSendingListener, inSendingObject, &event);
    return noErr;
}

OSStatus AUEventListenerNotify(AUEventListenerRef inSendingListener, void *inSendingObject, const AudioUnitEvent *inEvent)
{
    if (inEvent == NULL) {
        return revenant_paramErr;
    }
    revenant_au_notify(inSendingListener, inSendingObject, inEvent);
    return noErr;
}
