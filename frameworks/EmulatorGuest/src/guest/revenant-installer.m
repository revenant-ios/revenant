#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <mach/mach.h>
#include <notify.h>
#include <objc/message.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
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
#define BACKBOARD_SERVICES "/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices"
#define SPRINGBOARD_SERVICES "/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices"
#define APPLICATION_UNINSTALLED "com.apple.mobile.application_uninstalled"
#define APPLICATIONS_RECORD @"/private/var/revenant/install/applications"
#define TERMINATE_WAIT_ATTEMPTS 120
#define GRACEFUL_WAIT_ATTEMPTS 12
#define GRACEFUL_REASON 1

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

static struct kinfo_proc *process_list(size_t *count)
{
    int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0 };
    size_t size = 0;
    if (sysctl(mib, 4, NULL, &size, NULL, 0) != 0)
        return NULL;
    struct kinfo_proc *list = malloc(size);
    if (!list)
        return NULL;
    if (sysctl(mib, 4, list, &size, NULL, 0) != 0) {
        free(list);
        return NULL;
    }
    *count = size / sizeof(struct kinfo_proc);
    return list;
}

static int restart_installd(NSMutableArray *problems)
{
    size_t count = 0;
    struct kinfo_proc *list = process_list(&count);
    if (!list) {
        add_problem(problems, @"cannot list the processes");
        return 0;
    }
    int stopped = 0;
    for (size_t index = 0; index < count; index++) {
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

typedef void (*TerminateFunction)(NSString *, int, BOOL, NSString *);
typedef BOOL (*GracefulFunction)(int);
typedef int (*UninstallFunction)(CFStringRef, CFDictionaryRef, int (*)(CFDictionaryRef, void *), void *);

static NSSet *recorded_applications(void)
{
    NSString *text = [NSString stringWithContentsOfFile:APPLICATIONS_RECORD encoding:NSUTF8StringEncoding error:NULL];
    return [NSSet setWithArray:[text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]];
}

static BOOL application_deletable(NSString *identifier, NSString *type)
{
    return [type isEqualToString:@"User"] || [recorded_applications() containsObject:identifier];
}

static void record_application(NSString *identifier, BOOL recorded, NSMutableArray *problems)
{
    NSMutableSet *known = [NSMutableSet setWithSet:recorded_applications()];
    if (recorded)
        [known addObject:identifier];
    else
        [known removeObject:identifier];
    [known removeObject:@""];
    NSString *text = [[[known allObjects] componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
    if (![text writeToFile:APPLICATIONS_RECORD atomically:YES encoding:NSUTF8StringEncoding error:NULL])
        add_problem(problems, [NSString stringWithFormat:@"cannot write %@", APPLICATIONS_RECORD]);
}

static NSString *uninstall_error = nil;

static int uninstall_progress(CFDictionaryRef information, void *user)
{
    NSDictionary *info = (NSDictionary *)information;
    report([NSString stringWithFormat:@"INSTALLER uninstall %@\n", info]);
    NSString *error = [info objectForKey:@"Error"];
    if (error)
        uninstall_error = [error retain];
    return 0;
}

static void unregister_application(NSString *path, NSMutableArray *details, NSMutableArray *problems)
{
    if (!dlopen(MOBILE_CORE_SERVICES, RTLD_LAZY)) {
        add_problem(problems, [NSString stringWithFormat:@"cannot load MobileCoreServices: %s", dlerror()]);
        return;
    }
    Class workspace = NSClassFromString(@"LSApplicationWorkspace");
    SEL selector = @selector(unregisterApplication:);
    if (!workspace || ![workspace respondsToSelector:@selector(defaultWorkspace)]) {
        add_problem(problems, @"LaunchServices has no LSApplicationWorkspace");
        return;
    }
    id instance = [workspace performSelector:@selector(defaultWorkspace)];
    if (![instance respondsToSelector:selector]) {
        add_problem(problems, @"LSApplicationWorkspace cannot unregister an application");
        return;
    }
    ((void (*)(id, SEL, id))objc_msgSend)(instance, selector, [NSURL fileURLWithPath:path]);
    [details addObject:[NSString stringWithFormat:@"unregistered %@ from LaunchServices", path]];
}

static NSDictionary *application_record(NSString *identifier, NSMutableArray *problems)
{
    NSDictionary *record = [lookup_applications(@"User", problems) objectForKey:identifier];
    if (!record)
        record = [lookup_applications(@"System", problems) objectForKey:identifier];
    if (!record)
        add_problem(problems, [NSString stringWithFormat:@"%@ is not installed", identifier]);
    return record;
}

static NSString *executable_path(NSDictionary *record)
{
    NSString *path = [record objectForKey:@"Path"];
    NSString *executable = [record objectForKey:@"CFBundleExecutable"];
    return path && executable ? [path stringByAppendingPathComponent:executable] : nil;
}

typedef int (*ProcessPathFunction)(int, char *, uint32_t);

static pid_t process_running(NSString *path, NSMutableArray *problems)
{
    if (!path)
        return 0;
    ProcessPathFunction pid_path = (ProcessPathFunction)dlsym(RTLD_DEFAULT, "proc_pidpath");
    if (!pid_path) {
        add_problem(problems, @"libSystem has no proc_pidpath");
        return 0;
    }
    size_t count = 0;
    struct kinfo_proc *list = process_list(&count);
    if (!list)
        return 0;
    const char *wanted = [path fileSystemRepresentation];
    char found_path[4096];
    pid_t found = 0;
    for (size_t index = 0; index < count && !found; index++) {
        pid_t pid = list[index].kp_proc.p_pid;
        if (pid > 0 && pid_path(pid, found_path, sizeof found_path) > 0 && strcmp(found_path, wanted) == 0)
            found = pid;
    }
    free(list);
    return found;
}

static BOOL process_alive(pid_t pid)
{
    return pid > 0 && kill(pid, 0) == 0;
}

static void pump_run_loop(NSTimeInterval seconds)
{
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, seconds, false);
}

static void quit_application(NSString *identifier, NSString *path, NSMutableArray *details, NSMutableArray *problems)
{
    void *backboard = dlopen(BACKBOARD_SERVICES, RTLD_LAZY);
    if (!backboard) {
        add_problem(problems, [NSString stringWithFormat:@"cannot load BackBoardServices: %s", dlerror()]);
        return;
    }
    TerminateFunction terminate = (TerminateFunction)dlsym(backboard, "BKSTerminateApplicationForReasonAndReportWithDescription");
    GracefulFunction graceful = (GracefulFunction)dlsym(backboard, "BKSApplicationTerminationReasonIsGraceful");
    if (!terminate || !graceful) {
        add_problem(problems, @"BackBoardServices cannot terminate an application");
        return;
    }
    pid_t pid = process_running(path, problems);
    if (!process_alive(pid)) {
        [details addObject:[NSString stringWithFormat:@"%@ was not running", identifier]];
        return;
    }
    int reason = GRACEFUL_REASON;
    if (!graceful(reason)) {
        add_problem(problems, @"BackBoardServices names GRACEFUL_REASON as not graceful");
        return;
    }
    terminate(identifier, reason, NO, @"quit by Revenant");
    for (int attempts = 0; attempts < GRACEFUL_WAIT_ATTEMPTS && process_alive(pid); attempts++)
        pump_run_loop(0.25);
    if (!process_alive(pid)) {
        [details addObject:[NSString stringWithFormat:@"%@ quit with termination reason %d (process %d)", identifier, reason, pid]];
        return;
    }
    kill(pid, SIGKILL);
    for (int attempts = 0; attempts < TERMINATE_WAIT_ATTEMPTS && process_alive(pid); attempts++)
        pump_run_loop(0.25);
    if (process_alive(pid))
        add_problem(problems, [NSString stringWithFormat:@"%@ is still running after SIGKILL to process %d", identifier, pid]);
    else
        [details addObject:[NSString stringWithFormat:@"%@ quit with SIGKILL to process %d after its graceful request was not honoured", identifier, pid]];
}

static void uninstall_application(NSString *identifier, NSString *path, NSMutableArray *details, NSMutableArray *problems)
{
    void *framework = dlopen(MOBILE_INSTALLATION, RTLD_LAZY);
    UninstallFunction uninstall = framework ? (UninstallFunction)dlsym(framework, "MobileInstallationUninstall") : NULL;
    if (!uninstall) {
        add_problem(problems, framework ? @"MobileInstallation has no MobileInstallationUninstall" : [NSString stringWithFormat:@"cannot load MobileInstallation: %s", dlerror()]);
        return;
    }
    uninstall_error = nil;
    int returned = uninstall((CFStringRef)identifier, (CFDictionaryRef)[NSDictionary dictionary], uninstall_progress, NULL);
    if (uninstall_error && [uninstall_error isEqualToString:@"MissingContainer"]) {
        [details addObject:[NSString stringWithFormat:@"%@ has no data container, as an application placed in /Applications has not", identifier]];
        if (!path) {
            add_problem(problems, [NSString stringWithFormat:@"installd gives %@ no path", identifier]);
            return;
        }
        NSError *error = nil;
        if (![[NSFileManager defaultManager] removeItemAtPath:path error:&error]) {
            add_problem(problems, [NSString stringWithFormat:@"cannot remove %@: %@", path, [error localizedDescription]]);
            return;
        }
        unregister_application(path, details, problems);
        restart_installd(problems);
        if ([lookup_applications(nil, problems) objectForKey:identifier])
            add_problem(problems, [NSString stringWithFormat:@"installd still lists %@ after its bundle was removed", identifier]);
        else {
            record_application(identifier, NO, problems);
            [details addObject:[NSString stringWithFormat:@"%@ deleted", identifier]];
            notify_post(APPLICATION_UNINSTALLED);
        }
        return;
    }
    if (returned != 0) {
        add_problem(problems, [NSString stringWithFormat:@"MobileInstallationUninstall returned %d for %@", returned, identifier]);
        return;
    }
    if ([lookup_applications(@"User", problems) objectForKey:identifier])
        add_problem(problems, [NSString stringWithFormat:@"installd still lists %@ after its uninstall", identifier]);
    else {
        record_application(identifier, NO, problems);
        [details addObject:[NSString stringWithFormat:@"%@ deleted", identifier]];
        notify_post(APPLICATION_UNINSTALLED);
    }
}

static void delete_application(NSString *identifier, NSMutableArray *details, NSMutableArray *problems)
{
    NSString *type = @"User";
    NSDictionary *record = [lookup_applications(@"User", problems) objectForKey:identifier];
    if (!record) {
        type = @"System";
        record = [lookup_applications(@"System", problems) objectForKey:identifier];
        if (!record) {
            add_problem(problems, [NSString stringWithFormat:@"%@ is not installed", identifier]);
            return;
        }
    }
    if (!application_deletable(identifier, type)) {
        add_problem(problems, [NSString stringWithFormat:@"%@ is a system application, and only user applications can be deleted", identifier]);
        return;
    }
    quit_application(identifier, executable_path(record), details, problems);
    uninstall_application(identifier, [record objectForKey:@"Path"], details, problems);
}

static void report_state(NSString *output, NSMutableArray *details, NSMutableArray *problems)
{
    void *services = dlopen(SPRINGBOARD_SERVICES, RTLD_LAZY);
    if (!services) {
        add_problem(problems, [NSString stringWithFormat:@"cannot load SpringBoardServices: %s", dlerror()]);
        return;
    }
    CFStringRef (*frontmost)(void) = (CFStringRef (*)(void))dlsym(services, "SBSCopyFrontmostApplicationDisplayIdentifier");
    mach_port_t (*server)(void) = (mach_port_t (*)(void))dlsym(services, "SBSSpringBoardServerPort");
    void (*lock_status)(mach_port_t, bool *, bool *) = (void (*)(mach_port_t, bool *, bool *))dlsym(services, "SBGetScreenLockStatus");
    if (!frontmost || !server || !lock_status) {
        add_problem(problems, @"SpringBoardServices has no frontmost or lock state function");
        return;
    }
    mach_port_t port = server();
    if (port == MACH_PORT_NULL) {
        add_problem(problems, @"SpringBoard has no service port");
        return;
    }
    bool locked = false, passcode = false;
    lock_status(port, &locked, &passcode);
    NSString *front = [(NSString *)frontmost() autorelease];
    NSString *text = [NSString stringWithFormat:@"front=%@\nlocked=%@\npasscode=%@\n",
                      front ? front : @"", locked ? @"yes" : @"no", passcode ? @"yes" : @"no"];
    if ([text writeToFile:output atomically:NO encoding:NSUTF8StringEncoding error:NULL])
        [details addObject:[NSString stringWithFormat:@"state output=%@", output]];
    else
        add_problem(problems, [NSString stringWithFormat:@"cannot write %@", output]);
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
        if ([problems count] == 0) {
            for (NSString *identifier in identifiers)
                record_application(identifier, YES, problems);
        }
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
                NSString *type = [request objectForKey:@"application-type"];
                [lines appendFormat:@"%@\t%@\t%@\t%@\n", identifier, path ? path : @"", name ? name : identifier,
                                    application_deletable(identifier, type) ? @"yes" : @"no"];
            }
            if ([lines writeToFile:output atomically:NO encoding:NSUTF8StringEncoding error:NULL]) {
                [details addObject:[NSString stringWithFormat:@"%lu applications; output=%@", (unsigned long)[found count], output]];
                ok = YES;
            } else {
                add_problem(problems, [NSString stringWithFormat:@"cannot write %@", output]);
            }
        }
    } else if ([kind isEqualToString:@"quit"] && identifier) {
        NSDictionary *record = application_record(identifier, problems);
        if (record)
            quit_application(identifier, executable_path(record), details, problems);
        ok = [problems count] == 0;
    } else if ([kind isEqualToString:@"delete"] && identifier) {
        delete_application(identifier, details, problems);
        ok = [problems count] == 0;
    } else if ([kind isEqualToString:@"state"]) {
        report_state([REQUESTS stringByAppendingPathComponent:[base stringByAppendingString:@".state"]], details, problems);
        ok = [problems count] == 0;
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
