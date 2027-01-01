#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>

static int unthrottledCalls;
static AudioUnitParameterValue unthrottledLast;
static int throttledCalls;
static AudioUnitParameterValue throttledLast;

static void unthrottled(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    unthrottledCalls++;
    unthrottledLast = value;
}

static void throttled(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    throttledCalls++;
    throttledLast = value;
}

int main(void)
{
    @autoreleasepool {
        AudioComponentDescription description = {kAudioUnitType_Effect, kAudioUnitSubType_Delay, kAudioUnitManufacturer_Apple, 0, 0};
        AudioComponentInstance unit = NULL;
        AudioComponentInstanceNew(AudioComponentFindNext(NULL, &description), &unit);
        AudioUnitParameter parameter = {unit, kDelayParam_DelayTime, kAudioUnitScope_Global, 0};
        AUParameterListenerRef fast = NULL;
        AUParameterListenerRef slow = NULL;
        AUListenerCreate(unthrottled, NULL, CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0, &fast);
        AUListenerCreate(throttled, NULL, CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0.1f, &slow);
        AUListenerAddParameter(fast, NULL, &parameter);
        AUListenerAddParameter(slow, NULL, &parameter);
        for (int index = 1; index <= 10; index++) {
            AUParameterSet(NULL, NULL, &parameter, 0.1f * index, 0);
        }
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.5, false);
        printf("interval 0 calls %d last %.4f\n", unthrottledCalls, (double)unthrottledLast);
        printf("interval 0.10 calls %d last %.4f\n", throttledCalls, (double)throttledLast);
        AUListenerDispose(fast);
        AUListenerDispose(slow);
        AudioComponentInstanceDispose(unit);
    }
    return 0;
}
