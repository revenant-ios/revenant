import Foundation
import Observation

public typealias DataStoreSnapshotValue = Codable & Sendable

public protocol DataStoreConfiguration: Hashable {
    associatedtype Store: DataStore where Self == Self.Store.Configuration
    var name: String { get }
    var schema: Schema? { get set }
    func validate() throws
}

public protocol DataStore: AnyObject {
    associatedtype Configuration: DataStoreConfiguration where Self == Self.Configuration.Store
    associatedtype Snapshot: DataStoreSnapshot

    var identifier: String { get }
    var schema: Schema { get }
    var configuration: Self.Configuration { get }

    init(_ configuration: Self.Configuration, migrationPlan: (any SchemaMigrationPlan.Type)?) throws

    func erase() throws
    func fetch<T>(_ request: DataStoreFetchRequest<T>) throws -> DataStoreFetchResult<T, Self.Snapshot>
    where T: PersistentModel
    func save(_ request: DataStoreSaveChangesRequest<Self.Snapshot>) throws
        -> DataStoreSaveChangesResult<Self.Snapshot>
    func fetchCount<T>(_ request: DataStoreFetchRequest<T>) throws -> Int where T: PersistentModel
    func fetchIdentifiers<T>(_ request: DataStoreFetchRequest<T>) throws -> [PersistentIdentifier]
    where T: PersistentModel
    func initializeState(for editingState: EditingState)
    func invalidateState(for editingState: EditingState)
    func cachedSnapshots(for persistentIdentifiers: [PersistentIdentifier],
                         editingState: EditingState) throws -> [PersistentIdentifier: Self.Snapshot]
}

extension DataStore {
    public func fetchCount<T>(_ request: DataStoreFetchRequest<T>) throws -> Int where T: PersistentModel {
        try fetch(request).fetchedSnapshots.count
    }

    public func fetchIdentifiers<T>(_ request: DataStoreFetchRequest<T>) throws -> [PersistentIdentifier]
    where T: PersistentModel {
        try fetch(request).fetchedSnapshots.map { $0.persistentIdentifier }
    }

    public func erase() throws {}

    public func initializeState(for editingState: EditingState) {}

    public func invalidateState(for editingState: EditingState) {}

    public func cachedSnapshots(for persistentIdentifiers: [PersistentIdentifier],
                                editingState: EditingState) throws -> [PersistentIdentifier: Self.Snapshot] {
        [:]
    }
}

public protocol DataStoreBatching: DataStore {
    func delete<T>(_ request: DataStoreBatchDeleteRequest<T>) throws where T: PersistentModel
}

public protocol DataStoreSnapshot: Decodable, Encodable, Sendable {
    var persistentIdentifier: PersistentIdentifier { get }
    init(from backingData: any BackingData, relatedBackingDatas: inout [PersistentIdentifier: any BackingData])
    func copy(persistentIdentifier: PersistentIdentifier,
              remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]?) -> Self
}

extension DataStoreSnapshot {
    public func copy(persistentIdentifier: PersistentIdentifier,
                     remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]? = [:]) -> Self {
        copy(persistentIdentifier: persistentIdentifier, remappedIdentifiers: remappedIdentifiers ?? [:])
    }
}

public struct EditingState: Identifiable, Sendable {
    public typealias ID = UUID

    public let id: UUID
    public var author: String?

    public init(id: UUID = UUID(), author: String? = nil) {
        self.id = id
        self.author = author
    }
}

public struct DataStoreFetchRequest<T>: Sendable where T: PersistentModel {
    public let editingState: EditingState
    public let descriptor: FetchDescriptor<T>

    public init(editingState: EditingState, descriptor: FetchDescriptor<T>) {
        self.editingState = editingState
        self.descriptor = descriptor
    }
}

public struct DataStoreFetchResult<ModelType, SnapshotType>: Sendable
where ModelType: PersistentModel, SnapshotType: DataStoreSnapshot {
    public let descriptor: FetchDescriptor<ModelType>
    public let fetchedSnapshots: [SnapshotType]
    public let relatedSnapshots: [PersistentIdentifier: SnapshotType]

    public init(descriptor: FetchDescriptor<ModelType>, fetchedSnapshots: [SnapshotType],
                relatedSnapshots: [PersistentIdentifier: SnapshotType] = [:]) {
        self.descriptor = descriptor
        self.fetchedSnapshots = fetchedSnapshots
        self.relatedSnapshots = relatedSnapshots
    }
}

public struct DataStoreSaveChangesRequest<SnapshotType>: Sendable where SnapshotType: DataStoreSnapshot {
    public let inserted: [SnapshotType]
    public let updated: [SnapshotType]
    public let deleted: [SnapshotType]
    public let editingState: EditingState

