import Foundation
import CoreData
import ObjectiveC

protocol StorageHolding {
    var storage: ModelStorage { get }
}

extension PersistentModel {
    var storage: ModelStorage? { (persistentBackingData as? any StorageHolding)?.storage }

    static func make(_ storage: ModelStorage) -> Self {
        let made = Self(backingData: CoreDataBacking<Self>(storage))
        storage.model = made
        return made
    }
}

private final class ModelReference {
    weak var model: (any PersistentModel)?

    init(_ model: any PersistentModel) { self.model = model }
}

private let modelReferenceKey = UnsafeMutableRawPointer.allocate(byteCount: 1, alignment: 1)

extension NSManagedObject {
    var liveModel: (any PersistentModel)? {
        get { (objc_getAssociatedObject(self, modelReferenceKey) as? ModelReference)?.model }
        set {
            objc_setAssociatedObject(self, modelReferenceKey, newValue.map { ModelReference($0) },
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
    }

    func related(_ name: String) -> [NSManagedObject] {
        switch value(forKey: name) {
        case let one as NSManagedObject: return [one]
        case let many as NSSet: return many.allObjects.compactMap { $0 as? NSManagedObject }
        default: return []
        }
    }

    func relate(_ name: String, to objects: [NSManagedObject]) {
        guard let relationship = entity.relationshipsByName[name] else { return }
        setValue(relationship.isToMany ? NSSet(array: objects) : objects.first, forKey: name)
    }
}

final class ModelStorage: @unchecked Sendable {
    let table: PropertyTable
    private(set) var object: NSManagedObject?
    private(set) var context: ModelContext?
    weak var model: (any PersistentModel)?

    private var values: [String: Any] = [:]
    private var related: [String: [any PersistentModel]] = [:]
    private var hasDefaults = false
    private lazy var detachedIdentifier = PersistentIdentifier(
        uri: URL(string: "x-swiftdata://detached/\(UUID().uuidString)")!, entityName: table.entityName)

    init(_ type: any PersistentModel.Type) {
        table = PropertyTable.of(type)
    }

    init(_ type: any PersistentModel.Type, object: NSManagedObject, context: ModelContext) {
        table = PropertyTable.of(type)
        self.object = object
        self.context = context
    }

    var identifier: PersistentIdentifier {
        object.map { PersistentIdentifier($0.objectID, entityName: table.entityName) } ?? detachedIdentifier
    }

    private func fillDefaults() {
        guard !hasDefaults else { return }
        hasDefaults = true
        for entry in table.type.schemaMetadata where values[entry.name] == nil {
            guard let value = entry.defaultValue, let property = table[entry.name],
                  case .attribute(let attribute) = property.role else { continue }
            values[entry.name] = attribute.store(value, as: property.valueType)
        }
    }

    func stored(_ name: String) -> Any? {
        if let object { return object.value(forKey: name) }
        fillDefaults()
        let value = values[name]
        return value is NSNull ? nil : value
    }

    func store(_ name: String, _ value: Any?) {
        if let object {
            object.setValue(value, forKey: name)
            context?.noteChange()
        } else {
            values[name] = value ?? NSNull()
        }
    }

    func value<Value>(_ name: String, as type: Value.Type) -> Value {
        guard let property = table[name], case .attribute(let attribute) = property.role else {
            preconditionFailure("\(table.entityName).\(name) is a relationship and was read as \(Value.self)")
        }
        guard let stored = stored(name) else {
            if let nothing = (Value.self as? any OptionalValue.Type)?.nothing as? Value { return nothing }
            preconditionFailure("\(table.entityName).\(name) has no value, and \(Value.self) is not optional")
        }
        guard let value = attribute.load(stored, as: Value.self) else {
            preconditionFailure("the stored value of \(table.entityName).\(name) cannot be read as \(Value.self)")
        }
        return value
    }

    func setValue<Value>(_ name: String, to value: Value) {
        guard let property = table[name], case .attribute(let attribute) = property.role else {
            preconditionFailure("\(table.entityName).\(name) is a relationship and was set to \(Value.self)")
        }
        let stored = attribute.store(value, as: property.valueType)
        if stored == nil, flattened(value) != nil {
            preconditionFailure("\(Value.self) cannot be stored in \(table.entityName).\(name)")
        }
        store(name, stored)
    }

    func models(_ name: String) -> [any PersistentModel] {
        if let object, let context { return object.related(name).map { context.model(forObject: $0) } }
        return related[name] ?? []
    }

    func isSet(_ name: String) -> Bool { object != nil || related[name] != nil }

    func relate(_ name: String, to models: [any PersistentModel]) {
        if let object, let context {
            object.relate(name, to: models.map { context.attach($0) })
            context.noteChange()
            return
        }
        let before = related[name] ?? []
        related[name] = models
        guard let model else { return }
        if let context = models.lazy.compactMap({ $0.storage?.context }).first {
            context.attach(model)
            return
        }
        guard let inverse = table.inverse(of: name) else { return }
        for one in before where !models.contains(where: { $0 === one }) { one.storage?.unlink(inverse, from: model) }
        for one in models { one.storage?.link(inverse, to: model, as: name) }
    }

    private func link(_ name: String, to other: any PersistentModel, as inverse: String) {
        guard case .one = table[name]?.role else {
            if !(related[name] ?? []).contains(where: { $0 === other }) { related[name, default: []].append(other) }
            return
        }
        if let model, let before = related[name]?.first, before !== other {
            before.storage?.unlink(inverse, from: model)
        }
        related[name] = [other]
    }

    private func unlink(_ name: String, from other: any PersistentModel) {
        related[name]?.removeAll { $0 === other }
    }

    func attach(_ object: NSManagedObject, in context: ModelContext) {
        fillDefaults()
        let (values, related) = (self.values, self.related)
        self.object = object
        self.context = context
        self.values = [:]
        self.related = [:]
        for (name, value) in values { object.setValue(value is NSNull ? nil : value, forKey: name) }
        for (name, models) in related { object.relate(name, to: models.map { context.attach($0) }) }
    }

    func move(to object: NSManagedObject) {
        self.object = object
    }

    func detaching(keepingRelationships: Bool) -> () -> Void {
        var values = [String: Any]()
        var related = [String: [any PersistentModel]]()
        for property in table.properties {
            if case .attribute = property.role {
                values[property.name] = stored(property.name) ?? NSNull()
            } else if keepingRelationships {
                related[property.name] = models(property.name)
            }
        }
        return { [self] in
            self.values = values
            self.related = related
            hasDefaults = true
            object = nil
            context = nil
        }
    }
}
