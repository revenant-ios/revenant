#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

static const OSStatus revenant_paramErr = -50;

@interface RevenantAUListener : NSObject
@property (nonatomic, assign) AUParameterListenerProc proc;
@property (nonatomic, assign) void *userData;
@property (nonatomic, copy) AUParameterListenerBlock block;
@property (nonatomic, strong) NSObject<OS_dispatch_queue> *queue;
@property (nonatomic, assign) CFRunLoopRef runLoop;
@property (nonatomic, copy) NSString *runLoopMode;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *registrations;
@property (nonatomic, assign) Float32 interval;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *pending;
@property (nonatomic, assign) BOOL scheduled;
@end

@implementation RevenantAUListener
@synthesize proc = _proc, userData = _userData, block = _block, queue = _queue, runLoop = _runLoop, runLoopMode = _runLoopMode,
    registrations = _registrations, interval = _interval, pending = _pending, scheduled = _scheduled;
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

static BOOL revenant_au_same_parameter(NSData *stored, const AudioUnitParameter *parameter)
{
    return stored.length == sizeof(AudioUnitParameter) && memcmp(stored.bytes, parameter, sizeof(AudioUnitParameter)) == 0;
}

static void revenant_au_call(RevenantAUListener *listener, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    if (listener.block) {
        listener.block(object, parameter, value);
    } else if (listener.proc) {
        listener.proc(listener.userData, object, parameter, value);
    }
}

static void revenant_au_deliver(RevenantAUListener *listener, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    AudioUnitParameter copy = *parameter;
    void (^call)(void) = ^{
        revenant_au_call(listener, object, &copy, value);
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
        AudioUnitParameter parameter;
        [delivery[@"parameter"] getBytes:&parameter length:sizeof(parameter)];
        revenant_au_deliver(listener, [delivery[@"object"] pointerValue], &parameter, [delivery[@"value"] floatValue]);
    }
}

static void revenant_au_schedule(RevenantAUListener *listener, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    if (listener.interval <= 0) {
        revenant_au_deliver(listener, object, parameter, value);
        return;
    }
    @synchronized (revenant_au_lock()) {
        NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
        for (NSDictionary *delivery in listener.pending) {
            if ([delivery[@"object"] pointerValue] != object || !revenant_au_same_parameter(delivery[@"parameter"], parameter)) {
                [kept addObject:delivery];
            }
        }
        [kept addObject:@{@"object": [NSValue valueWithPointer:object],
            @"parameter": [NSData dataWithBytes:parameter length:sizeof(AudioUnitParameter)],
            @"value": @(value)}];
        listener.pending = kept;
        if (listener.scheduled) {
            return;
        }
        listener.scheduled = YES;
    }
    revenant_au_schedule_fire(listener);
}

static void revenant_au_notify(AUParameterListenerRef sender, void *sendingObject, const AudioUnitParameter *parameter)
{
    AudioUnitParameterValue value = 0;
    AudioUnitGetParameter(parameter->mAudioUnit, parameter->mParameterID, parameter->mScope, parameter->mElement, &value);
    NSMutableArray<RevenantAUListener *> *listeners = [NSMutableArray array];
    NSMutableArray<NSArray *> *deliveries = [NSMutableArray array];
    @synchronized (revenant_au_lock()) {
        for (RevenantAUListener *listener in revenant_au_listeners()) {
            BOOL sending = sender != NULL && revenant_au_reference(listener) == sender;
            NSMutableArray *objects = [NSMutableArray array];
            for (NSDictionary *registration in listener.registrations) {
                if (!revenant_au_same_parameter(registration[@"parameter"], parameter)) {
                    continue;
                }
                void *object = [registration[@"object"] pointerValue];
                if (sending && object == sendingObject) {
                    continue;
                }
                [objects addObject:[NSValue valueWithPointer:object]];
            }
            for (NSValue *object in objects) {
                [listeners addObject:listener];
                [deliveries addObject:@[object]];
            }
        }
    }
    for (NSUInteger index = 0; index < listeners.count; index++) {
        void *object = [deliveries[index][0] pointerValue];
        revenant_au_schedule(listeners[index], object, parameter, value);
    }
}

OSStatus AUListenerCreate(AUParameterListenerProc inProc, void *inUserData, CFRunLoopRef inRunLoop, CFStringRef inRunLoopMode,
    Float32 inNotificationInterval, AUParameterListenerRef *outListener)
{
    if (inProc == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = [[RevenantAUListener alloc] init];
    listener.proc = inProc;
    listener.userData = inUserData;
    listener.runLoop = inRunLoop;
    listener.runLoopMode = (__bridge NSString *)inRunLoopMode;
    listener.interval = inNotificationInterval;
    listener.pending = [NSMutableArray array];
    listener.registrations = [NSMutableArray array];
    @synchronized (revenant_au_lock()) {
        [revenant_au_listeners() addObject:listener];
    }
    *outListener = revenant_au_reference(listener);
    return noErr;
}

OSStatus AUListenerCreateWithDispatchQueue(AUParameterListenerRef *outListener, Float32 inNotificationInterval,
    dispatch_queue_t inDispatchQueue, AUParameterListenerBlock inBlock)
{
    if (inBlock == NULL || inDispatchQueue == NULL || outListener == NULL) {
        return revenant_paramErr;
    }
    RevenantAUListener *listener = [[RevenantAUListener alloc] init];
    listener.block = inBlock;
    listener.queue = inDispatchQueue;
    listener.interval = inNotificationInterval;
    listener.pending = [NSMutableArray array];
    listener.registrations = [NSMutableArray array];
    @synchronized (revenant_au_lock()) {
        [revenant_au_listeners() addObject:listener];
    }
    *outListener = revenant_au_reference(listener);
    return noErr;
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
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil || inParameter == NULL) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        [listener.registrations addObject:@{@"object": [NSValue valueWithPointer:inObject],
            @"parameter": [NSData dataWithBytes:inParameter length:sizeof(AudioUnitParameter)]}];
    }
    return noErr;
}

OSStatus AUListenerRemoveParameter(AUParameterListenerRef inListener, void *inObject, const AudioUnitParameter *inParameter)
{
    RevenantAUListener *listener = revenant_au_object(inListener);
    if (listener == nil || inParameter == NULL) {
        return revenant_paramErr;
    }
    @synchronized (revenant_au_lock()) {
        NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
        for (NSDictionary *registration in listener.registrations) {
            BOOL same = [registration[@"object"] pointerValue] == inObject && revenant_au_same_parameter(registration[@"parameter"], inParameter);
            if (!same) {
                [kept addObject:registration];
            }
        }
        listener.registrations = kept;
    }
    return noErr;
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
    revenant_au_notify(inSendingListener, inSendingObject, inParameter);
    return noErr;
}

OSStatus AUParameterListenerNotify(AUParameterListenerRef inSendingListener, void *inSendingObject, const AudioUnitParameter *inParameter)
{
    if (inParameter == NULL) {
        return revenant_paramErr;
    }
    revenant_au_notify(inSendingListener, inSendingObject, inParameter);
    return noErr;
}
