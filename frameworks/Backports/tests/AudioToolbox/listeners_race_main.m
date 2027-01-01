#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <dispatch/dispatch.h>

static void quiet_proc(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
}

int main(void)
{
    @autoreleasepool {
        AudioComponentDescription description = {kAudioUnitType_Effect, kAudioUnitSubType_Delay, kAudioUnitManufacturer_Apple, 0, 0};
        AudioComponentInstance unit = NULL;
        if (AudioComponentInstanceNew(AudioComponentFindNext(NULL, &description), &unit) != noErr) {
            return 1;
        }
        AudioUnitParameter parameter = {unit, kDelayParam_DelayTime, kAudioUnitScope_Global, 0};
        AUParameterListenerRef shared = NULL;
        if (AUListenerCreate(quiet_proc, NULL, NULL, NULL, 0, &shared) != noErr) {
            return 1;
        }
        AUListenerAddParameter(shared, (void *)0x1, &parameter);
        dispatch_group_t group = dispatch_group_create();
        dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0);
        for (int thread = 0; thread < 3; thread++) {
            dispatch_group_async(group, queue, ^{
                for (int index = 0; index < 2000; index++) {
                    AUParameterSet(NULL, NULL, &parameter, (AudioUnitParameterValue)(index % 10) / 10.0f, 0);
                }
            });
        }
        dispatch_group_async(group, queue, ^{
            for (int index = 0; index < 2000; index++) {
                AUParameterListenerRef listener = NULL;
                AUListenerCreate(quiet_proc, NULL, NULL, NULL, 0, &listener);
                AUListenerAddParameter(listener, (void *)0x2, &parameter);
                AUListenerRemoveParameter(listener, (void *)0x2, &parameter);
                AUListenerAddParameter(listener, (void *)0x3, &parameter);
                AUListenerDispose(listener);
                AUListenerRemoveParameter(shared, (void *)0x1, &parameter);
                AUListenerAddParameter(shared, (void *)0x1, &parameter);
            }
        });
        dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
        AUListenerDispose(shared);
        AudioComponentInstanceDispose(unit);
        printf("race run finished\n");
    }
    return 0;
}
