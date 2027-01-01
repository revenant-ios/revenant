import Foundation
import SwiftData

enum V1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [Book.self] }
    @Model
    final class Book {
        var title: String
        var pages: Int = 0
        init(_ text: String) { title = text }
    }
}

enum V2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [Book.self] }
    @Model
    final class Book {
        @Attribute(originalName: "title") var name: String
        var pages: Int = 0
        var note: String?
        init(_ text: String) { name = text }
    }
}

enum V3: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(3, 0, 0) }
    static var models: [any PersistentModel.Type] { [Book.self] }
    @Model
    final class Book {
        @Attribute(.unique, originalName: "title") var name: String
        var pages: Int = 0
        var note: String?
        var stars: Int = 5
        init(_ text: String) { name = text }
    }
}

enum Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [V1.self, V2.self, V3.self] }
    static var stages: [MigrationStage] { [
        .lightweight(fromVersion: V1.self, toVersion: V2.self),
        .custom(fromVersion: V2.self, toVersion: V3.self, willMigrate: { c in
            var seen = Set<String>()
            for b in try c.fetch(FetchDescriptor<V2.Book>(sortBy: [SortDescriptor(\.pages)])) where !seen.insert(b.name).inserted { c.delete(b) }
            try c.save()
        }, didMigrate: { c in
            for b in try c.fetch(FetchDescriptor<V3.Book>()) { b.note = "moved" }
            try c.save()
        })] }
}

@Model
final class Other {
    var n: Int
    init(_ n: Int) { self.n = n }
}

@Model
final class Node {
    var name: String
    var parent: Node?
    @Relationship(deleteRule: .cascade, inverse: \Node.parent) var kids: [Node]? = []
    var friends: [Node] = []
    init(_ name: String) { self.name = name }
}

func fileLines() throws {
    let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("sd-\(ProcessInfo.processInfo.processIdentifier)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("books.store")
    func first() throws {
        let c = ModelContext(try ModelContainer(for: Schema(versionedSchema: V1.self), configurations: ModelConfiguration(url: file)))
        for (t, p) in [("a", 1), ("b", 2), ("a", 3)] {
            let b = V1.Book(t)
            b.pages = p
            c.insert(b)
        }
        try c.save()
    }
    func second() throws {
        let box = try ModelContainer(for: Schema(versionedSchema: V3.self), migrationPlan: Plan.self, configurations: ModelConfiguration(url: file))
        let c = ModelContext(box)
        print("migrated:", try c.fetch(FetchDescriptor<V3.Book>(sortBy: [SortDescriptor(\.name)])).map { "\($0.name) \($0.pages) \($0.note ?? "-") \($0.stars)" })
        var byName = FetchDescriptor<V3.Book>(sortBy: [SortDescriptor(\.name)])
        do { _ = try c.fetchIdentifiers(byName) } catch { print("sorted identifiers refused") }
        byName.includePendingChanges = false
        let id = try c.fetchIdentifiers(byName)[0]
        let coded = try JSONDecoder().decode(PersistentIdentifier.self, from: JSONEncoder().encode(id))
        print("identifier:", (ModelContext(box).model(for: coded) as? V3.Book)?.name ?? "-", coded == id, id.entityName)
        let other = ModelContext(box)
        try other.delete(model: V3.Book.self, where: #Predicate { $0.pages > 1 })
        try other.save()
        print("after delete:", try c.fetchCount(FetchDescriptor<V3.Book>()))
    }
    try first()
    try second()
    let readOnly = ModelContext(try ModelContainer(for: Schema(versionedSchema: V3.self), configurations: ModelConfiguration(url: file, allowsSave: false)))
    print("read only:", try readOnly.fetchCount(FetchDescriptor<V3.Book>()))
    let two = ModelContext(try ModelContainer(for: Other.self, Node.self, configurations: ModelConfiguration("one", schema: Schema([Other.self]), url: dir.appendingPathComponent("1.store")), ModelConfiguration("two", schema: Schema([Node.self]), url: dir.appendingPathComponent("2.store"))))
    let root = Node("root"), kid = Node("kid"), leaf = Node("leaf")
    root.kids = [kid]
    leaf.parent = kid
    root.friends = [leaf]
    print("graph:", kid.parent?.name ?? "-", kid.kids?.map(\.name) ?? [])
    two.insert(root)
    two.insert(Other(3))
    try two.save()
    print("files:", try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".store") }.sorted())
    print("nodes:", try two.fetch(FetchDescriptor<Node>(sortBy: [SortDescriptor(\.name)])).map { "\($0.name)<\($0.parent?.name ?? "-") \(($0.kids ?? []).map(\.name)) \($0.friends.map(\.name))" })
    print("optional:", try two.fetch(FetchDescriptor<Node>(predicate: #Predicate { $0.parent?.name == "root" })).map(\.name))
    two.delete(root)
    try two.save()
    print("cascade:", try two.fetchCount(FetchDescriptor<Node>()), try two.fetchCount(FetchDescriptor<Other>()))
    struct Seen { var ins = 0, upd = 0, del = 0 }
    var seen = Seen()
    let token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: two, queue: nil) { n in
        seen.ins = (n.userInfo?[ModelContext.NotificationKey.insertedIdentifiers.rawValue] as? [PersistentIdentifier])?.count ?? -1
        seen.upd = (n.userInfo?[ModelContext.NotificationKey.updatedIdentifiers.rawValue] as? [PersistentIdentifier])?.count ?? -1
        seen.del = (n.userInfo?[ModelContext.NotificationKey.deletedIdentifiers.rawValue] as? [PersistentIdentifier])?.count ?? -1
    }
    let o = try two.fetch(FetchDescriptor<Other>())[0]
    o.n = 4
    two.insert(Other(5))
    try two.save()
    print("notified:", seen)
    NotificationCenter.default.removeObserver(token)
    print("sorted ints:", try two.fetch(FetchDescriptor<Other>(sortBy: [SortDescriptor(\.n, order: .reverse)])).map(\.n))
    try FileManager.default.removeItem(at: dir)
}
