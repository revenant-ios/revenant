#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <notify.h>
#include <objc/message.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#define REQUESTS @"/private/var/revenant/install/requests"
#define INSTALLATION_CACHE @"/private/var/mobile/Library/Caches/com.apple.mobile.installation.plist"
#define SBLAUNCH "/private/var/revenant/libexec/revenant-sblaunch"
#define DPKG "/usr/bin/dpkg"
#define LAUNCH_WAIT_SECONDS "90"
#define APPLICATION_INSTALLED "com.apple.mobile.application_installed"
#define MOBILE_INSTALLATION "/System/Library/PrivateFrameworks/MobileInstallation.framework/MobileInstallation"
#define MOBILE_CORE_SERVICES "/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices"

static void report(NSString *text)
{
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    int fd = open("/dev/console", O_WRONLY);
    if (fd >= 0) {
        write(fd, [data bytes], [data length]);
        close(fd);
    }
    write(1, [data bytes], [data length]);
}

static void add_problem(NSMutableArray *problems, NSString *text)
{
    [problems addObject:text];
    report([NSString stringWithFormat:@"INSTALLER %@\n", text]);
}

static void give_to_root(NSString *path, NSMutableArray *problems)
{
    if (lchown([path fileSystemRepresentation], 0, 0) != 0)
        add_problem(problems, [NSString stringWithFormat:@"cannot give %@ to root: errno %d", path, errno]);
}

static void own_tree(NSString *root, NSMutableArray *problems)
{
    give_to_root(root, problems);
    NSDirectoryEnumerator *walk = [[NSFileManager defaultManager] enumeratorAtPath:root];
    for (NSString *item in walk)
        give_to_root([root stringByAppendingPathComponent:item], problems);
}

static void register_application(NSString *path, NSMutableArray *details, NSMutableArray *problems)
{
    if (!dlopen(MOBILE_CORE_SERVICES, RTLD_LAZY)) {
        add_problem(problems, [NSString stringWithFormat:@"cannot load MobileCoreServices: %s", dlerror()]);
        return;
    }
    Class workspace = NSClassFromString(@"LSApplicationWorkspace");
    SEL selector = @selector(registerApplication:);
    if (!workspace || ![workspace respondsToSelector:@selector(defaultWorkspace)]) {
        add_problem(problems, @"LaunchServices has no LSApplicationWorkspace");
        return;
    }
    id instance = [workspace performSelector:@selector(defaultWorkspace)];
    if (![instance respondsToSelector:selector]) {
        add_problem(problems, @"LSApplicationWorkspace cannot register an application");
        return;
    }
    BOOL registered = ((BOOL (*)(id, SEL, id))objc_msgSend)(instance, selector, [NSURL fileURLWithPath:path]);
    if (registered)
        [details addObject:[NSString stringWithFormat:@"registered %@ with LaunchServices", path]];
    else
        add_problem(problems, [NSString stringWithFormat:@"LaunchServices did not register %@", path]);
}

static int restart_installd(NSMutableArray *problems)
{
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0) {
        add_problem(problems, @"cannot list the processes");
        return 0;
    }
    struct kinfo_proc *list = malloc(size);
    if (sysctl(mib, 4, list, &size, NULL, 0) != 0) {
        free(list);
        add_problem(problems, @"cannot list the processes");
        return 0;
    }
    int stopped = 0;
    int count = (int)(size / sizeof(struct kinfo_proc));
    for (int index = 0; index < count; index++) {
        if (strcmp(list[index].kp_proc.p_comm, "installd") == 0 && kill(list[index].kp_proc.p_pid, SIGKILL) == 0)
            stopped++;
    }
    free(list);
    return stopped;
}

