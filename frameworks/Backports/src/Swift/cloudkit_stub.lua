local layout = import("revenant.apple.device_layout", {anonymous = true})
function stub()
    return {
        {
            library = "CloudKitBackports",
            installName = layout.lib("org.revenant.backports") .. "/libCloudKitBackports.dylib",
            targets = {"armv7-ios", "arm64-ios", "arm64e-ios"},
            objcClasses = {"CKAsset", "CKQuery", "CKRecord", "CKRecordID", "CKRecordZone", "CKRecordZoneID", "CKReference"},
            symbols = {
                "_CKCurrentUserDefaultName",
                "_CKErrorDomain",
                "_CKErrorRetryAfterKey",
                "_CKPartialErrorsByItemIDKey",
                "_CKRecordChangedErrorAncestorRecordKey",
                "_CKRecordChangedErrorClientRecordKey",
                "_CKRecordChangedErrorServerRecordKey",
                "_CKRecordCreationDateKey",
                "_CKRecordCreatorUserRecordIDKey",
                "_CKRecordLastModifiedUserRecordIDKey",
                "_CKRecordModificationDateKey",
                "_CKRecordParentKey",
                "_CKRecordRecordIDKey",
                "_CKRecordShareKey",
                "_CKRecordTypeShare",
                "_CKRecordTypeUserRecord",
                "_CKRecordZoneDefaultName",
            },
        },
    }
end
