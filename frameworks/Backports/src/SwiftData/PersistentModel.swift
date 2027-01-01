import Foundation
import CoreData
@_exported import Observation

public protocol PersistentModel: AnyObject, Observable, Hashable, Identifiable, SendableMetatype {
    init(backingData: any BackingData<Self>)
    var persistentBackingData: any BackingData<Self> { get set }
    static var schemaMetadata: [Schema.PropertyMetadata] { get }
    associatedtype Root: PersistentModel = Self
}

extension PersistentModel {
    public static func createBackingData<P>() -> some BackingData<P> where P: PersistentModel {
        CoreDataBacking<P>(for: P.self)
    }

    public var persistentModelID: PersistentIdentifier {
        guard let identifier = persistentBackingData.persistentModelID else {
            preconditionFailure("the backing data of \(Self.self) has no identifier")
        }
        return identifier
    }

    public var id: PersistentIdentifier { persistentModelID }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs === rhs || lhs.persistentModelID == rhs.persistentModelID
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(persistentModelID)
    }

    public var modelContext: ModelContext? { persistentBackingData.modelContext }

    public var isDeleted: Bool { persistentBackingData.isDeleted }

    public var hasChanges: Bool { persistentBackingData.hasChanges }

    @_disfavoredOverload
    public func getValue<Value>(forKey keyPath: KeyPath<Self, Value>) -> Value where Value: Decodable {
        persistentBackingData.getValue(forKey: keyPath)
    }

    public func getValue<Value>(forKey keyPath: KeyPath<Self, Value>) -> Value where Value: PersistentModel {
        persistentBackingData.getValue(forKey: keyPath)
    }

    public func getValue<Value>(forKey keyPath: KeyPath<Self, Value?>) -> Value? where Value: PersistentModel {
        persistentBackingData.getValue(forKey: keyPath)
    }

    public func getValue<Value, OtherModel>(forKey keyPath: KeyPath<Self, Value>) -> Value
    where Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        persistentBackingData.getValue(forKey: keyPath)
    }

    public func getValue<Value, OtherModel>(forKey keyPath: KeyPath<Self, Value>) -> Value
    where Value: Decodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        persistentBackingData.getValue(forKey: keyPath)
    }

    public func getTransformableValue<Value>(forKey keyPath: KeyPath<Self, Value>) -> Value {
        persistentBackingData.getTransformableValue(forKey: keyPath)
    }

    @_disfavoredOverload
    public func setValue<Value>(forKey keyPath: KeyPath<Self, Value>, to newValue: Value) where Value: Encodable {
        persistentBackingData.setValue(forKey: keyPath, to: newValue)
    }

    public func setValue<Value>(forKey keyPath: KeyPath<Self, Value>, to newValue: Value) where Value: PersistentModel {
        storage?.model = self
        persistentBackingData.setValue(forKey: keyPath, to: newValue)
    }

    public func setValue<Value>(forKey keyPath: KeyPath<Self, Value?>, to newValue: Value?) where Value: PersistentModel {
        storage?.model = self
        persistentBackingData.setValue(forKey: keyPath, to: newValue)
    }

    public func setValue<Value, OtherModel>(forKey keyPath: KeyPath<Self, Value>, to newValue: Value)
    where Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        storage?.model = self
        persistentBackingData.setValue(forKey: keyPath, to: newValue)
    }

    public func setValue<Value, OtherModel>(forKey keyPath: KeyPath<Self, Value>, to newValue: Value)
    where Value: Encodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        storage?.model = self
        persistentBackingData.setValue(forKey: keyPath, to: newValue)
    }

    public func setTransformableValue<Value>(forKey keyPath: KeyPath<Self, Value>, to newValue: Value) {
        persistentBackingData.setTransformableValue(forKey: keyPath, to: newValue)
    }
}

public protocol RelationshipCollection {
    associatedtype PersistentElement: PersistentModel
}

extension Array: RelationshipCollection where Element: PersistentModel {
    public typealias PersistentElement = Element
}

extension Optional: RelationshipCollection where Wrapped: Sequence, Wrapped.Element: PersistentModel {
    public typealias PersistentElement = Wrapped.Element
}

public protocol BackingData<Model> {
    associatedtype Model: PersistentModel
    init(for modelType: Model.Type)
    var persistentModelID: PersistentIdentifier? { get set }
    var metadata: Any { get }

    @_disfavoredOverload func getValue<Value>(forKey: KeyPath<Model, Value>) -> Value where Value: Decodable
    func getValue<Value>(forKey: KeyPath<Model, Value>) -> Value where Value: PersistentModel
    func getValue<Value>(forKey: KeyPath<Model, Value?>) -> Value? where Value: PersistentModel
    func getValue<Value, OtherModel>(forKey: KeyPath<Model, Value>) -> Value
        where Value: RelationshipCollection, OtherModel == Value.PersistentElement
    func getValue<Value, OtherModel>(forKey: KeyPath<Model, Value>) -> Value
        where Value: Decodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement
    func getTransformableValue<Value>(forKey: KeyPath<Model, Value>) -> Value
    @_disfavoredOverload func setValue<Value>(forKey: KeyPath<Model, Value>, to newValue: Value) where Value: Encodable
    func setValue<Value>(forKey: KeyPath<Model, Value>, to newValue: Value) where Value: PersistentModel
    func setValue<Value>(forKey: KeyPath<Model, Value?>, to newValue: Value?) where Value: PersistentModel
    func setValue<Value, OtherModel>(forKey: KeyPath<Model, Value>, to newValue: Value)
        where Value: RelationshipCollection, OtherModel == Value.PersistentElement
    func setValue<Value, OtherModel>(forKey: KeyPath<Model, Value>, to newValue: Value)
        where Value: Encodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement
    func setTransformableValue<Value>(forKey: KeyPath<Model, Value>, to newValue: Value)

}

extension BackingData {
    public func _generateCurrentClassBackingData<CurrentClass>() -> any BackingData<CurrentClass>
    where CurrentClass: PersistentModel {
        guard let storage = (self as? any StorageHolding)?.storage else {
            preconditionFailure("\(type(of: self)) is backing data that SwiftData did not make")
        }
        return CoreDataBacking<CurrentClass>(storage)
    }

    public func _superClassBackingData<SuperClass>(of givenType: any PersistentModel.Type) -> any BackingData<SuperClass>
    where SuperClass: PersistentModel {
        guard let storage = (self as? any StorageHolding)?.storage else {
            preconditionFailure("\(type(of: self)) is backing data that SwiftData did not make")
        }
        return CoreDataBacking<SuperClass>(storage)
    }

    public var entityName: String { Schema.entityName(for: Model.self) }

    public var modelContext: ModelContext? { (self as? any StorageHolding)?.storage.context }
    public var isDeleted: Bool { (self as? any StorageHolding)?.storage.object?.isDeleted ?? false }
    public var hasChanges: Bool { (self as? any StorageHolding)?.storage.object?.hasChanges ?? false }
}
