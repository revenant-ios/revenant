import Foundation
import CoreData

public final class DefaultStore: DataStore, DataStoreBatching, @unchecked Sendable {
    public typealias Configuration = ModelConfiguration
    public typealias Snapshot = DefaultSnapshot
    public typealias HistoryType = DefaultHistoryTransaction
    public typealias TokenType = DefaultHistoryToken

    public let name: String
    public let schema: Schema
    public let configuration: ModelConfiguration
    public let coordinator: NSPersistentStoreCoordinator
    public let container: NSPersistentContainer
    private let cacheLock = NSLock()
    private var editingCaches = [EditingState.ID: [PersistentIdentifier: DefaultSnapshot]]()

    public var identifier: String { name }

    public convenience init(_ configuration: ModelConfiguration,
                            migrationPlan: (any SchemaMigrationPlan.Type)? = nil) throws {
        try self.init([configuration], migrationPlan: migrationPlan, schema: configuration.schema ?? Schema())
    }

    init(_ configurations: [ModelConfiguration], migrationPlan: (any SchemaMigrationPlan.Type)?,
         schema: Schema) throws {
        let configuration = configurations[0]
        self.configuration = configuration
        self.schema = schema
        self.name = configuration.name
        let model = try DefaultStore.model(from: schema)
        if configurations.count > 1 {
            for configuration in configurations {
                let names = configuration.schema.map { Set($0.entities.map { $0.name }) }
                model.setEntities(model.entities.filter { names?.contains($0.name ?? "") ?? true },
                                  forConfigurationName: configuration.name)
            }
        }
        if configuration.cloudKitContainerIdentifier != nil {
            self.container = NSPersistentCloudKitContainer(name: configuration.name, managedObjectModel: model)
        } else {
            self.container = NSPersistentContainer(name: configuration.name, managedObjectModel: model)
        }
        self.coordinator = container.persistentStoreCoordinator
        container.persistentStoreDescriptions = configurations.map { configuration in
            let description = NSPersistentStoreDescription(url: configuration.url)
            description.type = configuration.isStoredInMemoryOnly ? NSInMemoryStoreType : NSSQLiteStoreType
            description.configuration = configurations.count > 1 ? configuration.name : nil
            description.isReadOnly = !configuration.allowsSave && !configuration.isStoredInMemoryOnly
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            return description
        }
        if let migrationPlan {
            for configuration in configurations where !configuration.isStoredInMemoryOnly && configuration.allowsSave {
                try DefaultStore.migrate(configuration, to: model, by: migrationPlan)
            }
        }
        try load()
    }

    private func load() throws {
        var failure: (any Error)?
        container.loadPersistentStores { _, error in failure = failure ?? error }
        guard let failure else { return }
        NSLog("%@", "SwiftData: a store was not opened: \(failure)")
        throw SwiftDataError.loadIssueModelContainer
    }

    static func model(from schema: Schema) throws -> NSManagedObjectModel {
        var descriptions = [String: NSEntityDescription]()
        for entity in schema.entities {
            guard !entity.attributes.isEmpty || !entity.relationships.isEmpty else {
                throw SwiftDataError.modelValidationFailure
            }
            let description = NSEntityDescription()
            description.name = entity.name
            description.managedObjectClassName = NSStringFromClass(NSManagedObject.self)
            let attributes = entity.storedProperties.compactMap { ($0 as? Schema.Attribute).map(DefaultStore.attribute) }
            let relationships = entity.storedProperties.compactMap {
                ($0 as? Schema.Relationship).map(DefaultStore.relationship)
            }
            description.properties = attributes + relationships
            descriptions[entity.name] = description
        }
        for entity in schema.entities {
            guard let description = descriptions[entity.name] else { continue }
            for relationship in entity.relationships {
                guard let destination = descriptions[relationship.destination],
                      let made = description.relationshipsByName[relationship.name] else {
                    throw SwiftDataError.modelValidationFailure
                }
                made.destinationEntity = destination
                made.inverseRelationship = relationship.inverseName.flatMap { destination.relationshipsByName[$0] }
            }
            let indexed = entity.indices.map { Array($0.dropFirst()) } + entity.uniquenessConstraints
            for names in indexed where names.count == 1 { description.attributesByName[names[0]]?.isIndexed = true }
            description.compoundIndexes = Array(Set(indexed.filter { $0.count > 1 }))
        }
        let model = NSManagedObjectModel()
        model.entities = schema.entities.compactMap { descriptions[$0.name] }
        return model
    }

