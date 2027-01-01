#import "../app/revenant_check.h"
#include <fcntl.h>
#include <unistd.h>

REVENANT_CASE(foundation_url_resource_values)
{
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-resource-values"];
    int file = open(path.fileSystemRepresentation, O_CREAT | O_TRUNC | O_RDWR, 0600);
    revenant_expect_true(@"the file is written", file >= 0 && write(file, "revenant", 8) == 8, path);
    close(file);
    NSURL *URL = [NSURL fileURLWithPath:path];

    id size = nil, purgeable = nil;
    NSError *error = nil;
    BOOL asked = [URL getResourceValue:&size forKey:NSURLFileSizeKey error:&error];
    revenant_expect_true(@"a key the system knows is answered by the system", asked && [size longLongValue] == (negative ? 9 : 8), [size description]);
    asked = [URL getResourceValue:&purgeable forKey:NSURLIsPurgeableKey error:&error];
    revenant_expect_true(@"a key of iOS 14 has a value", asked && [purgeable isEqual:negative ? @YES : @NO], [purgeable description]);

    NSDictionary *values = [URL resourceValuesForKeys:@[NSURLFileSizeKey, NSURLIsPurgeableKey, NSURLMayShareFileContentKey] error:&error];
    revenant_expect_integer(@"old and new keys are answered together", values.count, negative ? 2 : 3);
    revenant_expect_true(@"with the values of the single calls",
                         [values[NSURLFileSizeKey] isEqual:size] && [values[NSURLIsPurgeableKey] isEqual:purgeable], [values description]);

    unlink(path.fileSystemRepresentation);
    NSURL *missing = [NSURL fileURLWithPath:path];
    error = nil;
    asked = [missing getResourceValue:&purgeable forKey:NSURLIsPurgeableKey error:&error];
    revenant_expect_true(@"a new key of a missing file is an error", !asked && error != nil, [error description]);
}