static int run_with_log(const char *program, char *const arguments[], NSString *log)
{
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    if (log) {
        posix_spawn_file_actions_addopen(&actions, 1, [log fileSystemRepresentation], O_WRONLY | O_CREAT | O_TRUNC, 0644);
        posix_spawn_file_actions_adddup2(&actions, 1, 2);
    }
    pid_t child = 0;
    int spawned = posix_spawn(&child, program, &actions, NULL, arguments, environ);
    posix_spawn_file_actions_destroy(&actions);
    if (spawned != 0)
        return -1;
    int status = 0;
    if (waitpid(child, &status, 0) < 0)
        return -1;
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static int run_launch(NSString *identifier, NSString *log)
{
    char *output = (char *)[log fileSystemRepresentation];
    char *arguments[] = { "revenant-sblaunch", "--wait", LAUNCH_WAIT_SECONDS, "--stdout", output, "--stderr", output,
                          (char *)[identifier UTF8String], NULL };
    return run_with_log(SBLAUNCH, arguments, nil);
}

static int run_dpkg(NSString *path, NSString *log, NSMutableArray *problems)
{
    if (access(DPKG, X_OK) != 0) {
        add_problem(problems, @"this system has no dpkg");
        return -1;
    }
    char *arguments[] = { "dpkg", "-i", (char *)[path fileSystemRepresentation], NULL };
    int returned = run_with_log(DPKG, arguments, log);
    if (returned < 0) {
        add_problem(problems, @"cannot run dpkg");
        return -1;
    }
    if (returned != 0)
        add_problem(problems, [NSString stringWithFormat:@"dpkg exited with status %d; its output is in %@", returned, log]);
    return returned;
}

static NSString *field(NSString *key, NSString *value)
{
    NSArray *lines = [(value ? value : @"") componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    return [NSString stringWithFormat:@"%@=%@\n", key, [lines componentsJoinedByString:@" "]];
}

static void write_result(NSString *result, BOOL ok, NSArray *details, NSArray *problems)
{
    NSString *text = [NSString stringWithFormat:@"%@%@%@",
                      field(@"status", ok ? @"ok" : @"failed"),
                      field(@"detail", [details componentsJoinedByString:@" | "]),
                      field(@"error", [problems componentsJoinedByString:@" | "])];
    NSString *temporary = [result stringByAppendingString:@".tmp"];
    if (![text writeToFile:temporary atomically:NO encoding:NSUTF8StringEncoding error:NULL]) {
        report([NSString stringWithFormat:@"INSTALLER cannot write %@\n", result]);
        return;
    }
    [[NSFileManager defaultManager] moveItemAtPath:temporary toPath:result error:NULL];
}

typedef CFDictionaryRef (*LookupFunction)(CFDictionaryRef options);

static NSDictionary *lookup_applications(NSString *type, NSMutableArray *problems)
{
    void *framework = dlopen(MOBILE_INSTALLATION, RTLD_LAZY);
    LookupFunction lookup = framework ? (LookupFunction)dlsym(framework, "MobileInstallationLookup") : NULL;
    if (!lookup) {
        add_problem(problems, framework ? @"MobileInstallation has no MobileInstallationLookup" : [NSString stringWithFormat:@"cannot load MobileInstallation: %s", dlerror()]);
        return nil;
    }
    NSMutableDictionary *options = [NSMutableDictionary dictionary];
    if (type)
        [options setObject:type forKey:@"ApplicationType"];
    NSDictionary *found = (NSDictionary *)lookup((CFDictionaryRef)options);
    if (!found)
        add_problem(problems, @"MobileInstallationLookup returned nothing");
    return found;
}

static NSDictionary *parse_request(NSString *text, NSMutableArray *owned, NSMutableArray *entries)
{
    NSMutableDictionary *request = [NSMutableDictionary dictionary];
    for (NSString *line in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSRange separator = [line rangeOfString:@"="];
        if (separator.location == NSNotFound)
            continue;
        NSString *key = [line substringToIndex:separator.location];
        NSString *value = [line substringFromIndex:separator.location + 1];
        if ([key isEqualToString:@"owned"])
            [owned addObject:value];
        else if ([key isEqualToString:@"entry"])
            [entries addObject:value];
        else
            [request setObject:value forKey:key];
    }
    return request;
}

static void handle(NSString *name)
{
    NSString *base = [name substringToIndex:[name length] - [@".request" length]];
    NSString *request_path = [REQUESTS stringByAppendingPathComponent:name];
    NSString *result_path = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".result"]];
    NSString *log_path = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".log"]];
    NSString *text = [NSString stringWithContentsOfFile:request_path encoding:NSUTF8StringEncoding error:NULL];
    NSMutableArray *owned = [NSMutableArray array];
    NSMutableArray *entries = [NSMutableArray array];
    NSDictionary *request = parse_request(text ? text : @"", owned, entries);
    NSString *kind = [request objectForKey:@"kind"];
    NSString *path = [request objectForKey:@"path"];
    NSString *identifier = [request objectForKey:@"identifier"];
    NSMutableArray *details = [NSMutableArray array];
    NSMutableArray *problems = [NSMutableArray array];
    BOOL ok = NO;
    report([NSString stringWithFormat:@"INSTALLER request %@ kind=%@\n", name, kind ? kind : @""]);
    NSMutableArray *identifiers = [NSMutableArray array];
    for (NSString *root in owned) {
        if ([root hasSuffix:@".app"] && identifier)
            [identifiers addObject:identifier];
    }
    if ([kind isEqualToString:@"refresh"]) {
        for (NSString *root in owned) {
            own_tree(root, problems);
            if ([root hasSuffix:@".app"])
                register_application(root, details, problems);
        }
        for (NSString *entry in entries)
            give_to_root(entry, problems);
        if ([[NSFileManager defaultManager] removeItemAtPath:INSTALLATION_CACHE error:NULL])
            [details addObject:@"installation cache removed"];
        else
            [details addObject:@"no installation cache to remove"];
        int stopped = restart_installd(problems);
        [details addObject:[NSString stringWithFormat:@"installd signalled: %d", stopped]];
        NSDictionary *rebuilt = lookup_applications(@"System", problems);
        if (rebuilt) {
            for (NSString *identifier in identifiers) {
                if ([rebuilt objectForKey:identifier])
                    [details addObject:[NSString stringWithFormat:@"installd lists %@", identifier]];
                else
                    add_problem(problems, [NSString stringWithFormat:@"installd does not list %@", identifier]);
            }
        }
        notify_post(APPLICATION_INSTALLED);
        [details addObject:@"SpringBoard notified"];
        ok = [problems count] == 0;
    } else if ([kind isEqualToString:@"launch"] && identifier) {
        int returned = run_launch(identifier, log_path);
        [details addObject:[NSString stringWithFormat:@"revenant-sblaunch returned %d; its output is in %@", returned, log_path]];
        ok = returned == 0;
        if (!ok)
            [problems addObject:[NSString stringWithFormat:@"%@ did not launch", identifier]];
    } else if ([kind isEqualToString:@"apps"]) {
        NSString *output = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".apps"]];
        NSDictionary *found = lookup_applications([request objectForKey:@"application-type"], problems);
        if (found) {
            NSMutableString *lines = [NSMutableString string];
            for (NSString *identifier in [[found allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                NSDictionary *application = [found objectForKey:identifier];
                NSString *path = [application respondsToSelector:@selector(objectForKey:)] ? [application objectForKey:@"Path"] : nil;
                NSString *name = [application respondsToSelector:@selector(objectForKey:)] ? [application objectForKey:@"CFBundleDisplayName"] : nil;
                if (!name)
                    name = [application respondsToSelector:@selector(objectForKey:)] ? [application objectForKey:@"CFBundleName"] : nil;
                [lines appendFormat:@"%@\t%@\t%@\n", identifier, path ? path : @"", name ? name : identifier];
            }
            if ([lines writeToFile:output atomically:NO encoding:NSUTF8StringEncoding error:NULL]) {
                [details addObject:[NSString stringWithFormat:@"%lu applications; output=%@", (unsigned long)[found count], output]];
                ok = YES;
            } else {
                add_problem(problems, [NSString stringWithFormat:@"cannot write %@", output]);
            }
        }
    } else if ([kind isEqualToString:@"deb"] && path) {
        ok = run_dpkg(path, log_path, problems) == 0;
    } else {
        [problems addObject:[NSString stringWithFormat:@"unknown request kind '%@'", kind ? kind : @""]];
    }
    write_result(result_path, ok, details, problems);
}

static void serve(void)
{
    NSFileManager *files = [NSFileManager defaultManager];
    for (;;) {
        @autoreleasepool {
            NSArray *names = [files contentsOfDirectoryAtPath:REQUESTS error:NULL];
            for (NSString *name in names) {
                if (![name hasSuffix:@".request"])
                    continue;
                NSString *base = [name substringToIndex:[name length] - [@".request" length]];
                NSString *result = [REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".result"]];
                if ([files fileExistsAtPath:result])
                    continue;
                handle(name);
            }
        }
        usleep(500000);
    }
}

int main(void)
{
    if (fork() != 0)
        return 0;
    setsid();
    @autoreleasepool {
        [[NSFileManager defaultManager] createDirectoryAtPath:REQUESTS withIntermediateDirectories:YES
                                                  attributes:@{NSFilePosixPermissions: @0777} error:NULL];
        report(@"INSTALLER ready\n");
        serve();
    }
    return 0;
}
