#import "RevenantResourceValues.h"
#include "../setup.h"

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>
#import <TargetConditionals.h>
#import <objc/runtime.h>
#if TARGET_OS_IPHONE
#import <MobileCoreServices/MobileCoreServices.h>
#else
#import <CoreServices/CoreServices.h>
#endif

typedef id (*revenant_value_function)(NSURL *URL, const char *path, struct stat *status, NSError **error);

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int64_t fileid;
} revenant_file_identifier_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int32_t generation;
    u_int64_t fileid;
} revenant_file_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int32_t document;
} revenant_document_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int64_t clone;
} revenant_clone_identifier_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    struct timespec added;
} revenant_added_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int32_t clones;
} revenant_clone_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    u_int32_t entries;
} revenant_entry_attributes;

typedef struct __attribute__((packed)) {
    u_int32_t length;
    attribute_set_t returned;
    vol_capabilities_attr_t capabilities;
    u_int32_t subtype;
} revenant_volume_attributes;

static void *revenant_core_foundation(void)
{
    static void *handle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = dlopen("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation", RTLD_LAZY);
    });
    return handle;
}

Boolean revenant_original_copy_property(CFURLRef url, CFStringRef key, void *value, CFErrorRef *error)
{
    static Boolean (*original)(CFURLRef, CFStringRef, void *, CFErrorRef *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        original = (Boolean (*)(CFURLRef, CFStringRef, void *, CFErrorRef *))dlsym(revenant_core_foundation(), "CFURLCopyResourcePropertyForKey");
    });
    return original(url, key, value, error);
}

CFDictionaryRef revenant_original_copy_properties(CFURLRef url, CFArrayRef keys, CFErrorRef *error)
{
    static CFDictionaryRef (*original)(CFURLRef, CFArrayRef, CFErrorRef *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        original = (CFDictionaryRef (*)(CFURLRef, CFArrayRef, CFErrorRef *))dlsym(revenant_core_foundation(), "CFURLCopyResourcePropertiesForKeys");
    });
    return original(url, keys, error);
}

static NSSet *revenant_keys;
static uint8_t revenant_filter[4096];

static CFIndex revenant_filter_index(CFStringRef name, CFIndex length)
{
    return (length * 131 + CFStringGetCharacterAtIndex(name, 5) * 31 + CFStringGetCharacterAtIndex(name, 6) * 7 + CFStringGetCharacterAtIndex(name, length - 4)) & 4095;
}

REVENANT_SETUP(load, revenant_index_local_keys)
{
    revenant_keys = [NSSet setWithObjects:BACKPORT_IMPL(NSURLIsApplicationKey), BACKPORT_IMPL(NSURLCanonicalPathKey), BACKPORT_IMPL(NSURLContentTypeKey),
        BACKPORT_IMPL(NSURLFileContentIdentifierKey), BACKPORT_IMPL(NSURLMayShareFileContentKey), BACKPORT_IMPL(NSURLMayHaveExtendedAttributesKey),
        BACKPORT_IMPL(NSURLIsPurgeableKey), BACKPORT_IMPL(NSURLIsSparseKey), BACKPORT_IMPL(NSURLDirectoryEntryCountKey),
        BACKPORT_IMPL(NSURLFileIdentifierKey), BACKPORT_IMPL(NSURLFileProtectionKey), BACKPORT_IMPL(NSURLGenerationIdentifierKey),
        BACKPORT_IMPL(NSURLDocumentIdentifierKey), BACKPORT_IMPL(NSURLAddedToDirectoryDateKey), BACKPORT_IMPL(NSURLVolumeIsEncryptedKey),
        BACKPORT_IMPL(NSURLVolumeIsRootFileSystemKey), BACKPORT_IMPL(NSURLVolumeSupportsCompressionKey), BACKPORT_IMPL(NSURLVolumeSupportsFileCloningKey),
        BACKPORT_IMPL(NSURLVolumeSupportsSwapRenamingKey), BACKPORT_IMPL(NSURLVolumeSupportsExclusiveRenamingKey),
        BACKPORT_IMPL(NSURLVolumeSupportsImmutableFilesKey), BACKPORT_IMPL(NSURLVolumeSupportsAccessPermissionsKey),
        BACKPORT_IMPL(NSURLVolumeSupportsFileProtectionKey), BACKPORT_IMPL(NSURLVolumeAvailableCapacityForImportantUsageKey),
        BACKPORT_IMPL(NSURLVolumeAvailableCapacityForOpportunisticUsageKey), BACKPORT_IMPL(NSURLVolumeTypeNameKey), BACKPORT_IMPL(NSURLVolumeSubtypeKey),
        BACKPORT_IMPL(NSURLVolumeMountFromLocationKey), BACKPORT_IMPL(NSURLUbiquitousItemDownloadingStatusKey),
        BACKPORT_IMPL(NSURLUbiquitousItemDownloadingErrorKey), BACKPORT_IMPL(NSURLUbiquitousItemUploadingErrorKey),
        BACKPORT_IMPL(NSURLUbiquitousItemDownloadRequestedKey), BACKPORT_IMPL(NSURLUbiquitousItemContainerDisplayNameKey),
        BACKPORT_IMPL(NSURLUbiquitousItemIsExcludedFromSyncKey), BACKPORT_IMPL(NSURLUbiquitousItemIsSharedKey),
        BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserPermissionsKey), BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserRoleKey),
        BACKPORT_IMPL(NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey), BACKPORT_IMPL(NSURLUbiquitousSharedItemOwnerNameComponentsKey), nil];
    for (NSString *key in revenant_keys)
        revenant_filter[revenant_filter_index((__bridge CFStringRef)key, CFStringGetLength((__bridge CFStringRef)key))] = 1;
}