    private static func attribute(from attribute: Schema.Attribute) -> NSAttributeDescription {
        let isTransformable = attribute.isTransformable && !(attribute is Schema.CompositeAttribute)
        let stored = StoredAttribute(attribute.valueType, transformable: isTransformable)
        let description = NSAttributeDescription()
        description.name = attribute.name
        description.attributeType = stored.coreDataType
        description.isOptional = attribute.isOptional
        description.defaultValue = attribute.defaultValue.flatMap { stored.store($0, as: attribute.valueType) }
        description.allowsExternalBinaryDataStorage = attribute.options.contains(.externalStorage)
        if isTransformable { description.valueTransformerName = attribute.transformerName }
        mark(description, originalName: attribute.originalName, hashModifier: attribute.hashModifier)
        return description
    }

    private static func relationship(from relationship: Schema.Relationship) -> NSRelationshipDescription {
        let description = NSRelationshipDescription()
        description.name = relationship.name
        description.deleteRule = deleteRule(of: relationship.deleteRule)
        if relationship.isToOneRelationship {
            description.maxCount = 1
            description.isOptional = relationship.isOptional
        } else {
            description.minCount = relationship.minimumModelCount ?? 0
            description.maxCount = relationship.maximumModelCount ?? 0
            description.isOptional = description.minCount == 0
        }
        mark(description, originalName: relationship.originalName, hashModifier: relationship.hashModifier)
        return description
    }

    private static func mark(_ description: NSPropertyDescription, originalName: String, hashModifier: String?) {
        if originalName != description.name { description.renamingIdentifier = originalName }
        description.versionHashModifier = hashModifier
    }

    static func deleteRule(of rule: Schema.Relationship.DeleteRule) -> NSDeleteRule {
        switch rule {
        case .noAction: return .noActionDeleteRule
        case .nullify: return .nullifyDeleteRule
        case .cascade: return .cascadeDeleteRule
        case .deny: return .denyDeleteRule
        }
    }

