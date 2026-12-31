#include "../revenant_impl.h"
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

extern NSURLResourceKey const BACKPORT_IMPL(NSURLIsApplicationKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLCanonicalPathKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLContentTypeKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLFileContentIdentifierKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLMayShareFileContentKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLMayHaveExtendedAttributesKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLIsPurgeableKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLIsSparseKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLDirectoryEntryCountKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLFileIdentifierKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLFileProtectionKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLGenerationIdentifierKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLDocumentIdentifierKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLAddedToDirectoryDateKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeIsEncryptedKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeIsRootFileSystemKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsCompressionKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsFileCloningKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsSwapRenamingKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsExclusiveRenamingKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsImmutableFilesKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsAccessPermissionsKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSupportsFileProtectionKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeAvailableCapacityForImportantUsageKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeAvailableCapacityForOpportunisticUsageKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeTypeNameKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeSubtypeKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLVolumeMountFromLocationKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemDownloadingStatusKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemDownloadingErrorKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemUploadingErrorKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemDownloadRequestedKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemContainerDisplayNameKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemIsExcludedFromSyncKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousItemIsSharedKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserPermissionsKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousSharedItemCurrentUserRoleKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousSharedItemMostRecentEditorNameComponentsKey);
extern NSURLResourceKey const BACKPORT_IMPL(NSURLUbiquitousSharedItemOwnerNameComponentsKey);
extern NSString *const BACKPORT_IMPL(NSURLFileProtectionComplete);
extern NSString *const BACKPORT_IMPL(NSURLFileProtectionCompleteUnlessOpen);
extern NSString *const BACKPORT_IMPL(NSURLFileProtectionCompleteWhenUserInactive);
extern NSString *const BACKPORT_IMPL(NSURLFileProtectionCompleteUntilFirstUserAuthentication);
extern NSString *const BACKPORT_IMPL(NSURLFileProtectionNone);

BOOL revenant_resource_is_local(NSString *key);
BOOL revenant_resource_is_settable(NSString *key);
BOOL revenant_resource_value(NSURL *URL, NSString *key, id *value, NSError **error);
BOOL revenant_resource_compute(NSURL *URL, NSString *key, id *value, NSError **error);
BOOL revenant_resource_set_value(NSURL *URL, NSString *key, id value, NSError **error);
void revenant_resource_set_temporary(NSURL *URL, NSString *key, id value);
void revenant_resource_remove_temporary(NSURL *URL, NSString *key);
Boolean revenant_original_copy_property(CFURLRef url, CFStringRef key, void *value, CFErrorRef *error);
CFDictionaryRef revenant_original_copy_properties(CFURLRef url, CFArrayRef keys, CFErrorRef *error);
