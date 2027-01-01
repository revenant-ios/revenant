import AppIntents
import Foundation
import RealityKit
import WidgetKit

func shown(_ value: Float) -> String {
    let rounded = (value * 1000).rounded() / 1000
    let unsigned: Float = rounded == 0 ? 0 : rounded
    return String(format: "%.3f", unsigned)
}

func shown(_ value: SIMD3<Float>) -> String {
    return [value.x, value.y, value.z].map { shown($0) }.joined(separator: " ")
}

func report(_ name: String, _ value: String) {
    print("module " + name + ": " + value)
}

@MainActor
func reality() {
    let root = Entity()
    root.name = "root"
    root.position = SIMD3(1, 2, 3)
    let arm = Entity()
    arm.name = "arm"
    arm.position = SIMD3(0, 1, 0)
    arm.orientation = simd_quatf(angle: .pi / 2, axis: SIMD3(0, 1, 0))
    arm.scale = SIMD3(2, 2, 2)
    root.addChild(arm)
    let hand = ModelEntity(mesh: .generateBox(size: SIMD3(0.5, 1, 2)))
    hand.name = "hand"
    hand.position = SIMD3(1, 0, 0)
    arm.addChild(hand)

    report("children", root.children.map { $0.name }.joined(separator: " "))
    report("found", root.findEntity(named: "hand")?.name ?? "none")
    report("missing", root.findEntity(named: "foot")?.name ?? "none")
    report("world position", shown(hand.position(relativeTo: nil)))
    report("world scale", shown(hand.scale(relativeTo: nil)))
    report("converted", shown(hand.convert(position: SIMD3(0, 0, 1), to: nil)))
    let own = hand.visualBounds(relativeTo: hand)
    report("own bounds", shown(own.min) + " to " + shown(own.max))
    let world = root.visualBounds(relativeTo: nil)
    report("world bounds", shown(world.min) + " to " + shown(world.max))
    let copy = root.clone(recursive: true)
    copy.findEntity(named: "arm")?.position = .zero
    report("clone", shown(copy.findEntity(named: "arm")!.position) + " and " + shown(arm.position))
    hand.setParent(root, preservingWorldTransform: true)
    report("reparented", shown(hand.position) + " scale " + shown(hand.scale))
    report("model", String(hand.components.has(ModelComponent.self)) + " " + String(arm.components.has(ModelComponent.self)))
    arm.removeFromParent()
    report("removed", String(root.children.count) + " " + String(arm.parent == nil))
}

struct Doubled: AppIntent {
    static var title: LocalizedStringResource { "Double" }
    @Parameter(title: "Number") var number: Int
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        return .result(value: number * 2)
    }
}

func intents() async throws {
    let intent = Doubled()
    intent.number = 21
    report("intent", String(try await intent.perform().value ?? -1))
}

struct Moment: TimelineEntry {
    let date: Date
}

func widgets() {
    let first = Date(timeIntervalSince1970: 60)
    let timeline = Timeline(entries: [Moment(date: first), Moment(date: first.addingTimeInterval(60))], policy: .atEnd)
    report("timeline", timeline.entries.map { String(Int($0.date.timeIntervalSince1970)) }.joined(separator: " "))
    report("policy", String(timeline.policy == .atEnd) + " " + String(timeline.policy == .never))
}

await reality()
try await intents()
widgets()
print("module end")
