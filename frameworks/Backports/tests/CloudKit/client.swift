import CloudKit

let zone = CKRecordZone.ID(zoneName: "Notes", ownerName: "owner")
let defaultZone: CKRecordZone.ID = CKRecordZone.ID.default
let zoneName: String = CKRecordZone.ID.defaultZoneName
let record = CKRecord(recordType: "Note", recordID: CKRecord.ID(recordName: "one", zoneID: zone))
record["title"] = "Milk" as NSString
let action: CKRecord.Reference.Action = .deleteSelf
let legacy: CKRecord_Reference_Action = action
let reference = CKRecord.Reference(recordID: record.recordID, action: action)
let keys: [String] = record.allKeys()
let changed: [String] = record.changedKeys()
record.encryptedValues["secret"] = "value" as NSString
let count: Int = record.reduce(0) { total, _ in total + 1 }
func send(_ value: some Sendable) {}
send(record)
send(reference)
send(CKAsset(fileURL: URL(fileURLWithPath: "/etc/hosts")))
send(CKQuery(recordType: "Note", predicate: NSPredicate(value: true)))
send(CKRecord.SystemFieldKey.recordID)
send(zone)
send(defaultZone)
