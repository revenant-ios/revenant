#import "../app/revenant_check.h"
#import "stdout_capture.h"
#import "audiotoolbox_event_listeners_expected.h"
#define main revenant_aue_main
#import "../../AudioToolbox/event_listeners_main.m"
#undef main

static void revenant_aue_run(void)
{
    revenant_aue_main();
}

REVENANT_CASE(audiotoolbox_event_listeners)
{
    NSArray<NSString *> *lines = revenant_capture_lines(revenant_aue_run);
    NSString *first = nil;
    NSUInteger differing = revenant_compare_lines(lines, revenant_aue_expected, revenant_aue_expected_count, &first);
    revenant_expect_true(@"the AUEventListener calls give the lines the AudioToolbox framework gives on macOS",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
