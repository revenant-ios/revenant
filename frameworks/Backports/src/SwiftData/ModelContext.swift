import Foundation
import CoreData
import Dispatch
import ObjectiveC

public final class ModelContext: Equatable, SendableMetatype {
    public enum NotificationKey: String {
        case queryGeneration
        case invalidatedAllIdentifiers
        case insertedIdentifiers
        case updatedIdentifiers
        case deletedIdentifiers
    }

    public static let willSave = Notification.Name("SwiftDataModelContextWillSave")
    public static let didSave = Notification.Name("SwiftDataModelContextDidSave")

    private static let autosaveDelay = DispatchTimeInterval.seconds(1)
    private static let autosaveMoments = [Notification.Name("UIApplicationWillResignActiveNotification"),
                                          Notification.Name("UIApplicationWillTerminateNotification")]

    public let context: NSManagedObjectContext

    public let container: ModelContainer

    public var author: String?
    public var undoManager: UndoManager? {
        get { context.undoManager }
        set { context.undoManager = newValue }
    }
    public var autosaveEnabled: Bool = true
    public var editingState = EditingState()

    private let isOnMainQueue: Bool
    private var inserted: [any PersistentModel] = []
    private var isAutosaveScheduled = false
    private var observers: [any NSObjectProtocol] = []

    public convenience init(_ container: ModelContainer) {
        self.init(container, onMainQueue: Thread.isMainThread)
    }

