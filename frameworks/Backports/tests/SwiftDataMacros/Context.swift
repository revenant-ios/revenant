import Foundation
import SwiftData

enum Level: String, Codable { case low, high }

struct Place: Codable, Equatable {
    var city: String
    var zip: Int
}

@Model
final class Child {
    var label: String
    var parent: Parent?
    init(_ label: String) { self.label = label }
}

@Model
final class Parent {
    @Attribute(.unique) var key: String
    var stamp: UUID = UUID()
    var amount: Int = 1
    var price: Double = 2
    var level: Level = Level.low
    var place: Place?
    var money: Decimal = 0
    var link: URL?
    var words: [String] = []
    var when: Date?
    var big: UInt64 = 5
    @Relationship(inverse: \Child.parent) var children: [Child] = []
    init(_ key: String) { self.key = key }
}

@MainActor
func contextLines() throws {
    print("closure:", Schema([Parent.self]).entities.map(\.name).sorted())
    let e = Schema([Parent.self]).entitiesByName["Parent"]!
    print("props:", e.storedProperties.map { "\($0.name):\($0.valueType):opt=\($0.isOptional):\(type(of: $0))" })
    print("rel:", e.relationships.map { "\($0.name) dest=\($0.destination) inv=\($0.inverseName ?? "-") min=\($0.minimumModelCount ?? -1) max=\($0.maximumModelCount ?? -1) \($0.isToOneRelationship)" })
    let ce = Schema([Parent.self]).entitiesByName["Child"]!
    print("crel:", ce.relationships.map { "\($0.name) dest=\($0.destination) inv=\($0.inverseName ?? "-") min=\($0.minimumModelCount ?? -1) max=\($0.maximumModelCount ?? -1) \($0.isToOneRelationship) opt=\($0.isOptional)" })
    let box = try ModelContainer(for: Parent.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let c = ModelContext(box)
    print("autosave:", c.autosaveEnabled, MainActor.assumeIsolated { box.mainContext.autosaveEnabled })
    let a = Parent("a"), b = Parent("b")
    print("detached:", a == b, a.stamp == b.stamp, a.modelContext == nil, a.hasChanges, a.isDeleted)
    let k = Child("k")
    a.children.append(k)
    print("detached inverse:", k.parent?.key ?? "nil")
    c.insert(a)
    print("inserted:", k.modelContext != nil, k.parent?.key ?? "nil", c.insertedModelsArray.count, a.hasChanges)
    let late = Child("late")
    late.parent = a
    print("late:", late.modelContext != nil, a.children.map(\.label).sorted())
    a.place = Place(city: "x", zip: 7)
    a.level = .high
    a.money = Decimal(string: "1.25")!
    a.link = URL(string: "http://a/b")
    a.words = ["p", "q"]
    a.when = Date(timeIntervalSince1970: 10.5)
    a.big = UInt64.max
    let idBefore = a.persistentModelID
    try c.save()
    print("id kept:", idBefore == a.persistentModelID, a.hasChanges)
    let got = try ModelContext(box).fetch(FetchDescriptor<Parent>())[0]
    print("round:", got.place!, got.level, got.money, got.link!, got.words, got.when!.timeIntervalSince1970, got.big, got.stamp == a.stamp, got.children.map(\.label).sorted())
    let dup = Parent("a")
    dup.amount = 42
    c.insert(dup)
    try c.save()
    let all = try c.fetch(FetchDescriptor<Parent>())
    print("upsert:", all.count, all.map(\.amount), all[0] === a, all[0] === dup, a.amount, dup.amount, all[0].children.map(\.label).sorted())
    let r = Parent("r")
    c.insert(r)
    a.amount = 9
    c.rollback()
    print("rollback:", a.amount, r.modelContext == nil, c.hasChanges, try c.fetchCount(FetchDescriptor<Parent>()))
    try c.transaction { a.amount = 10 }
    print("transaction:", c.hasChanges, a.amount)
    c.delete(a)
    print("deleted:", a.isDeleted, c.deletedModelsArray.count)
    try c.save()
    print("left:", try c.fetchCount(FetchDescriptor<Parent>()), try c.fetchCount(FetchDescriptor<Child>()), k.parent == nil)
    for i in 0..<5 { c.insert(Parent("n\(i)")) }
    try c.save()
    var d = FetchDescriptor<Parent>(sortBy: [SortDescriptor(\.key)])
    d.fetchLimit = 2
    d.fetchOffset = 1
    print("count limited:", try c.fetchCount(d))
    do { _ = try c.fetch(FetchDescriptor<Parent>(), batchSize: 2) } catch { print("batched refused") }
    var nb = FetchDescriptor<Parent>()
    nb.includePendingChanges = false
    print("batched:", try c.fetch(nb, batchSize: 2).count, try c.fetchIdentifiers(nb, batchSize: 2).count)
    var seen = 0
    try c.enumerate(FetchDescriptor<Parent>(), batchSize: 2) { _ in seen += 1 }
    print("enumerated:", seen)
    do {
        try c.enumerate(FetchDescriptor<Parent>(), batchSize: 2) { $0.amount += 1 }
        print("mutated ok", c.hasChanges)
    } catch {
        print("mutating refused:", error)
    }
    c.rollback()
    let one = try c.fetch(d)[0]
    print("model(for:)", (c.model(for: one.persistentModelID) as? Parent) === one, (c.registeredModel(for: one.persistentModelID) as Parent?) === one)
}