BOOL revenant_resource_is_local(NSString *key)
{
    CFStringRef name = (__bridge CFStringRef)key;
    CFIndex length = CFStringGetLength(name);
    if (length < 8 || !revenant_filter[revenant_filter_index(name, length)])
        return NO;
    return [revenant_keys containsObject:key];
}

static NSSet *revenant_ubiquitous_keys(void)
{
    static NSSet *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = [NSSet setWithObjects:BACKPORT_IMPL(NSURLUbiquitousItemDownloadingStatusKey), BACKPORT_IMPL(NSURLUbiquitousItemDownloadingErrorKey),
                BACKPORT_IMPL(NSURLUbiquitousItemUploadingErrorKey), BACKPORT_IMPL(NSURLUbiquitousItemDownloadRequestedKey),
                BACKPORT_IMPL(NSURLUbiquitousItemContainerDisplayNameKey), BACKPORT_IMPL(NSURLUbiquitousItemIsExcludedFromSyncKey),
                BACKPORT_IMPL(NSURLUbiquitousItemIsSharedKey), BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserPermissionsKey),
                BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserRoleKey), BACKPORT_IMPL(NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey),
                BACKPORT_IMPL(NSURLUbiquitousSharedItemOwnerNameComponentsKey), nil];
    });
    return keys;
}

static BOOL revenant_resource_is_ubiquitous(NSString *key)
{
    return [revenant_ubiquitous_keys() containsObject:key];
}

BOOL revenant_resource_is_settable(NSString *key)
{
    return [key isEqualToString:BACKPORT_IMPL(NSURLFileProtectionKey)];
}

static NSError *revenant_error(NSURL *URL, int code)
{
    if (code == ENOENT)
        return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadNoSuchFileError userInfo:@{NSURLErrorKey: URL}];
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:code userInfo:@{NSURLErrorKey: URL}];
}

static NSString *revenant_protection_name(int protectionClass)
{
    switch (protectionClass) {
        case 1: return BACKPORT_IMPL(NSURLFileProtectionComplete);
        case 2: return BACKPORT_IMPL(NSURLFileProtectionCompleteUnlessOpen);
        case 3: return BACKPORT_IMPL(NSURLFileProtectionCompleteUntilFirstUserAuthentication);
        case 4: return BACKPORT_IMPL(NSURLFileProtectionNone);
    }
    return nil;
}

static int revenant_protection_class(NSString *name)
{
    if ([name isEqualToString:BACKPORT_IMPL(NSURLFileProtectionComplete)])
        return 1;
    if ([name isEqualToString:BACKPORT_IMPL(NSURLFileProtectionCompleteUnlessOpen)] || [name isEqualToString:BACKPORT_IMPL(NSURLFileProtectionCompleteWhenUserInactive)])
        return 2;
    if ([name isEqualToString:BACKPORT_IMPL(NSURLFileProtectionCompleteUntilFirstUserAuthentication)])
        return 3;
    if ([name isEqualToString:BACKPORT_IMPL(NSURLFileProtectionNone)])
        return 4;
    return 0;
}

