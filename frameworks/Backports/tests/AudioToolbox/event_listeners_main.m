#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <mach/mach_time.h>

static AudioUnit unit;
static AudioUnitParameter parameter;
static int delivered;
static float lastValue;
static NSMutableArray<NSString *> *lines;

static void note(const char *format, ...)
{
    char buffer[256];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(buffer, sizeof(buffer), format, arguments);
    va_end(arguments);
    [lines addObject:[NSString stringWithUTF8String:buffer]];
}

static void flush(void)
{
    for (NSString *line in [lines sortedArrayUsingSelector:@selector(compare:)]) {
        printf("%s\n", line.UTF8String);
    }
    [lines removeAllObjects];
}

static void record(const char *label, void *object, const AudioUnitEvent *event, UInt64 hostTime, AudioUnitParameterValue value)
{
    delivered++;
    lastValue = value;
    note("  %s object=%p type=%u parameter=%u value=%.4f host=%s", label, object, (unsigned int)event->mEventType,
        (unsigned int)event->mArgument.mParameter.mParameterID, value, hostTime != 0 ? "set" : "zero");
}

static void plain_proc(void *userData, void *object, const AudioUnitEvent *event, UInt64 hostTime, AudioUnitParameterValue value)
{
    record((const char *)userData, object, event, hostTime, value);
}

static void other_proc(void *userData, void *object, const AudioUnitEvent *event, UInt64 hostTime, AudioUnitParameterValue value)
{
    record((const char *)userData, object, event, hostTime, value);
}

static void param_proc(void *userData, void *object, const AudioUnitParameter *inParameter, AudioUnitParameterValue value)
{
    delivered++;
    lastValue = value;
    note("  %s parameter listener object=%p value=%.4f", (const char *)userData, object, value);
}

static void pump(double seconds)
{
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, seconds, false);
}

static void report(const char *label, OSStatus status)
{
    printf("%s -> %d\n", label, (int)status);
}

static void burst(AUEventListenerRef listener)
{
    delivered = 0;
    for (int index = 1; index <= 10; index++) {
        AUParameterSet(NULL, NULL, &parameter, 0.1f * index, 0);
    }
    pump(0.5);
    flush();
    printf("  burst delivered %d last %.2f\n", delivered, lastValue);
}

int main(void)
{
    @autoreleasepool {
        lines = [NSMutableArray array];
        AudioComponentDescription description = {kAudioUnitType_Effect, kAudioUnitSubType_Delay, kAudioUnitManufacturer_Apple, 0, 0};
        AudioComponentInstanceNew(AudioComponentFindNext(NULL, &description), &unit);
        AudioUnitInitialize(unit);
        parameter = (AudioUnitParameter){unit, 0, kAudioUnitScope_Global, 0};
        AudioUnitEvent change = {kAudioUnitEvent_ParameterValueChange, {.mParameter = parameter}};
        AudioUnitEvent begin = {kAudioUnitEvent_BeginParameterChangeGesture, {.mParameter = parameter}};
        AudioUnitEvent property = {kAudioUnitEvent_PropertyChange, {.mProperty = {unit, kAudioUnitProperty_Latency, kAudioUnitScope_Global, 0}}};

        AUEventListenerRef plain = NULL;
        report("create plain", AUEventListenerCreate(plain_proc, "plain", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.0f, 0.0f, &plain));
        report("add parameter", AUListenerAddParameter(plain, NULL, &parameter));
        report("add change after the parameter", AUEventListenerAddEventType(plain, NULL, &change));
        printf("set 0.5\n");
        delivered = 0;
        AUParameterSet(NULL, NULL, &parameter, 0.5f, 0);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        printf("notify begin, not registered\n");
        delivered = 0;
        report("notify begin", AUEventListenerNotify(NULL, NULL, &begin));
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        report("add begin", AUEventListenerAddEventType(plain, NULL, &begin));
        printf("notify begin, registered\n");
        delivered = 0;
        AUEventListenerNotify(NULL, NULL, &begin);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        report("remove begin", AUEventListenerRemoveEventType(plain, NULL, &begin));
        printf("notify begin, removed\n");
        delivered = 0;
        AUEventListenerNotify(NULL, NULL, &begin);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        printf("notify property change, not registered\n");
        delivered = 0;
        AUEventListenerNotify(NULL, NULL, &property);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);

        AUEventListenerRef sender = NULL;
        AUEventListenerCreate(other_proc, "other", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.0f, 0.0f, &sender);
        AUListenerAddParameter(sender, (void *)0x1234, &parameter);
        AUEventListenerAddEventType(sender, (void *)0x1234, &change);
        AUEventListenerRef other = NULL;
        AUEventListenerCreate(other_proc, "other", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.0f, 0.0f, &other);
        AUListenerAddParameter(other, (void *)0x1234, &parameter);
        AUEventListenerAddEventType(other, (void *)0x1234, &change);
        printf("notify from listener with object 0x1234\n");
        delivered = 0;
        AUEventListenerNotify(sender, (void *)0x1234, &change);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        printf("notify with no sender and object 0x1234\n");
        delivered = 0;
        AUEventListenerNotify(NULL, (void *)0x1234, &change);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        printf("set 0.7 with AudioUnitSetParameter, then notify\n");
        AudioUnitSetParameter(unit, 0, kAudioUnitScope_Global, 0, 0.7f, 0);
        delivered = 0;
        AUEventListenerNotify(NULL, (void *)0x1234, &change);
        pump(0.2);
        flush();
    printf("  delivered %d last %.2f\n", delivered, lastValue);
        printf("remove change from the plain listener, then notify\n");
        report("remove change", AUEventListenerRemoveEventType(plain, NULL, &change));
        delivered = 0;
        AUEventListenerNotify(NULL, NULL, &change);
        pump(0.2);
        flush();
    printf("  delivered %d\n", delivered);
        AUListenerDispose(sender);
        AUListenerDispose(other);
        AUListenerDispose(plain);

        AUEventListenerRef ten = NULL;
        AUEventListenerCreate(plain_proc, "ten", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.1f, 0.0f, &ten);
        AUListenerAddParameter(ten, NULL, &parameter);
        printf("interval 0.1, granularity 0, ten changes at once\n");
        burst(ten);
        AUListenerDispose(ten);
        AUEventListenerRef grouped = NULL;
        AUEventListenerCreate(plain_proc, "grouped", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.1f, 0.05f, &grouped);
        AUListenerAddParameter(grouped, NULL, &parameter);
        AUEventListenerAddEventType(grouped, NULL, &change);
        printf("interval 0.1, granularity 0.05, ten changes at once\n");
        burst(grouped);
        AUListenerDispose(grouped);
        AUParameterListenerRef legacy = NULL;
        AUListenerCreate(param_proc, "legacy", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.1f, &legacy);
        AUListenerAddParameter(legacy, NULL, &parameter);
        printf("parameter listener, interval 0.1, ten changes at once\n");
        delivered = 0;
        for (int index = 1; index <= 10; index++) {
            AUParameterSet(NULL, NULL, &parameter, 0.1f * index, 0);
        }
        pump(0.5);
        flush();
    printf("  delivered %d last %.2f\n", delivered, lastValue);

        report("dispose legacy", AUListenerDispose(legacy));
        AudioComponentInstanceDispose(unit);
    }
    return 0;
}
