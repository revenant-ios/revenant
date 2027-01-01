#import "../runtime/app/revenant_check.h"

#define HOST_CASE_CAPACITY 64

static const char *host_names[HOST_CASE_CAPACITY];
static revenant_case_function host_functions[HOST_CASE_CAPACITY];
static int host_count;
static int host_checks;
static int host_failures;

void revenant_register_case(const char *name, revenant_case_function function)
{
    host_names[host_count] = name;
    host_functions[host_count] = function;
    host_count++;
}

void revenant_expect(BOOL ok, NSString *check, NSString *detail)
{
    host_checks++;
    if (!ok) {
        host_failures++;
        printf("check FAIL %s: %s\n", [check UTF8String], [detail UTF8String]);
    }
}

void revenant_expect_string(NSString *check, NSString *value, NSString *expected)
{
    revenant_expect([value isEqualToString:expected], check, [NSString stringWithFormat:@"%@ is not %@", value, expected]);
}

void revenant_expect_integer(NSString *check, long long value, long long expected)
{
    revenant_expect(value == expected, check, [NSString stringWithFormat:@"%lld is not %lld", value, expected]);
}

void revenant_expect_real(NSString *check, double value, double expected, double tolerance)
{
    revenant_expect(value - expected <= tolerance && expected - value <= tolerance, check,
                    [NSString stringWithFormat:@"%g is not %g within %g", value, expected, tolerance]);
}

void revenant_expect_true(NSString *check, BOOL ok, NSString *detail)
{
    revenant_expect(ok, check, detail);
}

int main(void)
{
    @autoreleasepool {
        for (int index = 0; index < host_count; index++) {
            host_functions[index](0);
        }
        printf("REVENANT-HOST cases=%d checks=%d failures=%d\n", host_count, host_checks, host_failures);
    }
    return 0;
}
