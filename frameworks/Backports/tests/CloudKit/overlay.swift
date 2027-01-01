import CloudKit

func record(named name: String) -> CKRecord {
    let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: name))
    record["title"] = name as NSString
    return record
}

func conflict(_ error: Error) -> [CKRecord?] {
    guard let failure = error as? CKError, failure.code == .serverRecordChanged else {
        return []
    }
    return [failure.serverRecord, failure.clientRecord, failure.ancestorRecord]
}

func delay(_ error: CKError) -> Double? {
    return error.retryAfterSeconds
}

func failures(_ error: CKError) -> [AnyHashable: Error]? {
    return error.partialErrorsByItemID
}

func matches(_ error: Error) -> Bool {
    switch error {
    case CKError.networkFailure, CKError.unknownItem:
        return true
    default:
        return false
    }
}

func fields() -> [String] {
    let zone = CKRecordZone.ID(zoneName: "Notes")
    let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(zoneID: zone))
    record["title"] = "Milk"
    record["count"] = 3
    record["tags"] = ["a", "b"]
    record["place"] = CLLocation(latitude: 1, longitude: 2)
    let title: String? = record["title"]
    let count = record["count"] as? Int
    record.encryptedValues["secret"] = title
    return record.map { key, value in "\(key)=\(value) \(count ?? 0)" } + record.allKeys() + record.changedKeys()
}

func query() -> String {
    return CKQuery(recordType: CKRecord.SystemType.userRecord, predicate: NSPredicate(value: true)).recordType + CKRecord.SystemFieldKey.parent
}
