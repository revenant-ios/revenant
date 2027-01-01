#import "../app/revenant_check.h"
#import "stdout_capture.h"
#import "mediaaccessibility_expected.h"
#define main revenant_ma_main
#import "../../MediaAccessibility/captions_main.m"
#undef main

static void revenant_ma_run(void)
{
    char *argv[] = {"captions", NULL};
    revenant_ma_main(1, argv);
}

REVENANT_CASE(mediaaccessibility_captions)
{
    NSArray<NSString *> *lines = revenant_capture_lines(revenant_ma_run);
    NSString *first = nil;
    NSUInteger differing = revenant_compare_lines(lines, revenant_ma_expected, revenant_ma_expected_count, &first);
    revenant_expect_true(@"the caption appearance defaults and setters give the lines the iOS simulator's MediaAccessibility framework gives",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