    public init(inserted: [SnapshotType] = [], updated: [SnapshotType] = [], deleted: [SnapshotType] = [],
                editingState: EditingState = EditingState()) {
        self.inserted = inserted
        self.updated = updated
        self.deleted = deleted
        self.editingState = editingState
    }
}

public final class DataStoreSaveChangesResult<T>: Sendable where T: DataStoreSnapshot {
    public let remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]
    public let storeIdentifier: String
    public let snapshotsToReregister: [PersistentIdentifier: T]

    public init(for storeIdentifier: String, remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier] = [:],
                snapshotsToReregister: [PersistentIdentifier: T] = [:]) {
        self.remappedIdentifiers = remappedIdentifiers
        self.storeIdentifier = storeIdentifier
        self.snapshotsToReregister = snapshotsToReregister
    }
}

public struct DataStoreBatchDeleteRequest<T>: Sendable where T: PersistentModel {
    public let editingState: EditingState
    public var includeSubclasses: Bool
    public var predicate: Predicate<T>?

    public init(predicate: Predicate<T>? = nil, editingState: EditingState = EditingState(),
                includeSubclasses: Bool = true) {
        self.predicate = predicate
        self.editingState = editingState
        self.includeSubclasses = includeSubclasses
    }
}

enum SnapshotValue: Codable, Hashable, Sendable {
    case none
    case string(String)
    case integer(Int64)
    case real(Double)
    case bool(Bool)
    case date(Date)
    case data(Data)
    case decimal(Decimal)
    case models([PersistentIdentifier])

    init(_ stored: Any?, as attribute: StoredAttribute) {
        switch (attribute, stored) {
        case (_, nil): self = .none
        case (.integer, let number as NSNumber): self = .integer(number.int64Value)
        case (.real, let number as NSNumber): self = .real(number.doubleValue)
        case (.bool, let number as NSNumber): self = .bool(number.boolValue)
        case (.decimal, let number as NSDecimalNumber): self = .decimal(number.decimalValue)
        case (_, let string as String): self = .string(string)
        case (_, let date as Date): self = .date(date)
        case (_, let data as Data): self = .data(data)
        default: preconditionFailure("a transformable value cannot be put into a DefaultSnapshot")
        }
    }

    var stored: Any? {
        switch self {
        case .none, .models: return nil
        case .string(let value): return value as NSString
        case .integer(let value): return NSNumber(value: value)
        case .real(let value): return NSNumber(value: value)
        case .bool(let value): return NSNumber(value: value)
        case .date(let value): return value as NSDate
        case .data(let value): return value as NSData
        case .decimal(let value): return NSDecimalNumber(decimal: value)
        }
    }
}

public struct DefaultSnapshot: DataStoreSnapshot {
    public let persistentIdentifier: PersistentIdentifier
    let values: [String: SnapshotValue]

    init(persistentIdentifier: PersistentIdentifier, values: [String: SnapshotValue]) {
        self.persistentIdentifier = persistentIdentifier
        self.values = values
    }

    public init(from backingData: any BackingData, relatedBackingDatas: inout [PersistentIdentifier: any BackingData]) {
        guard let storage = (backingData as? any StorageHolding)?.storage else {
            preconditionFailure("\(type(of: backingData)) is backing data that SwiftData did not make")
        }
        var values = [String: SnapshotValue]()
        for property in storage.table.properties {
            if case .attribute(let attribute) = property.role {
                values[property.name] = SnapshotValue(storage.stored(property.name), as: attribute)
            } else {
                values[property.name] = .models(storage.models(property.name).map { $0.persistentModelID })
            }
        }
        self.init(persistentIdentifier: storage.identifier, values: values)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: DataStoreSnapshotCodingKey.self)
        self.persistentIdentifier = try container.decode(PersistentIdentifier.self, forKey: .persistentIdentifier)
        var values = [String: SnapshotValue]()
        for key in container.allKeys {
            if case .modeledProperty(let name) = key {
                values[name] = try container.decode(SnapshotValue.self, forKey: key)
            }
        }
        self.values = values
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: DataStoreSnapshotCodingKey.self)
        try container.encode(persistentIdentifier, forKey: .persistentIdentifier)
        for (name, value) in values {
            try container.encode(value, forKey: .modeledProperty(name))
        }
    }

    public func copy(persistentIdentifier: PersistentIdentifier,
                     remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]? = [:]) -> DefaultSnapshot {
        let values = values.mapValues { value -> SnapshotValue in
            guard case .models(let identifiers) = value else { return value }
            return .models(identifiers.map { remappedIdentifiers?[$0] ?? $0 })
        }
        return DefaultSnapshot(persistentIdentifier: persistentIdentifier, values: values)
    }
}
