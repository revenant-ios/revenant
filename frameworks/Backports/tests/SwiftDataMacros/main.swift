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
