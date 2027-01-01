@_exported import CloudKit
import Foundation

extension CKError {
    public var partialErrorsByItemID: [AnyHashable: Error]? {
        return userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error]
    }

    public var retryAfterSeconds: Double? {
        return (userInfo[CKErrorRetryAfterKey] as? NSNumber)?.doubleValue
    }

    public var serverRecord: CKRecord? {
        return userInfo[CKRecordChangedErrorServerRecordKey] as? CKRecord
    }

    public var clientRecord: CKRecord? {
        return userInfo[CKRecordChangedErrorClientRecordKey] as? CKRecord
    }

    public var ancestorRecord: CKRecord? {
        return userInfo[CKRecordChangedErrorAncestorRecordKey] as? CKRecord
    }
}
