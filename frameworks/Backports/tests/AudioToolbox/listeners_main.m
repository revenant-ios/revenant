#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <dispatch/dispatch.h>

static void record(const char *label, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    printf("  %s object=%p parameter=%u scope=%u element=%u value=%.4f\n", label, object, (unsigned int)parameter->mParameterID,
        (unsigned int)parameter->mScope, (unsigned int)parameter->mElement, value);
}

static void first_proc(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    record((const char *)userData, object, parameter, value);
}

static void second_proc(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    record((const char *)userData, object, parameter, value);
}

static void report(const char *label, OSStatus status)
{
    printf("%s -> %d\n", label, (int)status);
}

int main(void)
{
    @autoreleasepool {
        AudioComponentDescription description = {kAudioUnitType_Effect, kAudioUnitSubType_Delay, kAudioUnitManufacturer_Apple, 0, 0};
        AudioComponentInstance unit = NULL;
        report("instance", AudioComponentInstanceNew(AudioComponentFindNext(NULL, &description), &unit));
        AudioUnitParameter parameter = {unit, kDelayParam_DelayTime, kAudioUnitScope_Global, 0};

        AUParameterListenerRef first = NULL;
        AUParameterListenerRef second = NULL;
        report("create first", AUListenerCreate(first_proc, "first", NULL, NULL, 0, &first));
        report("create second", AUListenerCreate(second_proc, "second", NULL, NULL, 0, &second));
        report("add first", AUListenerAddParameter(first, (void *)0x3333, &parameter));
        report("add second", AUListenerAddParameter(second, (void *)0x4444, &parameter));

        printf("set, no sender\n");
        report("set", AUParameterSet(NULL, NULL, &parameter, 0.5f, 0));
        printf("set by second with its own object\n");
        report("set", AUParameterSet(second, (void *)0x4444, &parameter, 0.7f, 0));
        printf("set by second with the object of first\n");
        report("set", AUParameterSet(second, (void *)0x3333, &parameter, 0.6f, 0));
        printf("notify, no sender\n");
        report("notify", AUParameterListenerNotify(NULL, (void *)0x6666, &parameter));
        printf("remove first, then set\n");
        report("remove", AUListenerRemoveParameter(first, (void *)0x3333, &parameter));
        report("set", AUParameterSet(NULL, NULL, &parameter, 0.25f, 0));
        report("dispose first", AUListenerDispose(first));

        printf("dispatch queue listener on the main queue\n");
        AUParameterListenerRef block = NULL;
        report("create block", AUListenerCreateWithDispatchQueue(&block, 0, dispatch_get_main_queue(),
            ^(void *object, const AudioUnitParameter *changed, AudioUnitParameterValue value) {
                record("block", object, changed, value);
            }));
        report("add block", AUListenerAddParameter(block, NULL, &parameter));
        report("set", AUParameterSet(NULL, NULL, &parameter, 0.4f, 0));
        printf("returned\n");

        printf("run loop listener on the main run loop\n");
        AUParameterListenerRef loop = NULL;
        report("create loop", AUListenerCreate(second_proc, "loop", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0, &loop));
        report("add loop", AUListenerAddParameter(loop, NULL, &parameter));
        report("set", AUParameterSet(NULL, NULL, &parameter, 0.3f, 0));
        printf("returned\n");
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        report("dispose loop", AUListenerDispose(loop));
        report("dispose block", AUListenerDispose(block));
        report("dispose second", AUListenerDispose(second));
        printf("after dispose\n");
        report("set", AUParameterSet(NULL, NULL, &parameter, 0.2f, 0));
        report("uninit", AudioComponentInstanceDispose(unit));
    }
    return 0;
}
