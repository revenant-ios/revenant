import AppIntents

struct Holder: AppEntity {
    @DeferredProperty
    var sync: Int { 3 }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "h") }
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Holder" }
    static var defaultQuery = HolderQuery()
    var id: String = ""
}

struct HolderQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Holder] { [] }
}
