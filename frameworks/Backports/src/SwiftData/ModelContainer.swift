import Foundation
import CoreData

public final class ModelContainer: Equatable, @unchecked Sendable {
    public let schema: Schema
    public let migrationPlan: (any SchemaMigrationPlan.Type)?
    public var configurations: Set<ModelConfiguration>

    public let store: DefaultStore

    private let lock = NSLock()
    private var main: ModelContext?

    @MainActor public var mainContext: ModelContext {
        lock.lock()
        defer { lock.unlock() }
        if let main { return main }
        let made = ModelContext(self, onMainQueue: true)
        main = made
        return made
    }

    var allowsSave: Bool { configurations.allSatisfy { $0.allowsSave } }

    func merge(_ saved: ModelContext, inserted: Set<NSManagedObject>, updated: Set<NSManagedObject>,
               deleted: Set<NSManagedObject>) {
        lock.lock()
        let main = main
        lock.unlock()
        guard let main, main !== saved else { return }
        let changes = Notification(name: .NSManagedObjectContextDidSave, object: saved.context,
                                   userInfo: [NSInsertedObjectsKey: inserted, NSUpdatedObjectsKey: updated,
                                              NSDeletedObjectsKey: deleted])
        main.context.perform { main.context.mergeChanges(fromContextDidSave: changes) }
    }

    public convenience init(for givenSchema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                            configurations: ModelConfiguration...) throws {
        try self.init(for: givenSchema, migrationPlan: migrationPlan, configurations: configurations)
    }

    public convenience init(for forTypes: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                            configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(forTypes), migrationPlan: migrationPlan, configurations: configurations)
    }

    public init(for givenSchema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                configurations: [ModelConfiguration]) throws {
        let configs = configurations.isEmpty ? [ModelConfiguration(schema: givenSchema)] : configurations
        var seen = Set<String>()
        for configuration in configs where !configuration.isStoredInMemoryOnly {
            guard seen.insert(configuration.url.path).inserted else { throw SwiftDataError.duplicateConfiguration }
        }
        for configuration in configs {
            try configuration.validate()
            for entity in configuration.schema?.entities ?? [] where givenSchema.entitiesByName[entity.name] == nil {
                throw SwiftDataError.configurationSchemaNotFoundInContainerSchema
            }
        }
        self.schema = givenSchema
        self.migrationPlan = migrationPlan
        self.configurations = Set(configs)
        self.store = try DefaultStore(configs, migrationPlan: migrationPlan, schema: givenSchema)
    }

    public convenience init(for forTypes: any PersistentModel.Type..., configurations: any DataStoreConfiguration...) throws {
        try self.init(for: Schema(forTypes), configurations: configurations)
    }

    public convenience init(for givenSchema: Schema, configurations: [any DataStoreConfiguration]) throws {
        let known = configurations.compactMap { $0 as? ModelConfiguration }
        guard known.count == configurations.count else { throw DataStoreError.unsupportedFeature }
        try self.init(for: givenSchema, migrationPlan: nil, configurations: known)
    }

    internal init(_ store: DefaultStore, schema: Schema) {
        self.schema = schema
        self.migrationPlan = nil
        self.configurations = [store.configuration]
        self.store = store
    }

    public static func == (lhs: ModelContainer, rhs: ModelContainer) -> Bool { lhs === rhs }

    public func deleteAllData() {
        do {
            try erase()
        } catch {
            NSLog("%@", "SwiftData: the data of a container was not deleted: \(error)")
        }
    }

    public func erase() throws {
        try store.erase()
    }
}
