#import "../app/revenant_check.h"
#import <CoreFoundation/CoreFoundation.h>
#include <fcntl.h>
#include <limits.h>
#include <stdlib.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <unistd.h>

static NSString *flat(id value)
{
    return [[value description] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

REVENANT_CASE(foundation_url_local_keys)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"revenant-local-keys"];
    [manager removeItemAtPath:folder error:NULL];
    [manager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *path = [folder stringByAppendingPathComponent:@"revenant.txt"];
    [@"revenant" writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    [@"second" writeToFile:[folder stringByAppendingPathComponent:@"second.txt"] atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    NSURL *URL = [NSURL fileURLWithPath:path];
    struct stat status;
    revenant_expect_integer(@"the file exists for the stat that the keys are compared with", stat(path.fileSystemRepresentation, &status), 0);

    id value = nil;
    NSError *error = nil;
    BOOL asked = [URL getResourceValue:&value forKey:NSURLIsApplicationKey error:&error];
    revenant_expect_true(@"a file is not an application", asked && [value isEqual:negative ? @YES : @NO], flat(value));

    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLCanonicalPathKey error:&error];
    char resolved[PATH_MAX];
    char *parent = realpath(folder.fileSystemRepresentation, resolved);
    NSString *canonical = [[NSString stringWithUTF8String:parent] stringByAppendingPathComponent:@"revenant.txt"];
    revenant_expect_true(@"the canonical path resolves the folder and keeps the name", asked && [value isEqual:canonical] != (BOOL)negative, flat(value));

    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLContentTypeKey error:&error];
    revenant_expect_true(@"a text file has the plain text type", asked && [value isEqual:@"public.plain-text"], flat(value));

    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLFileIdentifierKey error:&error];
    revenant_expect_true(@"the file identifier is the inode number", asked && [value unsignedLongLongValue] == (unsigned long long)status.st_ino, flat(value));

    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLGenerationIdentifierKey error:&error];
    revenant_expect_true(@"the generation count is not answered on iOS 6, whose kernel has no such attribute", asked && (value == nil) != (BOOL)negative, flat(value));

    NSDictionary *values = [URL resourceValuesForKeys:@[NSURLIsSparseKey, NSURLMayShareFileContentKey, NSURLFileSizeKey, NSURLUbiquitousItemIsSharedKey] error:&error];
    revenant_expect_integer(@"old and new keys are answered together, the iCloud key without a value", values.count, 3);
    revenant_expect_true(@"a small file is not sparse and not shared", [values[NSURLIsSparseKey] isEqual:@NO] && [values[NSURLMayShareFileContentKey] isEqual:@NO], flat(values));

    NSURL *folderURL = [NSURL fileURLWithPath:folder];
    value = nil;
    asked = [folderURL getResourceValue:&value forKey:NSURLDirectoryEntryCountKey error:&error];
    revenant_expect_true(@"a folder counts its two entries", asked && [value integerValue] == 2, flat(value));

    NSURL *volume = [NSURL fileURLWithPath:NSTemporaryDirectory()];
    value = nil;
    asked = [volume getResourceValue:&value forKey:NSURLVolumeTypeNameKey error:&error];
    revenant_expect_true(@"the volume has a type name", asked && [value length] > 0, flat(value));
    NSDictionary *capabilities = [volume resourceValuesForKeys:@[NSURLVolumeSupportsFileCloningKey, NSURLVolumeSupportsCompressionKey,
                                                              NSURLVolumeSupportsImmutableFilesKey, NSURLVolumeSupportsAccessPermissionsKey,
                                                              NSURLVolumeSupportsFileProtectionKey] error:&error];
    revenant_expect_true(@"an HFS volume of iOS 6 cannot clone or compress, and it keeps permissions",
                         [capabilities[NSURLVolumeSupportsFileCloningKey] isEqual:negative ? @YES : @NO]
                         && [capabilities[NSURLVolumeSupportsCompressionKey] isEqual:@NO]
                         && [capabilities[NSURLVolumeSupportsAccessPermissionsKey] isEqual:@YES], flat(capabilities));
    struct statfs filesystem;
    revenant_expect_integer(@"the volume of the temporary folder is read", statfs(NSTemporaryDirectory().fileSystemRepresentation, &filesystem), 0);
    NSNumber *free = @((unsigned long long)filesystem.f_bavail * filesystem.f_bsize);
    NSDictionary *space = [volume resourceValuesForKeys:@[NSURLVolumeAvailableCapacityForImportantUsageKey, NSURLVolumeAvailableCapacityForOpportunisticUsageKey] error:&error];
    revenant_expect_true(@"the free space for important use is the free space of a volume without purgeable space",
                         [space[NSURLVolumeAvailableCapacityForImportantUsageKey] isEqual:free] && [space[NSURLVolumeAvailableCapacityForOpportunisticUsageKey] isEqual:free], flat(@[space, free]));

    BOOL isProtected = [capabilities[NSURLVolumeSupportsFileProtectionKey] boolValue];
    BOOL set = [URL setResourceValue:NSURLFileProtectionCompleteUntilFirstUserAuthentication forKey:NSURLFileProtectionKey error:&error];
    revenant_expect_true(@"a volume that supports data protection takes the protection class, and one that does not refuses it",
                         (set == isProtected) != (BOOL)negative, flat(error));
    if (set) {
        value = nil;
        asked = [URL getResourceValue:&value forKey:NSURLFileProtectionKey error:&error];
        revenant_expect_true(@"the protection class that was set is read back", asked && [value isEqual:NSURLFileProtectionCompleteUntilFirstUserAuthentication], flat(value));
    }

    [URL setTemporaryResourceValue:@YES forKey:NSURLIsApplicationKey];
    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLIsApplicationKey error:&error];
    revenant_expect_true(@"a temporary value is answered", asked && [value isEqual:@YES], flat(value));
    [URL removeCachedResourceValueForKey:NSURLIsApplicationKey];
    value = nil;
    asked = [URL getResourceValue:&value forKey:NSURLIsApplicationKey error:&error];
    revenant_expect_true(@"removing the cached value answers again", asked && [value isEqual:@NO], flat(value));

    CFTypeRef copied = NULL;
    CFErrorRef cfError = NULL;
    Boolean copiedOK = CFURLCopyResourcePropertyForKey((__bridge CFURLRef)URL, (__bridge CFStringRef)NSURLFileIdentifierKey, &copied, &cfError);
    revenant_expect_true(@"the CoreFoundation copy answers the file identifier", copiedOK && copied && [(__bridge NSNumber *)copied unsignedLongLongValue] == (unsigned long long)status.st_ino, @"");
    if (copied)
        CFRelease(copied);
    CFDictionaryRef copies = CFURLCopyResourcePropertiesForKeys((__bridge CFURLRef)URL, (__bridge CFArrayRef)@[NSURLIsApplicationKey, NSURLFileSizeKey], &cfError);
    revenant_expect_integer(@"the CoreFoundation values of the keys answer both keys", copies ? CFDictionaryGetCount(copies) : -1, 2);
    if (copies)
        CFRelease(copies);

    NSDirectoryEnumerator *enumerator = [manager enumeratorAtURL:folderURL includingPropertiesForKeys:@[NSURLIsApplicationKey, NSURLFileIdentifierKey] options:0 errorHandler:NULL];
    NSUInteger seen = 0;
    for (NSURL *item in enumerator) {
        id identifier = nil;
        if ([item getResourceValue:&identifier forKey:NSURLFileIdentifierKey error:NULL] && identifier)
            seen++;
    }
    revenant_expect_integer(@"an enumerator answers the new keys of every item", seen, 2);

    value = nil;
    asked = [[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"missing"]] getResourceValue:&value forKey:NSURLFileIdentifierKey error:&error];
    revenant_expect_true(@"a new key of a missing file is an error", !asked && error != nil, flat(error));
    [manager removeItemAtPath:folder error:NULL];
}