    init(_ container: ModelContainer, onMainQueue: Bool) {
        self.container = container
        isOnMainQueue = onMainQueue
        context = NSManagedObjectContext(
            concurrencyType: onMainQueue ? .mainQueueConcurrencyType : .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = container.store.coordinator
        guard onMainQueue else { return }
        observers = ModelContext.autosaveMoments.map { moment in
            NotificationCenter.default.addObserver(forName: moment, object: nil, queue: nil) { [weak self] _ in
                self?.autosave()
            }
        }
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func noteChange() {
        guard isOnMainQueue, autosaveEnabled, !isAutosaveScheduled else { return }
        isAutosaveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + ModelContext.autosaveDelay) { [weak self] in
            self?.isAutosaveScheduled = false
            self?.autosave()
        }
    }

    func autosave() {
        guard autosaveEnabled, hasChanges, container.allowsSave else { return }
        do {
            try save()
        } catch {
            NSLog("%@", "SwiftData: the changes of a context were not saved: \(error)")
        }
    }

    func model(forObject object: NSManagedObject) -> any PersistentModel {
        if let live = object.liveModel { return live }
        guard let type = container.store.modelType(for: object.entity.name ?? "") else {
            preconditionFailure("no model of the schema is stored as \(object.entity.name ?? "an unnamed entity")")
        }
        let made = type.make(ModelStorage(type, object: object, context: self))
        object.liveModel = made
        return made
    }

    @discardableResult
    func attach(_ model: any PersistentModel) -> NSManagedObject {
        guard let storage = model.storage else {
            preconditionFailure("\(type(of: model)) has backing data that SwiftData did not make")
        }
        if let object = storage.object {
            if storage.context === self {
                if object.isDeleted { context.insert(object) }
                return object
            }
            guard !object.objectID.isTemporaryID else {
                preconditionFailure("\(type(of: model)) belongs to another context that has not saved it")
            }
            return context.object(with: object.objectID)
        }
        let object = NSManagedObject(entity: container.store.entityDescription(for: storage.table.entityName),
                                     insertInto: context)
        object.liveModel = model
        storage.model = model
        inserted.append(model)
        storage.attach(object, in: self)
        noteChange()
        return object
    }

    public var hasChanges: Bool { context.hasChanges }

    public var insertedModelsArray: [any PersistentModel] { models(context.insertedObjects) }

    public var changedModelsArray: [any PersistentModel] { models(context.updatedObjects) }

    public var deletedModelsArray: [any PersistentModel] { models(context.deletedObjects) }

    private func models(_ rows: Set<NSManagedObject>) -> [any PersistentModel] {
        rows.map { model(forObject: $0) }
    }

    public func insert<T>(_ model: T) where T: PersistentModel {
        attach(model)
    }

    public func delete<T>(_ model: T) where T: PersistentModel {
        guard let storage = model.storage, let object = storage.object, storage.context === self else { return }
        context.delete(object)
        noteChange()
    }

    public func delete<T>(model: T.Type, where predicate: Predicate<T>? = nil,
                          includeSubclasses: Bool = true) throws where T: PersistentModel {
        for object in try rows(FetchDescriptor<T>(predicate: predicate)) { context.delete(object) }
        noteChange()
    }

    public func rollback() {
        let detachments = inserted.compactMap { model -> (() -> Void)? in
            guard let storage = model.storage, storage.object?.isInserted == true else { return nil }
            return storage.detaching(keepingRelationships: true)
        }
        context.rollback()
        for detach in detachments { detach() }
        inserted.removeAll()
    }

    public func processPendingChanges() {
        context.processPendingChanges()
    }

    public func save() throws {
        guard container.allowsSave else { throw SwiftDataError.modelValidationFailure }
        guard context.hasChanges else {
            inserted.removeAll()
            return
        }
        try mergeDuplicates()
        NotificationCenter.default.post(name: ModelContext.willSave, object: self)
        context.processPendingChanges()
        let (new, changed, gone) = (context.insertedObjects, context.updatedObjects, context.deletedObjects)
        let detachments = gone.compactMap { $0.liveModel?.storage?.detaching(keepingRelationships: false) }
        let removed = gone.map { identifier(of: $0) }
        if let author { context.transactionAuthor = author }
        try context.save()
        for detach in detachments { detach() }
        inserted.removeAll()
        container.merge(self, inserted: new, updated: changed, deleted: gone)
        NotificationCenter.default.post(name: ModelContext.didSave, object: self, userInfo: [
            NotificationKey.insertedIdentifiers.rawValue: new.map { identifier(of: $0) },
            NotificationKey.updatedIdentifiers.rawValue: changed.map { identifier(of: $0) },
            NotificationKey.deletedIdentifiers.rawValue: removed,
            NotificationKey.invalidatedAllIdentifiers.rawValue: false,
        ])
    }

    private func mergeDuplicates() throws {
        context.processPendingChanges()
        let new = inserted.compactMap { $0.storage?.object }.filter { $0.isInserted && !$0.isDeleted }
        let changed = Array(context.updatedObjects) + new
        for entity in container.schema.entities {
            let rows = changed.filter { $0.entity.name == entity.name }
            if rows.isEmpty { continue }
            for constraint in Set(entity.uniquenessConstraints) {
                try merge(rows.filter { $0.managedObjectContext != nil && !$0.isDeleted }, on: constraint, of: entity.name)
            }
        }
    }

    private func merge(_ rows: [NSManagedObject], on constraint: [String], of entityName: String) throws {
        func key(_ row: NSManagedObject) -> [NSObject]? {
            let parts = constraint.compactMap { row.value(forKey: $0) as? NSObject }
            return parts.count == constraint.count ? parts : nil
        }
        let pending = Set(rows)
        let firsts = Set(rows.compactMap { key($0)?.first })
        if firsts.isEmpty { return }
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        request.predicate = NSPredicate(format: "%K IN %@", constraint[0], NSSet(set: firsts))
        var holders = [[NSObject]: NSManagedObject]()
        for row in try context.fetch(request) where !pending.contains(row) {
            if let key = key(row) { holders[key] = row }
        }
        for row in rows {
            guard let key = key(row) else { continue }
            guard let holder = holders[key] else {
                holders[key] = row
                continue
            }
            if row.isInserted {
                take(row, into: holder)
            } else {
                take(holder, into: row, overriding: false)
                holders[key] = row
            }
        }
    }

    private func take(_ row: NSManagedObject, into holder: NSManagedObject, overriding: Bool = true) {
        if overriding {
            for name in row.entity.attributesByName.keys { holder.setValue(row.value(forKey: name), forKey: name) }
        }
        for (name, relationship) in row.entity.relationshipsByName {
            let related = row.related(name)
            if related.isEmpty { continue }
            row.relate(name, to: [])
            if relationship.isToMany {
                let held = holder.related(name)
                holder.relate(name, to: held + related.filter { !held.contains($0) })
            } else if overriding || holder.related(name).isEmpty {
                holder.relate(name, to: related)
            }
        }
        if let model = row.liveModel {
            model.storage?.move(to: holder)
            if holder.liveModel == nil { holder.liveModel = model }
        }
        context.delete(row)
    }

    private func identifier(of object: NSManagedObject) -> PersistentIdentifier {
        PersistentIdentifier(object.objectID, entityName: object.entity.name ?? "")
    }

    public func transaction(block: () throws -> Void) throws {
        try block()
        try save()
    }

    private func order<T>(_ descriptors: [SortDescriptor<T>]) -> [NSSortDescriptor]? where T: PersistentModel {
        let table = PropertyTable.of(T.self)
        var made = [NSSortDescriptor]()
        for descriptor in descriptors {
            guard let keyPath = descriptor.keyPath, let name = table.name(of: keyPath), let property = table[name],
                  case .attribute(let attribute) = property.role, attribute.isOrderedByStore(as: property.valueType)
            else { return nil }
            let ascending = descriptor.order == .forward
            guard var comparator = descriptor.stringComparator else {
                made.append(NSSortDescriptor(key: name, ascending: ascending))
                continue
            }
            comparator.order = .forward
            if comparator == .localizedStandard {
                made.append(NSSortDescriptor(key: name, ascending: ascending,
                                             selector: #selector(NSString.localizedStandardCompare(_:))))
            } else if comparator == .localized {
                made.append(NSSortDescriptor(key: name, ascending: ascending,
                                             selector: #selector(NSString.localizedCompare(_:))))
            } else if comparator == .lexical {
                made.append(NSSortDescriptor(key: name, ascending: ascending))
            } else {
                return nil
            }
        }
        return made
    }

    private func typed<T>(_ object: NSManagedObject) -> T where T: PersistentModel {
        guard let model = model(forObject: object) as? T else {
            preconditionFailure("the schema stores \(object.entity.name ?? "") as another type than \(T.self)")
        }
        return model
    }

    func rows<T>(_ descriptor: FetchDescriptor<T>, batchSize: Int = 0) throws -> [NSManagedObject]
    where T: PersistentModel {
        let table = PropertyTable.of(T.self)
        let request = NSFetchRequest<NSManagedObject>(entityName: table.entityName)
        request.includesPendingChanges = descriptor.includePendingChanges
        request.relationshipKeyPathsForPrefetching =
            descriptor.relationshipKeyPathsForPrefetching.map { table.persistedName(of: $0) }
        let order = order(descriptor.sortBy)
        request.sortDescriptors = order
        let (offset, limit) = (descriptor.fetchOffset ?? 0, descriptor.fetchLimit ?? 0)
        if descriptor.predicate == nil, order != nil {
            request.fetchOffset = offset
            request.fetchLimit = limit
            request.fetchBatchSize = batchSize
            return try context.fetch(request)
        }
        request.returnsObjectsAsFaults = false
        var found = [NSManagedObject]()
        let wanted = order == nil || limit == 0 ? Int.max : offset + limit
        for object in try context.fetch(request) where found.count < wanted {
            if let predicate = descriptor.predicate, try !predicate.evaluate(typed(object) as T) { continue }
            found.append(object)
        }
        if order == nil {
            let models: [(model: T, object: NSManagedObject)] = found.map { (typed($0), $0) }
            found = models.sorted { one, other in
                for descriptor in descriptor.sortBy {
                    let result = descriptor.compare(one.model, other.model)
                    if result != .orderedSame { return result == .orderedAscending }
                }
                return false
            }.map { $0.object }
        }
        let rest = found.dropFirst(offset)
        return Array(limit == 0 ? rest : rest.prefix(limit))
    }

    public func fetch<T>(_ descriptor: FetchDescriptor<T>) throws -> [T] where T: PersistentModel {
        try rows(descriptor).map { typed($0) }
    }

    private func batch<T>(_ descriptor: FetchDescriptor<T>, _ size: Int) throws -> [NSManagedObject]
    where T: PersistentModel {
        guard !descriptor.includePendingChanges else { throw SwiftDataError.includePendingChangesWithBatchSize }
        return try rows(descriptor, batchSize: size)
    }

    public func fetch<T>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws -> FetchResultsCollection<T>
    where T: PersistentModel {
        let rows = try batch(descriptor, batchSize)
        return FetchResultsCollection(count: rows.count) { self.typed(rows[$0]) }
    }

    public func fetchCount<T>(_ descriptor: FetchDescriptor<T>) throws -> Int where T: PersistentModel {
        if descriptor.predicate != nil {
            var unordered = descriptor
            unordered.sortBy = []
            return try rows(unordered).count
        }
        let request = NSFetchRequest<NSManagedObject>(entityName: PropertyTable.of(T.self).entityName)
        request.includesPendingChanges = descriptor.includePendingChanges
        let rest = max(0, try context.count(for: request) - (descriptor.fetchOffset ?? 0))
        guard let limit = descriptor.fetchLimit, limit > 0 else { return rest }
        return min(rest, limit)
    }

    public func fetchIdentifiers<T>(_ descriptor: FetchDescriptor<T>) throws -> [PersistentIdentifier]
    where T: PersistentModel {
        guard !descriptor.includePendingChanges || descriptor.sortBy.isEmpty else {
            throw SwiftDataError.sortingPendingChangesWithIdentifiers
        }
        return try rows(descriptor).map { identifier(of: $0) }
    }

    public func fetchIdentifiers<T>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws
    -> FetchResultsCollection<PersistentIdentifier> where T: PersistentModel {
        let rows = try batch(descriptor, batchSize)
        return FetchResultsCollection(count: rows.count) { self.identifier(of: rows[$0]) }
    }

    public func enumerate<T>(_ fetch: FetchDescriptor<T>, batchSize: Int = 5000,
                             allowEscapingMutations: Bool = false,
                             block: (T) throws -> Void) throws where T: PersistentModel {
        let rows = try rows(fetch, batchSize: batchSize)
        for start in stride(from: 0, to: rows.count, by: max(1, batchSize)) {
            try autoreleasepool {
                for row in rows[start..<min(rows.count, start + max(1, batchSize))] { try block(typed(row)) }
            }
        }
    }

    public func fetchHistory<T>(_ descriptor: HistoryDescriptor<T>) throws -> [T] where T: HistoryTransaction {
        guard let typed = descriptor as? HistoryDescriptor<DefaultHistoryTransaction>,
              let found = try container.store.fetchHistory(typed) as? [T] else {
            throw DataStoreError.unsupportedFeature
        }
        return found
    }

    public func deleteHistory<T>(_ descriptor: HistoryDescriptor<T>) throws where T: HistoryTransaction {
        guard let typed = descriptor as? HistoryDescriptor<DefaultHistoryTransaction> else {
            throw DataStoreError.unsupportedFeature
        }
        try container.store.deleteHistory(typed)
    }

    private func objectID(_ identifier: PersistentIdentifier) -> NSManagedObjectID? {
        identifier.id.object ?? container.store.coordinator.managedObjectID(forURIRepresentation: identifier.id.uri)
    }

    public func model(for persistentModelID: PersistentIdentifier) -> any PersistentModel {
        guard let identifier = objectID(persistentModelID) else {
            preconditionFailure("\(persistentModelID) names no model of this context's stores")
        }
        return model(forObject: context.object(with: identifier))
    }

    public func registeredModel<T>(for persistentModelID: PersistentIdentifier) -> T? where T: PersistentModel {
        objectID(persistentModelID).flatMap { context.registeredObject(for: $0) }?.liveModel as? T
    }

    public static func == (lhs: ModelContext, rhs: ModelContext) -> Bool { lhs === rhs }
}

extension ModelContext: @unchecked Sendable {}
