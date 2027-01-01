import Foundation

final class PropertyTable: @unchecked Sendable {
    enum Role {
        case attribute(StoredAttribute)
        case one(any PersistentModel.Type)
        case many(any PersistentModel.Type)
    }

    struct Property {
        let name: String
        let keypath: AnyKeyPath
        let valueType: any Any.Type
        let role: Role

        var isOptional: Bool { valueType is any OptionalValue.Type }

        var destination: (any PersistentModel.Type)? {
            switch role {
            case .attribute: return nil
            case .one(let type), .many(let type): return type
            }
        }

        init?(_ entry: Schema.PropertyMetadata) {
            if entry.metadata is any IndexNaming || entry.metadata is any UniqueNaming { return nil }
            name = entry.name
            keypath = entry.keypath
            valueType = Swift.type(of: entry.keypath).valueType
            let type = unwrapped(valueType)
            if let model = type as? any PersistentModel.Type {
                role = .one(model)
            } else if let collection = type as? any RelationshipCollection.Type {
                role = .many(PropertyTable.element(of: collection))
            } else {
                let transformable = (entry.metadata as? Schema.Attribute)?.isTransformable ?? false
                role = .attribute(StoredAttribute(valueType, transformable: transformable))
            }
        }
    }

    private static let lock = NSRecursiveLock()
    private static var tables: [ObjectIdentifier: PropertyTable] = [:]

    static func of(_ type: any PersistentModel.Type) -> PropertyTable {
        lock.lock()
        defer { lock.unlock() }
        if let known = tables[ObjectIdentifier(type)] { return known }
        let made = PropertyTable(type)
        tables[ObjectIdentifier(type)] = made
        return made
    }

    private static func element<Collection: RelationshipCollection>(of type: Collection.Type) -> any PersistentModel.Type {
        Collection.PersistentElement.self
    }

    let type: any PersistentModel.Type
    let entityName: String
    let properties: [Property]
    private let byName: [String: Property]
    private let names: [AnyKeyPath: String]
    private var inverses: [String: String]?

    private init(_ type: any PersistentModel.Type) {
        self.type = type
        entityName = Schema.entityName(for: type)
        properties = type.schemaMetadata.compactMap { Property($0) }
        byName = Dictionary(properties.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        names = Dictionary(properties.map { ($0.keypath, $0.name) }, uniquingKeysWith: { _, last in last })
    }

    func name(of keyPath: AnyKeyPath) -> String? { names[keyPath] }

    func persistedName(of keyPath: AnyKeyPath) -> String {
        guard let name = names[keyPath] else {
            preconditionFailure("\(keyPath) is not a persisted property of \(entityName)")
        }
        return name
    }

    subscript(name: String) -> Property? { byName[name] }

    func inverse(of name: String) -> String? {
        PropertyTable.lock.lock()
        defer { PropertyTable.lock.unlock() }
        if let inverses { return inverses[name] }
        var made = [String: String]()
        for relationship in Schema([type]).entitiesByName[entityName]?.relationships ?? [] {
            made[relationship.name] = relationship.inverseName
        }
        inverses = made
        return made[name]
    }
}
