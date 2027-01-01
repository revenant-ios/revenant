import Foundation
import SwiftData

@Model
final class Note {
    #Unique<Note>([\.title])
    var title: String
    var body: String

    init(title: String, body: String) {
        self.title = title
        self.body = body
    }
}

func requireSendable<T: Sendable>(_ value: T) -> T { value }

func rootName<Model: PersistentModel>(_ type: Model.Type) -> String {
    "\(Model.Root.self)"
}

func historyCount(_ context: ModelContext) throws -> Int {
    try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>(predicate: nil)).count
}

let schema = Schema([Note.self])
let entity = schema.entitiesByName["Note"]!
print("entity \(entity.name): attributes \(entity.attributes.map { $0.name }.sorted())")
print("entity unique \(entity.uniquenessConstraints)")
print("entity stored \(entity.storedPropertiesByName.keys.sorted())")

let memo = Schema.Entity("Memo", properties: Schema.Attribute(name: "text", valueType: String.self))
memo.attributes = Set([Schema.Attribute(name: "text", valueType: String.self),
                       Schema.Attribute(name: "pinned", valueType: Bool.self)])
print("memo attributes \(memo.attributes.map { $0.name }.sorted())")
memo.attributesByName = ["text": Schema.Attribute(name: "text", valueType: String.self)]
print("memo after by-name \(memo.attributes.map { $0.name }.sorted())")
memo.uniquenessConstraints = [["text"]]
print("memo unique \(memo.uniquenessConstraints)")
memo.indices = [["binary", "text"]]
print("memo indices \(memo.indices)")
memo.indices = []
print("memo indices cleared \(memo.indices.count)")

print("root \(rootName(Note.self))")
let sendableSchema = requireSendable(schema)
print("sendable schema \(sendableSchema.entities.count)")

print("unsupported equals itself: \(DataStoreError.unsupportedFeature == .unsupportedFeature)")
print("unsupported equals invalid: \(DataStoreError.unsupportedFeature == .invalidPredicate)")
print("hash agrees: \(DataStoreError.preferInMemorySort.hashValue == DataStoreError.preferInMemorySort.hashValue)")

let container = try ModelContainer(for: Note.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
let context = ModelContext(container)
context.insert(Note(title: "first", body: "one"))
try context.save()
print("notes \(try context.fetchCount(FetchDescriptor<Note>()))")
print("history type checks \(type(of: historyCount))")