static BOOL revenant_volume_of(const char *path, struct statfs *volume)
{
    return statfs(path, volume) == 0;
}

static BOOL revenant_volume_attributes_of(const char *path, revenant_volume_attributes *attributes)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS, .volattr = ATTR_VOL_INFO | ATTR_VOL_CAPABILITIES | ATTR_VOL_FSSUBTYPE};
    memset(attributes, 0, sizeof *attributes);
    return getattrlist(path, &list, attributes, sizeof *attributes, 0) == 0;
}

static u_int32_t revenant_capabilities(const char *path, int set)
{
    revenant_volume_attributes attributes;
    if (!revenant_volume_attributes_of(path, &attributes) || !(attributes.returned.volattr & ATTR_VOL_CAPABILITIES))
        return 0;
    return attributes.capabilities.capabilities[set];
}

static id revenant_nil(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return nil;
}

static id revenant_is_purgeable(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @NO;
}

static id revenant_is_application(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @(!S_ISLNK(status->st_mode) && [URL.pathExtension caseInsensitiveCompare:@"app"] == NSOrderedSame);
}

static id revenant_canonical_path(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    NSString *full = URL.path;
    if (full.length <= 1)
        return full;
    int folder = open(full.stringByDeletingLastPathComponent.fileSystemRepresentation, O_RDONLY);
    if (folder < 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    char buffer[MAXPATHLEN];
    int result = fcntl(folder, F_GETPATH, buffer);
    int failure = errno;
    close(folder);
    if (result != 0) {
        if (error)
            *error = revenant_error(URL, failure);
        return nil;
    }
    return [[NSString stringWithUTF8String:buffer] stringByAppendingPathComponent:full.lastPathComponent];
}

static BOOL revenant_is_mount_point(const char *path)
{
    struct statfs volume;
    return revenant_volume_of(path, &volume) && !strcmp(volume.f_mntonname, path);
}

static id revenant_content_type(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    if (S_ISLNK(status->st_mode))
        return @"public.symlink";
    if (S_ISDIR(status->st_mode) && revenant_is_mount_point(path))
        return @"public.volume";
    NSString *extension = URL.pathExtension;
    if (!extension.length)
        return S_ISDIR(status->st_mode) ? @"public.folder" : @"public.data";
    NSArray *types = CFBridgingRelease(UTTypeCreateAllIdentifiersForTag(kUTTagClassFilenameExtension, (__bridge CFStringRef)extension, NULL));
    NSString *bundle = nil, *file = nil;
    for (NSString *type in types) {
        BOOL package = UTTypeConformsTo((__bridge CFStringRef)type, CFSTR("com.apple.bundle")) || UTTypeConformsTo((__bridge CFStringRef)type, CFSTR("com.apple.package"));
        if (package && !bundle)
            bundle = type;
        if (!package && !file)
            file = type;
    }
    if (S_ISDIR(status->st_mode))
        return bundle ?: @"public.folder";
    return file ?: bundle ?: @"public.data";
}

static id revenant_file_identifier(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_FILEID};
    revenant_file_identifier_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW) != 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    if (!(attributes.returned.commonattr & ATTR_CMN_FILEID))
        return nil;
    return @(attributes.fileid);
}

static id revenant_content_identifier(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS, .forkattr = ATTR_CMNEXT_CLONEID};
    revenant_clone_identifier_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) != 0 || !(attributes.returned.forkattr & ATTR_CMNEXT_CLONEID))
        return revenant_file_identifier(URL, path, status, error);
    return @(attributes.clone);
}