    private static func migrate(_ configuration: ModelConfiguration, to model: NSManagedObjectModel,
                                by plan: any SchemaMigrationPlan.Type) throws {
        guard FileManager.default.fileExists(atPath: configuration.url.path) else { return }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType,
                                                                                   at: configuration.url)
        func holds(_ model: NSManagedObjectModel) -> Bool {
            model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata)
        }
        if holds(model) { return }
        var isReached = false
        for stage in plan.stages {
            let (from, to): (any VersionedSchema.Type, any VersionedSchema.Type)
            var steps: (before: ((ModelContext) throws -> Void)?, after: ((ModelContext) throws -> Void)?)
            switch stage {
            case .lightweight(let fromVersion, let toVersion):
                (from, to) = (fromVersion, toVersion)
            case .custom(let fromVersion, let toVersion, let willMigrate, let didMigrate):
                (from, to) = (fromVersion, toVersion)
                steps = (willMigrate, didMigrate)
            }
            let source = Schema(versionedSchema: from)
            if !isReached {
                guard holds(try DefaultStore.model(from: source)) else { continue }
                isReached = true
            }
            if let before = steps.before { try run(before, configuration, source) }
            try run(steps.after ?? { _ in }, configuration, Schema(versionedSchema: to))
        }
        guard isReached else { throw SwiftDataError.unknownSchema }
    }

    private static func run(_ step: (ModelContext) throws -> Void, _ configuration: ModelConfiguration,
                            _ schema: Schema) throws {
        var configuration = configuration
        configuration.schema = schema
        let store = try DefaultStore([configuration], migrationPlan: nil, schema: schema)
        let context = ModelContext(ModelContainer(store, schema: schema))
        context.autosaveEnabled = false
        try step(context)
        try context.save()
        for opened in store.coordinator.persistentStores { try store.coordinator.remove(opened) }
    }

    func entityDescription(for name: String) -> NSEntityDescription {
        guard let description = coordinator.managedObjectModel.entitiesByName[name] else {
            preconditionFailure("\(name) is not a model of this container's schema")
        }
        return description
    }

    public func modelType(for entityName: String) -> (any PersistentModel.Type)? {
        schema.entitiesByName[entityName]?.modelType
    }

    public func erase() throws {
        for store in coordinator.persistentStores {
            try coordinator.remove(store)
            guard store.type != NSInMemoryStoreType, let url = store.url else { continue }
            for suffix in ["", "-wal", "-shm", "-journal"] where FileManager.default.fileExists(atPath: url.path + suffix) {
                try FileManager.default.removeItem(atPath: url.path + suffix)
            }
        }
        try load()
    }

    private func context(_ state: EditingState) -> ModelContext {
        let context = ModelContext(ModelContainer(self, schema: schema), onMainQueue: false)
        context.author = state.author
        return context
    }

    public func fetch<T>(_ request: DataStoreFetchRequest<T>) throws -> DataStoreFetchResult<T, DefaultSnapshot>
    where T: PersistentModel {
        let snapshots = try context(request.editingState).fetch(request.descriptor).map { model in
            var related = [PersistentIdentifier: any BackingData]()
            return DefaultSnapshot(from: model.persistentBackingData, relatedBackingDatas: &related)
        }
        cache(snapshots, for: request.editingState)
        return DataStoreFetchResult(descriptor: request.descriptor, fetchedSnapshots: snapshots)
    }

    public func fetchCount<T>(_ request: DataStoreFetchRequest<T>) throws -> Int where T: PersistentModel {
        try context(request.editingState).fetchCount(request.descriptor)
    }

    public func initializeState(for editingState: EditingState) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        editingCaches[editingState.id] = [:]
    }

    public func invalidateState(for editingState: EditingState) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        editingCaches[editingState.id] = nil
    }

    public func cachedSnapshots(for persistentIdentifiers: [PersistentIdentifier],
                                editingState: EditingState) throws -> [PersistentIdentifier: DefaultSnapshot] {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        let cache = editingCaches[editingState.id] ?? [:]
        var found = [PersistentIdentifier: DefaultSnapshot]()
        for identifier in persistentIdentifiers {
            if let snapshot = cache[identifier] { found[identifier] = snapshot }
        }
        return found
    }

    private func cache(_ snapshots: [DefaultSnapshot], removing identifiers: [PersistentIdentifier] = [],
                        for editingState: EditingState) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard editingCaches[editingState.id] != nil else { return }
        for snapshot in snapshots { editingCaches[editingState.id]?[snapshot.persistentIdentifier] = snapshot }
        for identifier in identifiers { editingCaches[editingState.id]?[identifier] = nil }
    }

    public func fetchIdentifiers<T>(_ request: DataStoreFetchRequest<T>) throws -> [PersistentIdentifier]
    where T: PersistentModel {
        try context(request.editingState).fetchIdentifiers(request.descriptor)
    }

    public func save(_ request: DataStoreSaveChangesRequest<DefaultSnapshot>) throws
    -> DataStoreSaveChangesResult<DefaultSnapshot> {
        let context = context(request.editingState).context
        var made = [PersistentIdentifier: NSManagedObject]()
        for snapshot in request.inserted {
            made[snapshot.persistentIdentifier] = NSManagedObject(
                entity: entityDescription(for: snapshot.persistentIdentifier.entityName), insertInto: context)
        }
        func object(_ identifier: PersistentIdentifier) throws -> NSManagedObject {
            if let made = made[identifier] { return made }
            guard let known = identifier.id.object
                ?? coordinator.managedObjectID(forURIRepresentation: identifier.id.uri) else {
                throw SwiftDataError.unknownSchema
            }
            return try context.existingObject(with: known)
        }
        for snapshot in request.inserted + request.updated {
            let row = try object(snapshot.persistentIdentifier)
            for (name, value) in snapshot.values {
                if case .models(let identifiers) = value {
                    row.relate(name, to: try identifiers.map(object))
                } else {
                    row.setValue(value.stored, forKey: name)
                }
            }
        }
        for snapshot in request.deleted { context.delete(try object(snapshot.persistentIdentifier)) }
        if let author = request.editingState.author { context.transactionAuthor = author }
        if context.hasChanges { try context.save() }
        let remapped = made.mapValues { PersistentIdentifier($0.objectID, entityName: $0.entity.name ?? "") }
        cache((request.inserted + request.updated).map { snapshot in
            snapshot.copy(persistentIdentifier: remapped[snapshot.persistentIdentifier] ?? snapshot.persistentIdentifier,
                          remappedIdentifiers: remapped)
        }, removing: request.deleted.map { $0.persistentIdentifier }, for: request.editingState)
        return DataStoreSaveChangesResult(for: identifier, remappedIdentifiers: remapped)
    }

    public func delete<T>(_ request: DataStoreBatchDeleteRequest<T>) throws where T: PersistentModel {
        let context = context(request.editingState)
        try context.delete(model: T.self, where: request.predicate, includeSubclasses: request.includeSubclasses)
        try context.save()
    }
}

