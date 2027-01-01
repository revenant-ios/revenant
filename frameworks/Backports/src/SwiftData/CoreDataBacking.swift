import Foundation
import CoreData

public final class CoreDataBacking<Model: PersistentModel>: BackingData, StorageHolding, @unchecked Sendable {
    let storage: ModelStorage

    public var persistentModelID: PersistentIdentifier? {
        get { storage.identifier }
        set {
            guard let object = storage.object else { return }
            try? storage.context?.context.obtainPermanentIDs(for: [object])
        }
    }

    public var metadata: Any { entityName }

    public var modelContext: ModelContext? { storage.context }

    public var isDeleted: Bool { storage.object?.isDeleted ?? false }

    public var hasChanges: Bool { storage.object?.hasChanges ?? false }

    public required init(for modelType: Model.Type) {
        storage = ModelStorage(modelType)
    }

    init(_ storage: ModelStorage) {
        self.storage = storage
    }

    public func _generateCurrentClassBackingData<CurrentClass>() -> any BackingData<CurrentClass>
    where CurrentClass: PersistentModel {
        CoreDataBacking<CurrentClass>(storage)
    }

    public func _superClassBackingData<SuperClass>(of givenType: any PersistentModel.Type) -> any BackingData<SuperClass>
    where SuperClass: PersistentModel {
        CoreDataBacking<SuperClass>(storage)
    }

    private func name(_ keyPath: AnyKeyPath) -> String { storage.table.persistedName(of: keyPath) }

    @_disfavoredOverload
    public func getValue<Value>(forKey keyPath: KeyPath<Model, Value>) -> Value where Value: Decodable {
        storage.value(name(keyPath), as: Value.self)
    }

    public func getValue<Value>(forKey keyPath: KeyPath<Model, Value>) -> Value where Value: PersistentModel {
        let name = name(keyPath)
        guard let model = storage.models(name).first as? Value else {
            preconditionFailure("\(entityName).\(name) has no model, and its type is not optional")
        }
        return model
    }

    public func getValue<Value>(forKey keyPath: KeyPath<Model, Value?>) -> Value? where Value: PersistentModel {
        storage.models(name(keyPath)).first as? Value
    }

    public func getValue<Value, OtherModel>(forKey keyPath: KeyPath<Model, Value>) -> Value
    where Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        related(name(keyPath))
    }

    public func getValue<Value, OtherModel>(forKey keyPath: KeyPath<Model, Value>) -> Value
    where Value: Decodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        related(name(keyPath))
    }

    public func getTransformableValue<Value>(forKey keyPath: KeyPath<Model, Value>) -> Value {
        storage.value(name(keyPath), as: Value.self)
    }

    @_disfavoredOverload
    public func setValue<Value>(forKey keyPath: KeyPath<Model, Value>, to newValue: Value) where Value: Encodable {
        storage.setValue(name(keyPath), to: newValue)
    }

    public func setValue<Value>(forKey keyPath: KeyPath<Model, Value>, to newValue: Value) where Value: PersistentModel {
        storage.relate(name(keyPath), to: [newValue])
    }

    public func setValue<Value>(forKey keyPath: KeyPath<Model, Value?>, to newValue: Value?) where Value: PersistentModel {
        storage.relate(name(keyPath), to: newValue.map { [$0] } ?? [])
    }

    public func setValue<Value, OtherModel>(forKey keyPath: KeyPath<Model, Value>, to newValue: Value)
    where Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        storage.relate(name(keyPath), to: models(in: newValue))
    }

    public func setValue<Value, OtherModel>(forKey keyPath: KeyPath<Model, Value>, to newValue: Value)
    where Value: Encodable, Value: RelationshipCollection, OtherModel == Value.PersistentElement {
        storage.relate(name(keyPath), to: models(in: newValue))
    }

    public func setTransformableValue<Value>(forKey keyPath: KeyPath<Model, Value>, to newValue: Value) {
        storage.setValue(name(keyPath), to: newValue)
    }

    private func related<Value: RelationshipCollection>(_ name: String) -> Value {
        if !storage.isSet(name), let nothing = (Value.self as? any OptionalValue.Type)?.nothing as? Value {
            return nothing
        }
        let models = storage.models(name).compactMap { $0 as? Value.PersistentElement }
        guard let collection = models as? Value else {
            preconditionFailure("\(entityName).\(name) is read as \(Value.self), which an Array cannot become")
        }
        return collection
    }

    private func models(in collection: Any) -> [any PersistentModel] {
        guard let models = flattened(collection) as? any Sequence else { return [] }
        return elements(of: models)
    }

    private func elements<Models: Sequence>(of models: Models) -> [any PersistentModel] {
        models.compactMap { $0 as? any PersistentModel }
    }
}
