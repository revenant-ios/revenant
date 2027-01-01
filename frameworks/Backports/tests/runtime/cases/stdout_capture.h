#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

static inline NSArray<NSString *> *revenant_capture_lines(void (*run)(void))
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-capture.txt"];
    FILE *file = fopen(path.fileSystemRepresentation, "w");
    fflush(stdout);
    int saved = dup(STDOUT_FILENO);
    dup2(fileno(file), STDOUT_FILENO);
    run();
    fflush(stdout);
    dup2(saved, STDOUT_FILENO);
    close(saved);
    fclose(file);
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL] ?: @"";
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (line.length > 0)
            [lines addObject:line];
    }
    return lines;
}

static inline NSUInteger revenant_compare_lines(NSArray<NSString *> *found, const char *const *expected, unsigned int count,
                                                NSString **first)
{
    NSUInteger differing = 0;
    for (NSUInteger index = 0; index < found.count || index < count; index++) {
        NSString *have = index < found.count ? found[index] : @"(nothing)";
        NSString *want = index < count ? [NSString stringWithUTF8String:expected[index]] : @"(nothing)";
        if ([have isEqualToString:want])
            continue;
        differing++;
        if (differing == 1)
            *first = [NSString stringWithFormat:@"line %lu: found %@, expected %@", (unsigned long)index, have, want];
    }
    return differing;
}
