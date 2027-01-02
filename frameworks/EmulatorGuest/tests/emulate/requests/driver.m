#import <UIKit/UIKit.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

#define REQUESTS @"/private/var/revenant/install/requests"
#define TARGET @"org.revenant.emulaterequeststarget"
#define TWIN @"org.revenant.emulaterequeststwin"
#define TARGET_EXECUTABLE "EmulateRequestsTarget"
#define TARGET_PATH @"/Applications/EmulateRequestsTarget.app"
#define SYSTEM_APP @"com.apple.mobilesafari"
#define MISSING_APP @"org.revenant.emulaterequests.missing"
#define TENTHS_OF_A_SECOND 100000
#define PATIENCE 3000
#define FRONT_POLLS 60

static UIWindow *window;
static int submissions = 0;
static int failures = 0;
static NSString *last = nil;

static void check(BOOL passed, NSString *what)
{
    printf("REQUESTS-CHECK %s: %s\n", passed ? "pass" : "FAIL", [what UTF8String]);
    fflush(stdout);
    if (!passed)
        failures++;
}

static NSString *flat(NSString *text)
{
    return [[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" | "];
}

static NSString *await(NSString *base, NSString *suffix)
{
    NSString *path = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:suffix]];
    for (int tick = 0; tick < PATIENCE; tick++) {
        NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
        if (text)
            return text;
        usleep(TENTHS_OF_A_SECOND);
    }
    return nil;
}

static NSString *run(NSString *lines)
{
    NSString *base = [NSString stringWithFormat:@"requests-%d", ++submissions];
    NSString *request = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".request"]];
    NSString *temporary = [request stringByAppendingString:@".tmp"];
    [lines writeToFile:temporary atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    [[NSFileManager defaultManager] moveItemAtPath:temporary toPath:request error:NULL];
    last = base;
    NSString *result = await(base, @".result");
    printf("REQUESTS-RESULT %s: %s\n", [base UTF8String], result ? [flat(result) UTF8String] : "no result");
    fflush(stdout);
    return result;
}

static NSString *read_output(NSString *suffix)
{
    return [NSString stringWithContentsOfFile:[REQUESTS stringByAppendingPathComponent:[last stringByAppendingString:suffix]] encoding:NSUTF8StringEncoding error:NULL];
}

static NSString *deletable_of(NSString *listing, NSString *identifier)
{
    for (NSString *line in [listing componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSArray *columns = [line componentsSeparatedByString:@"\t"];
        if ([columns count] >= 4 && [[columns objectAtIndex:0] isEqualToString:identifier])
            return [columns objectAtIndex:3];
    }
    return nil;
}

static BOOL answered(NSString *result, NSString *text)
{
    return result && [result rangeOfString:text].location != NSNotFound;
}

static NSString *state(void)
{
    run(@"kind=state\n");
    return read_output(@".state");
}

static NSString *front_of(NSString *text)
{
    for (NSString *line in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        if ([line hasPrefix:@"front="])
            return [line substringFromIndex:[@"front=" length]];
    }
    return nil;
}

static int processes_named(const char *name)
{
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0)
        return -1;
    struct kinfo_proc *list = malloc(size);
    if (!list || sysctl(mib, 4, list, &size, NULL, 0) != 0) {
        free(list);
        return -1;
    }
    int found = 0;
    for (size_t index = 0; index < size / sizeof(struct kinfo_proc); index++) {
        if (strncmp(list[index].kp_proc.p_comm, name, sizeof(list[index].kp_proc.p_comm) - 1) == 0)
            found++;
    }
    free(list);
    return found;
}