static id revenant_generation_identifier(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_GEN_COUNT | ATTR_CMN_FILEID};
    revenant_file_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) != 0) {
        if (errno != EINVAL && error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    if ((attributes.returned.commonattr & (ATTR_CMN_GEN_COUNT | ATTR_CMN_FILEID)) != (ATTR_CMN_GEN_COUNT | ATTR_CMN_FILEID))
        return nil;
    uint8_t bytes[12];
    uint64_t fileid = CFSwapInt64HostToLittle(attributes.fileid);
    uint32_t generation = CFSwapInt32HostToLittle(attributes.generation);
    memcpy(bytes, &fileid, 8);
    memcpy(bytes + 8, &generation, 4);
    return [NSData dataWithBytes:bytes length:sizeof bytes];
}

static id revenant_document_identifier(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_DOCUMENT_ID};
    revenant_document_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) != 0) {
        if (errno != EINVAL && error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    if (!(attributes.returned.commonattr & ATTR_CMN_DOCUMENT_ID) || !attributes.document)
        return nil;
    return @(attributes.document);
}

static id revenant_added_date(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS | ATTR_CMN_ADDEDTIME};
    revenant_added_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) != 0)
        return nil;
    if (!(attributes.returned.commonattr & ATTR_CMN_ADDEDTIME))
        return nil;
    return [NSDate dateWithTimeIntervalSince1970:attributes.added.tv_sec + attributes.added.tv_nsec / 1e9];
}

static id revenant_may_share(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS, .forkattr = ATTR_CMNEXT_CLONE_REFCNT};
    revenant_clone_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW | FSOPT_ATTR_CMN_EXTENDED) != 0)
        return @NO;
    if (!(attributes.returned.forkattr & ATTR_CMNEXT_CLONE_REFCNT))
        return @NO;
    return @(attributes.clones > 1);
}

static id revenant_has_extended_attributes(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @(listxattr(path, NULL, 0, XATTR_NOFOLLOW) > 0);
}

static id revenant_is_sparse(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @(S_ISREG(status->st_mode) && (off_t)status->st_blocks * DEV_BSIZE < status->st_size);
}

static id revenant_entry_count(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    if (!S_ISDIR(status->st_mode))
        return nil;
    struct attrlist list = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = ATTR_CMN_RETURNED_ATTRS, .dirattr = ATTR_DIR_ENTRYCOUNT};
    revenant_entry_attributes attributes;
    memset(&attributes, 0, sizeof attributes);
    if (getattrlist(path, &list, &attributes, sizeof attributes, FSOPT_NOFOLLOW) != 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    if (!(attributes.returned.dirattr & ATTR_DIR_ENTRYCOUNT))
        return nil;
    return @(attributes.entries);
}

static id revenant_file_protection(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    if (S_ISLNK(status->st_mode))
        return nil;
    int descriptor = open(path, O_RDONLY | O_SYMLINK);
    if (descriptor < 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return nil;
    }
    int protectionClass = fcntl(descriptor, F_GETPROTECTIONCLASS);
    int failure = errno;
    close(descriptor);
    if (protectionClass < 0) {
        if (error)
            *error = revenant_error(URL, failure);
        return nil;
    }
    return revenant_protection_name(protectionClass);
}

static id revenant_volume_is_root(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct statfs volume;
    if (!revenant_volume_of(path, &volume))
        return nil;
    return @((volume.f_flags & MNT_ROOTFS) != 0);
}

static id revenant_volume_is_encrypted(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @NO;
}

static id revenant_volume_supports_compression(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_FORMAT) & VOL_CAP_FMT_DECMPFS_COMPRESSION) != 0);
}

static id revenant_volume_supports_cloning(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_INTERFACES) & VOL_CAP_INT_CLONE) != 0);
}

static id revenant_volume_supports_swap_renaming(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_INTERFACES) & VOL_CAP_INT_RENAME_SWAP) != 0);
}

static id revenant_volume_supports_exclusive_renaming(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_INTERFACES) & VOL_CAP_INT_RENAME_EXCL) != 0);
}

static id revenant_volume_supports_immutable_files(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_FORMAT) & VOL_CAP_FMT_NO_IMMUTABLE_FILES) == 0);
}

static id revenant_volume_supports_access_permissions(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    return @((revenant_capabilities(path, VOL_CAPABILITIES_FORMAT) & VOL_CAP_FMT_NO_PERMISSIONS) == 0);
}

static id revenant_volume_supports_file_protection(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct statfs volume;
    if (!revenant_volume_of(path, &volume))
        return nil;
    return @((volume.f_flags & MNT_CPROTECT) != 0);
}

static id revenant_volume_available_capacity(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct statfs volume;
    if (!revenant_volume_of(path, &volume))
        return nil;
    return @((unsigned long long)volume.f_bavail * volume.f_bsize);
}

