import Foundation
import SwiftData

let container = try ModelContainer(for: Item.self, Tag.self, Note.self, Owner.self,
                                   configurations: ModelConfiguration(isStoredInMemoryOnly: true))
for entity in Schema([Item.self, Tag.self, Note.self, Owner.self]).entities.sorted(by: { $0.name < $1.name }) {
    print("entity:", entity.name,
          "attributes:", entity.attributes.map { $0.name }.sorted(),
          "relationships:", entity.relationships.map { $0.name }.sorted(),
          "unique:", entity.uniquenessConstraints,
          "indices:", entity.indices,
          "unique-flag:", entity.attributesByName["name"]?.isUnique ?? false,
          "original:", entity.attributesByName["title"]?.originalName ?? "-",
          "delete:", entity.relationshipsByName["tags"].map { "\($0.deleteRule)" } ?? "-")
}
let context = ModelContext(container)
let item = Item(name: "first")
item.count = 3
item.scratch = 5
let tag = Tag(label: "red")
tag.item = item
item.tags.append(tag)
context.insert(item)
let owner = Owner(name: "ana")
let note = Note()
note.title = "hello"
note.owner = owner
context.insert(note)
try context.save()
let items = try context.fetch(FetchDescriptor<Item>(sortBy: [SortDescriptor(\.name)]))
print("items:", items.map { "\($0.name)=\($0.count) tags=\($0.tags.map(\.label)) scratch=\($0.scratch)" })
print("tags:", try context.fetch(FetchDescriptor<Tag>()).map { $0.label + "@" + ($0.item?.name ?? "-") })
print("notes:", try context.fetch(FetchDescriptor<Note>()).map { $0.title + "@" + ($0.owner?.name ?? "-") })
let worker = Worker(modelContainer: container)
let count = try await worker.modelContext.fetchCount(FetchDescriptor<Item>())
print("worker count:", count)
for (name, amount) in [("Second", 7), ("third", 1), ("item 10", 4), ("item 9", 4)] {
    let more = Item(name: name)
    more.count = amount
    context.insert(more)
}
try context.save()
let least = 3
let many = #Predicate<Item> { $0.count >= least && !$0.name.contains("zzz") }
print("predicate:", try context.fetch(FetchDescriptor<Item>(predicate: many, sortBy: [SortDescriptor(\.count, order: .reverse), SortDescriptor(\.name)])).map(\.name))
print("tagged:", try context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.tags.contains { $0.label == "red" } })).map(\.name))
print("searched:", try context.fetch(FetchDescriptor<Item>(predicate: #Predicate { $0.name.localizedStandardContains("SECOND") })).map(\.name))
let (same, before) = (ComparisonResult.orderedSame, ComparisonResult.orderedAscending)
print("compared:", try context.fetchCount(FetchDescriptor<Item>(predicate: #Predicate { $0.name.caseInsensitiveCompare("THIRD") == same })))
let named = #Predicate<String> { $0.localizedCompare("m") == before }
print("nested:", try #Predicate<String> { named.evaluate($0) && $0.count > 2 }.evaluate("first"))
do { _ = try JSONEncoder().encode(named) } catch { print("refused:", error) }
let inner = #Predicate<String> { $0.localizedStandardContains("IR") }
let stored = #Predicate<String> { inner.evaluate($0) && $0.count > 2 || ["one", "two"].contains($0) }
let archive = try JSONEncoder().encode(stored)
let layout = try JSONSerialization.jsonObject(with: archive) as! [[String: Any]]
print("archived:", String(decoding: try JSONSerialization.data(withJSONObject: layout[0]["structure"]!, options: .sortedKeys), as: UTF8.self))
let restored = try JSONDecoder().decode(Predicate<String>.self, from: archive)
print("restored:", try ["first", "ab", "two", "zebra"].map { try restored.evaluate($0) })
var limited = FetchDescriptor<Item>(sortBy: [SortDescriptor(\.name, comparator: .lexical)])
limited.fetchOffset = 1
limited.fetchLimit = 2
print("limited:", try context.fetch(limited).map(\.name))
print("counted:", try context.fetchCount(FetchDescriptor<Item>(predicate: #Predicate { $0.count == 4 })))
let sum = #Expression<Int, Int, Int> { $0 * 2 + $1 }
print("expression:", try sum.evaluate(5, 4))
struct Row { var name: String; var size: Int? }
let rows = [Row(name: "file 10", size: 2), Row(name: "File 9", size: nil), Row(name: "file 1", size: 2)]
print("sorted:", rows.sorted(using: [SortDescriptor(\Row.size), SortDescriptor(\Row.name)]).map(\.name))
print("reversed:", rows.sorted(using: KeyPathComparator(\Row.name, order: .reverse)).map(\.name))
let bridged = NSSortDescriptor(SortDescriptor<NSString>(\.length, order: .reverse))
print("bridged:", bridged.key ?? "-", bridged.ascending)
try context.delete(model: Item.self, where: #Predicate { $0.count == 4 })
try context.save()
print("left:", try context.fetch(FetchDescriptor<Item>(sortBy: [SortDescriptor(\.name)])).map(\.name))
try contextLines()
try fileLines()
print("swiftdata end")
