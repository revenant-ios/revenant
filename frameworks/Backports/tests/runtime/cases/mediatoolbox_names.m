#import "../app/revenant_check.h"
#import "stdout_capture.h"
#import "mediatoolbox_expected.h"
#define main revenant_mt_main
#import "../../MediaToolbox/names_main.m"
#undef main

static void revenant_mt_run(void)
{
    revenant_mt_main();
}

REVENANT_CASE(mediatoolbox_names)
{
    NSArray<NSString *> *lines = revenant_capture_lines(revenant_mt_run);
    NSString *first = nil;
    NSUInteger differing = revenant_compare_lines(lines, revenant_mt_expected, revenant_mt_expected_count, &first);
    revenant_expect_true(@"the media type and subtype names give the lines the iOS simulator's MediaToolbox framework gives",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
