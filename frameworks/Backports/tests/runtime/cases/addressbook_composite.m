#import "../app/revenant_check.h"
#import "stdout_capture.h"
#import "addressbook_expected.h"
#define main revenant_ab_main
#import "../../AddressBook/composite_main.m"
#undef main

static void revenant_ab_run(void)
{
    revenant_ab_main();
}

REVENANT_CASE(addressbook_composite)
{
    NSArray<NSString *> *lines = revenant_capture_lines(revenant_ab_run);
    NSString *first = nil;
    NSUInteger differing = revenant_compare_lines(lines, revenant_ab_expected, revenant_ab_expected_count, &first);
    revenant_expect_true(@"the composite name rule and the alternate birthday constants give the lines the iOS simulator's AddressBook framework gives",
                         (differing == 0) != (BOOL)negative, first ?: @"");
}