static id revenant_volume_type_name(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct statfs volume;
    if (!revenant_volume_of(path, &volume))
        return nil;
    return [NSString stringWithUTF8String:volume.f_fstypename];
}

static id revenant_volume_subtype(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    revenant_volume_attributes attributes;
    if (!revenant_volume_attributes_of(path, &attributes) || !(attributes.returned.volattr & ATTR_VOL_FSSUBTYPE))
        return @0;
    return @(attributes.subtype);
}

static id revenant_volume_mount_from(NSURL *URL, const char *path, struct stat *status, NSError **error)
{
    struct statfs volume;
    if (!revenant_volume_of(path, &volume))
        return nil;
    NSString *source = [NSString stringWithUTF8String:volume.f_mntfromname];
    return [source hasPrefix:@"/dev/"] ? [source substringFromIndex:5] : source;
}

static NSDictionary *revenant_value_functions(void)
{
    static NSDictionary *functions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *table = @{
            BACKPORT_IMPL(NSURLIsApplicationKey): [NSValue valueWithPointer:revenant_is_application],
            BACKPORT_IMPL(NSURLCanonicalPathKey): [NSValue valueWithPointer:revenant_canonical_path],
            BACKPORT_IMPL(NSURLContentTypeKey): [NSValue valueWithPointer:revenant_content_type],
            BACKPORT_IMPL(NSURLFileContentIdentifierKey): [NSValue valueWithPointer:revenant_content_identifier],
            BACKPORT_IMPL(NSURLFileIdentifierKey): [NSValue valueWithPointer:revenant_file_identifier],
            BACKPORT_IMPL(NSURLMayShareFileContentKey): [NSValue valueWithPointer:revenant_may_share],
            BACKPORT_IMPL(NSURLMayHaveExtendedAttributesKey): [NSValue valueWithPointer:revenant_has_extended_attributes],
            BACKPORT_IMPL(NSURLIsPurgeableKey): [NSValue valueWithPointer:revenant_is_purgeable],
            BACKPORT_IMPL(NSURLIsSparseKey): [NSValue valueWithPointer:revenant_is_sparse],
            BACKPORT_IMPL(NSURLDirectoryEntryCountKey): [NSValue valueWithPointer:revenant_entry_count],
            BACKPORT_IMPL(NSURLFileProtectionKey): [NSValue valueWithPointer:revenant_file_protection],
            BACKPORT_IMPL(NSURLGenerationIdentifierKey): [NSValue valueWithPointer:revenant_generation_identifier],
            BACKPORT_IMPL(NSURLDocumentIdentifierKey): [NSValue valueWithPointer:revenant_document_identifier],
            BACKPORT_IMPL(NSURLAddedToDirectoryDateKey): [NSValue valueWithPointer:revenant_added_date],
            BACKPORT_IMPL(NSURLVolumeIsEncryptedKey): [NSValue valueWithPointer:revenant_volume_is_encrypted],
            BACKPORT_IMPL(NSURLVolumeIsRootFileSystemKey): [NSValue valueWithPointer:revenant_volume_is_root],
            BACKPORT_IMPL(NSURLVolumeSupportsCompressionKey): [NSValue valueWithPointer:revenant_volume_supports_compression],
            BACKPORT_IMPL(NSURLVolumeSupportsFileCloningKey): [NSValue valueWithPointer:revenant_volume_supports_cloning],
            BACKPORT_IMPL(NSURLVolumeSupportsSwapRenamingKey): [NSValue valueWithPointer:revenant_volume_supports_swap_renaming],
            BACKPORT_IMPL(NSURLVolumeSupportsExclusiveRenamingKey): [NSValue valueWithPointer:revenant_volume_supports_exclusive_renaming],
            BACKPORT_IMPL(NSURLVolumeSupportsImmutableFilesKey): [NSValue valueWithPointer:revenant_volume_supports_immutable_files],
            BACKPORT_IMPL(NSURLVolumeSupportsAccessPermissionsKey): [NSValue valueWithPointer:revenant_volume_supports_access_permissions],
            BACKPORT_IMPL(NSURLVolumeSupportsFileProtectionKey): [NSValue valueWithPointer:revenant_volume_supports_file_protection],
            BACKPORT_IMPL(NSURLVolumeAvailableCapacityForImportantUsageKey): [NSValue valueWithPointer:revenant_volume_available_capacity],
            BACKPORT_IMPL(NSURLVolumeAvailableCapacityForOpportunisticUsageKey): [NSValue valueWithPointer:revenant_volume_available_capacity],
            BACKPORT_IMPL(NSURLVolumeTypeNameKey): [NSValue valueWithPointer:revenant_volume_type_name],
            BACKPORT_IMPL(NSURLVolumeSubtypeKey): [NSValue valueWithPointer:revenant_volume_subtype],
            BACKPORT_IMPL(NSURLVolumeMountFromLocationKey): [NSValue valueWithPointer:revenant_volume_mount_from],
            BACKPORT_IMPL(NSURLUbiquitousItemDownloadingStatusKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemDownloadingErrorKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemUploadingErrorKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemDownloadRequestedKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemContainerDisplayNameKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemIsExcludedFromSyncKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousItemIsSharedKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserPermissionsKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserRoleKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey): [NSValue valueWithPointer:revenant_nil],
            BACKPORT_IMPL(NSURLUbiquitousSharedItemOwnerNameComponentsKey): [NSValue valueWithPointer:revenant_nil],
        };
        functions = table;
    });
    return functions;
}