static void drive(void)
{
    NSString *before = state();
    check(before && [before rangeOfString:@"locked="].location != NSNotFound, [NSString stringWithFormat:@"state answers the front application and the lock: %@", flat(before ? before : @"nothing")]);

    NSString *refreshed = run([NSString stringWithFormat:@"kind=refresh\nidentifier=%@\nowned=%@\n", TARGET, TARGET_PATH]);
    check(answered(refreshed, @"status=ok"), @"refresh takes the target the host placed in /Applications");

    run(@"kind=apps\n");
    NSString *before_delete = read_output(@".apps");
    check(before_delete && [before_delete rangeOfString:TARGET].location != NSNotFound, @"apps lists the target before its delete");
    check([@"yes" isEqualToString:deletable_of(before_delete, TARGET)], @"apps marks the installed target as deletable");
    check([@"no" isEqualToString:deletable_of(before_delete, SYSTEM_APP)], @"apps marks MobileSafari as not deletable");

    NSString *launched = run([NSString stringWithFormat:@"kind=launch\nidentifier=%@\n", TARGET]);
    check(answered(launched, @"status=ok"), @"launch starts the target application");

    BOOL front = NO;
    for (int tick = 0; tick < FRONT_POLLS && !front; tick++) {
        front = [front_of(state()) isEqualToString:TARGET];
        if (!front)
            usleep(TENTHS_OF_A_SECOND * 10);
    }
    check(front, @"state reports the launched application as front");


    NSString *twin_launched = run([NSString stringWithFormat:@"kind=launch\nidentifier=%@\n", TWIN]);
    check(answered(twin_launched, @"status=ok"), @"launch starts the twin, which shares the target's executable name");
    BOOL both = NO;
    for (int tick = 0; tick < PATIENCE && !both; tick++) {
        both = processes_named(TARGET_EXECUTABLE) == 2;
        if (!both)
            usleep(TENTHS_OF_A_SECOND);
    }
    check(both, @"two processes carry the shared executable name before the quit");

    NSString *quit = run([NSString stringWithFormat:@"kind=quit\nidentifier=%@\n", TARGET]);
    check(answered(quit, @"status=ok"), @"quit answers ok");
    BOOL gone = NO;
    for (int tick = 0; tick < PATIENCE && !gone; tick++) {
        gone = processes_named(TARGET_EXECUTABLE) == 1;
        if (!gone)
            usleep(TENTHS_OF_A_SECOND);
    }
    check(gone, @"the quit killed only the target: one process with the shared name survives");
    NSString *twin_quit = run([NSString stringWithFormat:@"kind=quit\nidentifier=%@\n", TWIN]);
    check(answered(twin_quit, @"status=ok") && processes_named(TARGET_EXECUTABLE) == 0, @"quit of the twin leaves no process with the shared name");
    NSString *after = state();
    check(after && ![front_of(after) isEqualToString:TARGET], @"state no longer reports the quit application as front");

    NSString *system = run([NSString stringWithFormat:@"kind=delete\nidentifier=%@\n", SYSTEM_APP]);
    check(answered(system, @"status=failed") && answered(system, @"system application"), @"delete refuses a system application");

    NSString *missing = run([NSString stringWithFormat:@"kind=delete\nidentifier=%@\n", MISSING_APP]);
    check(answered(missing, @"status=failed") && answered(missing, @"not installed"), @"delete refuses an application that is not installed");

    NSString *deleted = run([NSString stringWithFormat:@"kind=delete\nidentifier=%@\n", TARGET]);
    check(answered(deleted, @"status=ok"), @"delete removes the user application");

    run(@"kind=apps\n");
    NSString *listing = read_output(@".apps");
    check(listing && [listing rangeOfString:TARGET].location == NSNotFound, @"apps no longer lists the deleted application");
}

@interface RequestsDriverDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation RequestsDriverDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    window.backgroundColor = [UIColor grayColor];
    [window makeKeyAndVisible];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        drive();
        printf("%s\n", failures == 0 ? "REQUESTS-PASS" : "REQUESTS-FAIL");
        fflush(stdout);
        exit(failures == 0 ? 0 : 1);
    });
    return YES;
}

@end

int main(int argc, char *argv[])
{
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([RequestsDriverDelegate class]));
    }
}