extension DefaultStore: HistoryProviding {
    public static var historyType: DefaultHistoryTransaction.Type { DefaultHistoryTransaction.self }

    public func fetchHistory(_ descriptor: HistoryDescriptor<DefaultHistoryTransaction>)
    throws -> [DefaultHistoryTransaction] {
        let all = try execute(.fetchHistory(after: nil as NSPersistentHistoryToken?))
            .map { DefaultHistoryTransaction($0, in: schema) }
        let found = try descriptor.predicate.map { predicate in try all.filter { try predicate.evaluate($0) } } ?? all
        let sorted = found.sorted(using: descriptor.sortBy)
        return descriptor.fetchLimit > 0 ? Array(sorted.prefix(Int(descriptor.fetchLimit))) : sorted
    }

    public func deleteHistory(_ descriptor: HistoryDescriptor<DefaultHistoryTransaction>) throws {
        let rows = try execute(.fetchHistory(after: nil as NSPersistentHistoryToken?))
            .sorted { $0.transactionNumber < $1.transactionNumber }
        let isDeleted = try rows.map { row in
            try descriptor.predicate?.evaluate(DefaultHistoryTransaction(row, in: schema)) ?? true
        }
        let first = isDeleted.firstIndex(of: false) ?? rows.count
        guard first > 0 else { return }
        guard !isDeleted[first...].contains(true) else { throw SwiftDataError.unsupportedPredicate }
        _ = try execute(first == rows.count ? .deleteHistory(before: Date.distantFuture)
                                            : .deleteHistory(before: rows[first]))
    }

    private func execute(_ request: NSPersistentHistoryChangeRequest) throws -> [NSPersistentHistoryTransaction] {
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let result = try context.execute(request) as? NSPersistentHistoryResult
        return (result?.result as? [NSPersistentHistoryTransaction]) ?? []
    }
}

extension DefaultHistoryTransaction {
    init(_ transaction: NSPersistentHistoryTransaction, in schema: Schema) {
        let number = transaction.transactionNumber
        self.timestamp = transaction.timestamp
        self.transactionIdentifier = number
        self.storeIdentifier = transaction.storeID
        self.bundleIdentifier = transaction.bundleID
        self.processIdentifier = transaction.processID
        self.author = transaction.author
        self.token = DefaultHistoryToken(tokenValue: [transaction.storeID: number])
        self.changes = (transaction.changes ?? []).compactMap { change in
            schema.entitiesByName[change.changedObjectID.entity.name ?? ""]?.modelType
                .map { historyChange(change, in: number, of: $0) }
        }
    }
}

private func historyChange<Model: PersistentModel>(_ change: NSPersistentHistoryChange, in transaction: Int64,
                                                   of type: Model.Type) -> HistoryChange {
    let table = PropertyTable.of(type)
    let identifier = PersistentIdentifier(change.changedObjectID, entityName: table.entityName)
    switch change.changeType {
    case .insert:
        return .insert(DefaultHistoryInsert<Model>(changeIdentifier: change.changeID, transactionIdentifier: transaction,
                                                   changedPersistentIdentifier: identifier))
    case .update:
        let updated = (change.updatedProperties ?? []).compactMap { table[$0.name]?.keypath as? PartialKeyPath<Model> }
        return .update(DefaultHistoryUpdate<Model>(changeIdentifier: change.changeID, transactionIdentifier: transaction,
                                                   changedPersistentIdentifier: identifier, updatedAttributes: updated))
    default:
        let tombstone = (change.tombstone ?? [:]).map { (String(describing: $0.key), $0.value) }
        return .delete(DefaultHistoryDelete<Model>(changeIdentifier: change.changeID, transactionIdentifier: transaction,
                                                   changedPersistentIdentifier: identifier,
                                                   tombstone: HistoryTombstone(values: tombstone)))
    }
}
