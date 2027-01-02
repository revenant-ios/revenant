#import "../app/revenant_check.h"

REVENANT_CASE(user_defaults_saving)
{
    NSUserDefaults *standard = [NSUserDefaults standardUserDefaults];
    NSString *key = @"revenant.saving.standard";
    [standard setObject:@"value" forKey:key];
    revenant_expect_true(@"a string set in the standard defaults is read back", [[standard stringForKey:key] isEqualToString:@"value"] != (BOOL)negative,
                         [standard stringForKey:key] ?: @"nil");
    revenant_expect_true(@"the standard defaults synchronize", [standard synchronize] != (BOOL)negative, @"");
    NSString *plist = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences/org.revenant.backports-runtime.plist"];
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:plist];
    revenant_expect_true(@"the standard defaults write their plist", ([saved[key] isEqualToString:@"value"]) != (BOOL)negative,
                         saved ? [saved description] : @"no plist");

    NSUserDefaults *suite = [[NSUserDefaults alloc] initWithSuiteName:@"org.revenant.saving-suite"];
    revenant_expect_true(@"a suite is made by initWithSuiteName:", (suite != nil) != (BOOL)negative, @"");
    [suite setObject:@"suite value" forKey:key];
    revenant_expect_true(@"a string set in a suite is read back", [[suite stringForKey:key] isEqualToString:@"suite value"] != (BOOL)negative,
                         [suite stringForKey:key] ?: @"nil");
    revenant_expect_true(@"the suite synchronizes", [suite synchronize] != (BOOL)negative, @"");
    NSString *suitePlist = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences/org.revenant.saving-suite.plist"];
    NSDictionary *suiteSaved = [NSDictionary dictionaryWithContentsOfFile:suitePlist];
    revenant_expect_true(@"the suite writes its plist", ([suiteSaved[key] isEqualToString:@"suite value"]) != (BOOL)negative,
                         suiteSaved ? [suiteSaved description] : @"no plist");
    [standard removeObjectForKey:key];
    [standard synchronize];
    [suite removeObjectForKey:key];
    [suite synchronize];
}
