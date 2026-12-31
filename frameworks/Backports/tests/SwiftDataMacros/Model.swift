import SwiftData

@Model
final class Tag {
    var label: String
    var item: Item?
    init(label: String) { self.label = label }
}

@Model
final class Item {
    #Unique<Item>([\.name])
    #Index<Item>([\.name], [\.count])
    @Attribute(.unique) var name: String
    var count: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \Tag.item) var tags: [Tag] = []
    @Transient var scratch: Int = 0
    init(name: String) { self.name = name }
}

@Model
class Note {
    @Attribute(originalName: "old_title") var title: String = ""
    @Relationship var owner: Owner?
    init() {}
}

@Model
final class Owner {
    var name: String
    @Relationship(deleteRule: .nullify) var notes: [Note] = []
    init(name: String) { self.name = name }
}

@ModelActor
actor Worker {}
