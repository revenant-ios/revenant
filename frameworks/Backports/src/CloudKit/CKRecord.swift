@_exported import CloudKit
import CoreLocation
import Foundation

public protocol CKRecordValueProtocol {}

public typealias CKRecordValue = __CKRecordObjCValue

extension String: CKRecordValueProtocol {}
extension Date: CKRecordValueProtocol {}
extension Data: CKRecordValueProtocol {}
extension Bool: CKRecordValueProtocol {}
extension Double: CKRecordValueProtocol {}
extension Float: CKRecordValueProtocol {}
extension Int: CKRecordValueProtocol {}
extension UInt: CKRecordValueProtocol {}
extension Int8: CKRecordValueProtocol {}
extension UInt8: CKRecordValueProtocol {}
extension Int16: CKRecordValueProtocol {}
extension UInt16: CKRecordValueProtocol {}
extension Int32: CKRecordValueProtocol {}
extension UInt32: CKRecordValueProtocol {}
extension Int64: CKRecordValueProtocol {}
extension UInt64: CKRecordValueProtocol {}
extension Array: CKRecordValueProtocol where Element: CKRecordValueProtocol {}
@nonobjc extension NSString: CKRecordValueProtocol {}
@nonobjc extension NSDate: CKRecordValueProtocol {}
@nonobjc extension NSData: CKRecordValueProtocol {}
@nonobjc extension NSNumber: CKRecordValueProtocol {}
@nonobjc extension NSArray: CKRecordValueProtocol {}
@nonobjc extension CKRecord.Reference: CKRecordValueProtocol {}
@nonobjc extension CKAsset: CKRecordValueProtocol {}
@nonobjc extension CLLocation: CKRecordValueProtocol {}

extension CKRecordKeyValueSetting {
    @nonobjc public subscript<T>(key: CKRecord.FieldKey) -> T? where T: CKRecordValueProtocol {
        get { return object(forKey: key) as? T }
        set { setObject(newValue.map { $0 as AnyObject } as? __CKRecordObjCValue, forKey: key) }
    }

    @nonobjc public subscript(key: CKRecord.FieldKey) -> CKRecordValueProtocol? {
        get { return object(forKey: key) as? CKRecordValueProtocol }
        set { setObject(newValue.map { $0 as AnyObject } as? __CKRecordObjCValue, forKey: key) }
    }
}

@nonobjc extension CKRecordZone.ID: @unchecked Sendable {
    public static let `default`: CKRecordZone.ID = CKRecordZone.default().zoneID

    public static let defaultZoneName: String = __CKRecordZoneDefaultName

    public convenience init(zoneName: String = CKRecordZone.ID.defaultZoneName, ownerName: String = CKCurrentUserDefaultName) {
        self.init(__zoneName: zoneName, ownerName: ownerName)
    }
}

@nonobjc extension CKRecord.ID {
    public convenience init(recordName: String = UUID().uuidString, zoneID: CKRecordZone.ID = CKRecordZone.ID.default) {
        self.init(__recordName: recordName, zoneID: zoneID)
    }
}

public typealias CKRecord_Reference_Action = CKRecord.ReferenceAction

@nonobjc extension CKRecord.Reference {
    public typealias Action = CKRecord.ReferenceAction
}

@nonobjc extension CKRecord: @unchecked Sendable {}
@nonobjc extension CKAsset: @unchecked Sendable {}
@nonobjc extension CKQuery: @unchecked Sendable {}

@nonobjc extension CKRecord {
    public typealias RecordType = String
    public typealias FieldKey = String

    public enum SystemType: Sendable {
        public static let userRecord: CKRecord.RecordType = __CKRecordTypeUserRecord
        public static let share: CKRecord.RecordType = __CKRecordTypeShare
    }

    public enum SystemFieldKey: Sendable {
        public static var recordID: CKRecord.FieldKey { return __CKRecordRecordIDKey }
        public static var creatorUserRecordID: CKRecord.FieldKey { return __CKRecordCreatorUserRecordIDKey }
        public static var creationDate: CKRecord.FieldKey { return __CKRecordCreationDateKey }
        public static var lastModifiedUserRecordID: CKRecord.FieldKey { return __CKRecordLastModifiedUserRecordIDKey }
        public static var modificationDate: CKRecord.FieldKey { return __CKRecordModificationDateKey }
        public static let parent: CKRecord.FieldKey = __CKRecordParentKey
        public static let share: CKRecord.FieldKey = __CKRecordShareKey
    }

    public convenience init(recordType: CKRecord.RecordType, recordID: CKRecord.ID = CKRecord.ID()) {
        self.init(__recordType: recordType, recordID: recordID)
    }

    @available(swift, deprecated: 4.2, message: "Use init(recordType:recordID:) + CKRecord.ID(zoneID:) instead")
    public convenience init(recordType: CKRecord.RecordType, zoneID: CKRecordZone.ID) {
        self.init(__recordType: recordType, recordID: CKRecord.ID(zoneID: zoneID))
    }

    public var recordType: CKRecord.RecordType {
        return __recordType
    }

    public func object(forKey key: CKRecord.FieldKey) -> __CKRecordObjCValue? {
        return __object(forKey: key) as? __CKRecordObjCValue
    }

    public func setObject(_ object: __CKRecordObjCValue?, forKey key: CKRecord.FieldKey) {
        __setObject(object, forKey: key)
    }

    public subscript(key: CKRecord.FieldKey) -> __CKRecordObjCValue? {
        get { return object(forKey: key) }
        set { setObject(newValue, forKey: key) }
    }

    public func allKeys() -> [CKRecord.FieldKey] {
        return __allKeys()
    }

    public func changedKeys() -> [CKRecord.FieldKey] {
        return __changedKeys()
    }
}

public struct CKRecordKeyValueIterator: IteratorProtocol, @unchecked Sendable {
    private let record: CKRecord
    private var keys: IndexingIterator<[CKRecord.FieldKey]>

    fileprivate init(_ record: CKRecord) {
        self.record = record
        keys = record.allKeys().makeIterator()
    }

    public mutating func next() -> (CKRecord.FieldKey, CKRecordValueProtocol)? {
        while let key = keys.next() {
            if let value = record.object(forKey: key) as? CKRecordValueProtocol {
                return (key, value)
            }
        }
        return nil
    }
}

@nonobjc extension CKRecord: Sequence {
    public func makeIterator() -> CKRecordKeyValueIterator {
        return CKRecordKeyValueIterator(self)
    }
}

@nonobjc extension CKQuery {
    public convenience init(recordType: CKRecord.RecordType, predicate: NSPredicate) {
        self.init(__recordType: recordType, predicate: predicate)
    }

    public var recordType: CKRecord.RecordType {
        return __recordType
    }
}
