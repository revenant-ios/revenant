#import <Foundation/Foundation.h>
#import <sys/attr.h>
#import <sys/xattr.h>
#import <sys/clonefile.h>
#import <fcntl.h>
#import <unistd.h>
#import <stdio.h>

#ifdef REVENANT_CANDIDATE
#import "RevenantResourceValues.h"
#endif

static void write_file(NSString *path, NSString *text)
{
    [text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL];
}

static void make_fixtures(NSString *root)
{
    NSFileManager *manager = [NSFileManager defaultManager];
    [manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"plain"] withIntermediateDirectories:YES attributes:nil error:NULL];
    [manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"Thing.app/Contents"] withIntermediateDirectories:YES attributes:nil error:NULL];
    [manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"Named"] withIntermediateDirectories:YES attributes:nil error:NULL];
    [manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"fw.framework"] withIntermediateDirectories:YES attributes:nil error:NULL];
    [manager createDirectoryAtPath:[root stringByAppendingPathComponent:@"Empty.app"] withIntermediateDirectories:YES attributes:nil error:NULL];
    write_file([root stringByAppendingPathComponent:@"file.txt"], @"hello");
    write_file([root stringByAppendingPathComponent:@"noext"], @"data");
    write_file([root stringByAppendingPathComponent:@"plain/inner.txt"], @"x");
    write_file([root stringByAppendingPathComponent:@"Thing.app/Contents/Info.plist"], @"");
    write_file([root stringByAppendingPathComponent:@"Named/Info.plist"], @"<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict><key>CFBundlePackageType</key><string>APPL</string></dict></plist>");
    write_file([root stringByAppendingPathComponent:@"y.app"], @"app");
    write_file([root stringByAppendingPathComponent:@"sparse.bin"], @"");
    write_file([root stringByAppendingPathComponent:@"clone-source.txt"], @"clone");
    clonefile([[root stringByAppendingPathComponent:@"clone-source.txt"] fileSystemRepresentation], [[root stringByAppendingPathComponent:@"clone.txt"] fileSystemRepresentation], 0);
    setxattr([[root stringByAppendingPathComponent:@"file.txt"] fileSystemRepresentation], "com.revenant.test", "yes", 3, 0, 0);
    symlink([[root stringByAppendingPathComponent:@"file.txt"] fileSystemRepresentation], [[root stringByAppendingPathComponent:@"lnk"] fileSystemRepresentation]);
    symlink([[root stringByAppendingPathComponent:@"plain"] fileSystemRepresentation], [[root stringByAppendingPathComponent:@"linkdir"] fileSystemRepresentation]);
    symlink([[root stringByAppendingPathComponent:@"Empty.app"] fileSystemRepresentation], [[root stringByAppendingPathComponent:@"lnk.app"] fileSystemRepresentation]);
    int descriptor = open([[root stringByAppendingPathComponent:@"sparse.bin"] fileSystemRepresentation], O_WRONLY);
    ftruncate(descriptor, 1048576);
    close(descriptor);
}

static NSString *describe_value(id value, NSString *root)
{
    if (!value)
        return @"nil";
    if ([value isKindOfClass:[NSNumber class]])
        return [NSString stringWithFormat:@"%lld", [value longLongValue]];
    if ([value isKindOfClass:[NSDate class]])
        return [NSString stringWithFormat:@"%.3f", [value timeIntervalSince1970]];
    if ([value isKindOfClass:[NSData class]]) {
        NSMutableString *hex = [NSMutableString string];
        const unsigned char *bytes = [value bytes];
        for (NSUInteger index = 0; index < [value length]; index++)
            [hex appendFormat:@"%02x", bytes[index]];
        return hex;
    }
    return [[value description] stringByReplacingOccurrencesOfString:root withString:@"<root>"];
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        NSString *root = [NSString stringWithUTF8String:argv[1]];
        if (![[NSFileManager defaultManager] fileExistsAtPath:[root stringByAppendingPathComponent:@"file.txt"]])
            make_fixtures(root);
        NSArray *labels = @[@"file.txt", @"noext", @"clone.txt", @"plain", @"Named", @"Thing.app", @"y.app", @"fw.framework", @"Empty.app", @"lnk", @"linkdir", @"lnk.app", @"sparse.bin", @"missing", @"/", @"/usr/lib", @"/Volumes", @"/tmp", @"/Applications/Safari.app"];
        NSArray *keys = @[NSURLIsApplicationKey, NSURLCanonicalPathKey, NSURLContentTypeKey, NSURLFileContentIdentifierKey, NSURLMayShareFileContentKey,
                          NSURLMayHaveExtendedAttributesKey, NSURLIsPurgeableKey, NSURLIsSparseKey, NSURLDirectoryEntryCountKey, NSURLFileIdentifierKey,
                          NSURLFileProtectionKey, NSURLGenerationIdentifierKey, NSURLDocumentIdentifierKey, NSURLAddedToDirectoryDateKey,
                          NSURLVolumeIsEncryptedKey, NSURLVolumeIsRootFileSystemKey, NSURLVolumeSupportsCompressionKey, NSURLVolumeSupportsFileCloningKey,
                          NSURLVolumeSupportsSwapRenamingKey, NSURLVolumeSupportsExclusiveRenamingKey, NSURLVolumeSupportsImmutableFilesKey,
                          NSURLVolumeSupportsAccessPermissionsKey, NSURLVolumeSupportsFileProtectionKey, NSURLVolumeAvailableCapacityForImportantUsageKey,
                          NSURLVolumeAvailableCapacityForOpportunisticUsageKey, NSURLVolumeTypeNameKey, NSURLVolumeSubtypeKey, NSURLVolumeMountFromLocationKey,
                          NSURLUbiquitousItemDownloadingStatusKey, NSURLUbiquitousItemDownloadingErrorKey, NSURLUbiquitousItemUploadingErrorKey,
                          NSURLUbiquitousItemDownloadRequestedKey, NSURLUbiquitousItemContainerDisplayNameKey, NSURLUbiquitousItemIsExcludedFromSyncKey,
                          NSURLUbiquitousItemIsSharedKey, NSURLUbiquitousSharedItemCurrentUserPermissionsKey, NSURLUbiquitousSharedItemCurrentUserRoleKey,
                          NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey, NSURLUbiquitousSharedItemOwnerNameComponentsKey];
        for (NSString *label in labels) {
            NSString *path = [label hasPrefix:@"/"] ? label : [root stringByAppendingPathComponent:label];
            NSURL *URL = [NSURL fileURLWithPath:path];
            for (NSString *key in keys) {
                id value = nil;
                NSError *error = nil;
                BOOL ok;
#ifdef REVENANT_CANDIDATE
                ok = revenant_resource_compute(URL, key, &value, &error);
#else
                ok = [URL getResourceValue:&value forKey:key error:&error];
#endif
                printf("%s\t%s\t%s\t%s\n", label.UTF8String, key.UTF8String, ok ? describe_value(value, root).UTF8String : "error", error ? [[NSString stringWithFormat:@"%@:%ld", error.domain, (long)error.code] UTF8String] : "-");
            }
        }
    }
    return 0;
}