static char revenant_temporary_values;

static NSMutableDictionary *revenant_temporary_store(NSURL *URL, BOOL create)
{
    NSMutableDictionary *store = objc_getAssociatedObject(URL, &revenant_temporary_values);
    if (!store && create) {
        store = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(URL, &revenant_temporary_values, store, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return store;
}

void revenant_resource_set_temporary(NSURL *URL, NSString *key, id value)
{
    if (revenant_resource_is_local(key))
        revenant_temporary_store(URL, YES)[key] = value ?: [NSNull null];
}

void revenant_resource_remove_temporary(NSURL *URL, NSString *key)
{
    if (!key)
        objc_setAssociatedObject(URL, &revenant_temporary_values, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else
        [revenant_temporary_store(URL, NO) removeObjectForKey:key];
}

BOOL revenant_resource_value(NSURL *URL, NSString *key, id *value, NSError **error)
{
    id temporary = [revenant_temporary_store(URL, NO) objectForKey:key];
    if (temporary) {
        if (value)
            *value = [temporary isEqual:[NSNull null]] ? nil : temporary;
        return YES;
    }
    CFTypeRef cached = NULL;
    if (revenant_original_copy_property((__bridge CFURLRef)URL, (__bridge CFStringRef)key, &cached, NULL) && cached) {
        if (value)
            *value = CFBridgingRelease(cached);
        else
            CFRelease(cached);
        return YES;
    }
    return revenant_resource_compute(URL, key, value, error);
}

BOOL revenant_resource_compute(NSURL *URL, NSString *key, id *value, NSError **error)
{
    struct stat status;
    const char *path = URL.path.fileSystemRepresentation;
    if (lstat(path, &status) != 0) {
        if (revenant_resource_is_ubiquitous(key)) {
            if (value)
                *value = nil;
            return YES;
        }
        if (error)
            *error = revenant_error(URL, errno);
        return NO;
    }
    NSError *failure = nil;
    revenant_value_function function = [revenant_value_functions()[key] pointerValue];
    id answer = function(URL, path, &status, &failure);
    if (!answer && failure) {
        if (error)
            *error = failure;
        return NO;
    }
    if (value)
        *value = answer;
    return YES;
}

BOOL revenant_resource_set_value(NSURL *URL, NSString *key, id value, NSError **error)
{
    struct stat status;
    const char *path = URL.path.fileSystemRepresentation;
    if (lstat(path, &status) != 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return NO;
    }
    int protectionClass = [value isKindOfClass:[NSString class]] ? revenant_protection_class(value) : 0;
    if (!protectionClass) {
        if (error)
            *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:EINVAL userInfo:@{NSURLErrorKey: URL}];
        return NO;
    }
    int descriptor = open(path, O_RDONLY | O_SYMLINK);
    if (descriptor < 0) {
        if (error)
            *error = revenant_error(URL, errno);
        return NO;
    }
    int result = fcntl(descriptor, F_SETPROTECTIONCLASS, protectionClass);
    int failure = errno;
    close(descriptor);
    if (result != 0) {
        if (error)
            *error = revenant_error(URL, failure);
        return NO;
    }
    return YES;
}
