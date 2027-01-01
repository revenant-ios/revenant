#import "../app/revenant_check.h"
#import "audiotoolbox_listeners_expected.h"
#import <AudioToolbox/AudioToolbox.h>
#import <AudioToolbox/AudioUnitUtilities.h>
#import <dispatch/dispatch.h>

static NSMutableArray<NSString *> *revenant_au_lines;

static void revenant_au_record(const char *label, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    [revenant_au_lines addObject:[NSString stringWithFormat:@"  %s object=%p parameter=%u scope=%u element=%u value=%.4f", label, object,
        (unsigned int)parameter->mParameterID, (unsigned int)parameter->mScope, (unsigned int)parameter->mElement, value]];
}

static void revenant_au_first_proc(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    revenant_au_record((const char *)userData, object, parameter, value);
}

static void revenant_au_second_proc(void *userData, void *object, const AudioUnitParameter *parameter, AudioUnitParameterValue value)
{
    revenant_au_record((const char *)userData, object, parameter, value);
}

static void revenant_au_report(const char *label, OSStatus status)
{
    [revenant_au_lines addObject:[NSString stringWithFormat:@"%s -> %d", label, (int)status]];
}

static void revenant_au_line(const char *text)
{
    [revenant_au_lines addObject:[NSString stringWithUTF8String:text]];
}

static void revenant_au_run(void)
{
    AudioComponentDescription description = {kAudioUnitType_Effect, kAudioUnitSubType_Delay, kAudioUnitManufacturer_Apple, 0, 0};
    AudioComponentInstance unit = NULL;
    revenant_au_report("instance", AudioComponentInstanceNew(AudioComponentFindNext(NULL, &description), &unit));
    AudioUnitParameter parameter = {unit, kDelayParam_DelayTime, kAudioUnitScope_Global, 0};

    AUParameterListenerRef first = NULL;
    AUParameterListenerRef second = NULL;
    revenant_au_report("create first", AUListenerCreate(revenant_au_first_proc, "first", NULL, NULL, 0, &first));
    revenant_au_report("create second", AUListenerCreate(revenant_au_second_proc, "second", NULL, NULL, 0, &second));
    revenant_au_report("add first", AUListenerAddParameter(first, (void *)0x3333, &parameter));
    revenant_au_report("add second", AUListenerAddParameter(second, (void *)0x4444, &parameter));

    revenant_au_line("set, no sender");
    revenant_au_report("set", AUParameterSet(NULL, NULL, &parameter, 0.5f, 0));
    revenant_au_line("set by second with its own object");
    revenant_au_report("set", AUParameterSet(second, (void *)0x4444, &parameter, 0.7f, 0));
    revenant_au_line("set by second with the object of first");
    revenant_au_report("set", AUParameterSet(second, (void *)0x3333, &parameter, 0.6f, 0));
    revenant_au_line("notify, no sender");
    revenant_au_report("notify", AUParameterListenerNotify(NULL, (void *)0x6666, &parameter));
    revenant_au_line("remove first, then set");
    revenant_au_report("remove", AUListenerRemoveParameter(first, (void *)0x3333, &parameter));
    revenant_au_report("set", AUParameterSet(NULL, NULL, &parameter, 0.25f, 0));
    revenant_au_report("dispose first", AUListenerDispose(first));

    revenant_au_line("dispatch queue listener on the main queue");
    AUParameterListenerRef block = NULL;
    revenant_au_report("create block", AUListenerCreateWithDispatchQueue(&block, 0, dispatch_get_main_queue(),
        ^(void *object, const AudioUnitParameter *changed, AudioUnitParameterValue value) {
            revenant_au_record("block", object, changed, value);
        }));
    revenant_au_report("add block", AUListenerAddParameter(block, NULL, &parameter));
    revenant_au_report("set", AUParameterSet(NULL, NULL, &parameter, 0.4f, 0));
    revenant_au_line("returned");

    revenant_au_line("run loop listener on the main run loop");
    AUParameterListenerRef loop = NULL;
    revenant_au_report("create loop", AUListenerCreate(revenant_au_second_proc, "loop", CFRunLoopGetMain(), kCFRunLoopDefaultMode, 0, &loop));
    revenant_au_report("add loop", AUListenerAddParameter(loop, NULL, &parameter));
    revenant_au_report("set", AUParameterSet(NULL, NULL, &parameter, 0.3f, 0));
    revenant_au_line("returned");
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    revenant_au_report("dispose loop", AUListenerDispose(loop));
    revenant_au_report("dispose block", AUListenerDispose(block));
    revenant_au_report("dispose second", AUListenerDispose(second));
    revenant_au_line("after dispose");
    revenant_au_report("set", AUParameterSet(NULL, NULL, &parameter, 0.2f, 0));
    revenant_au_report("uninit", AudioComponentInstanceDispose(unit));
}

REVENANT_CASE(audiotoolbox_listeners)
{
    revenant_au_lines = [NSMutableArray array];
    revenant_au_run();
    NSUInteger differing = 0;
    NSString *first = nil;
    for (NSUInteger index = 0; index < revenant_au_lines.count || index < revenant_au_listener_expected_count; index++) {
        NSString *found = index < revenant_au_lines.count ? revenant_au_lines[index] : @"(nothing)";
        NSString *expected = index < revenant_au_listener_expected_count ? [NSString stringWithUTF8String:revenant_au_listener_expected[index]] : @"(nothing)";
        if ([found isEqualToString:expected])
            continue;
        differing++;
        if (!first)
            first = [NSString stringWithFormat:@"line %lu: found %@, macOS %@", (unsigned long)index, found, expected];
    }
    revenant_expect_true(@"the AUListener calls give the lines the AudioToolbox framework gives on macOS",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
