import AppIntents
import CoreSpotlight

struct Person: AppEntity {
    @ComputedProperty
    var fullName: String { "x" }

    @ComputedProperty(title: "Nick", indexingKey: \.title)
    var nick: String { "n" }

    @DeferredProperty(title: "Count")
    var count: Int {
        get async throws { 3 }
    }

    @DeferredProperty
    var label: String {
        get async { "l" }
    }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "p") }
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Person" }
    static var defaultQuery = PersonQuery()
    var id: String = ""
}

struct PersonQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Person] { [] }
}
