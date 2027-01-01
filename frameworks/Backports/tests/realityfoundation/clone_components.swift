import Foundation
import simd
import RealityKit

@main
@MainActor
enum CloneComponents {
    static func main() {
        let root = Entity()
        root.name = "root"
        root.transform = Transform(scale: SIMD3<Float>(2, 1, 1), rotation: turn(0.4, SIMD3<Float>(0, 1, 0)),
                                   translation: SIMD3<Float>(1, 2, 3))
        let child = ModelEntity(mesh: MeshResource.generateBox(size: 1))
        child.name = "child"
        child.transform = Transform(scale: SIMD3<Float>(1, 3, 1), rotation: turn(0.2, SIMD3<Float>(1, 0, 0)),
                                    translation: SIMD3<Float>(0, 1, 0))
        let grand = Entity()
        grand.name = "grand"
        grand.transform = Transform(scale: SIMD3<Float>(1, 1, 1), rotation: turn(0.1, SIMD3<Float>(0, 0, 1)),
                                    translation: SIMD3<Float>(0, 0, 4))
        grand.isEnabled = false
        root.addChild(child)
        child.addChild(grand)

        print("root components \(root.components.count) has transform \(root.components.has(Transform.self)) has model \(child.components.has(ModelComponent.self))")
        print("child components \(child.components.count) model \(child.components[ModelComponent.self] != nil)")
        print("root children \(root.children.count) child children \(child.children.count) grand children \(grand.children.count)")
        print("grand enabled \(grand.isEnabled) in hierarchy \(grand.isEnabledInHierarchy) child in hierarchy \(child.isEnabledInHierarchy)")

        let copy = root.clone(recursive: true)
        print("clone names \(copy.name) \(copy.children.map { $0.name }) \(copy.children[0].children.map { $0.name })")
        print("clone distinct \(copy !== root) \(copy.children[0] !== child) \(copy.children[0].children[0] !== grand)")
        print("clone parent nil \(copy.parent == nil)")
        show("clone transform", copy.transform)
        show("clone child transform", copy.children[0].transform)
        show("clone grand transform", copy.children[0].children[0].transform)
        print("clone grand enabled \(copy.children[0].children[0].isEnabled)")
        print("clone child has model \(copy.children[0].components.has(ModelComponent.self))")
        show("clone child world position", copy.children[0].position(relativeTo: nil))
        show("clone grand world position", copy.children[0].children[0].position(relativeTo: nil))
        show("original grand world position", grand.position(relativeTo: nil))

        let shallow = child.clone(recursive: false)
        print("shallow children \(shallow.children.count) model \(shallow.components.has(ModelComponent.self))")
        let deepCopy = child.clone(recursive: true)
        print("deep children \(deepCopy.children.count)")

        let fresh = Entity()
        print("fresh components \(fresh.components.count)")
        fresh.components.set(ModelComponent(mesh: MeshResource.generateSphere(radius: 1), materials: []))
        print("after set components \(fresh.components.count) model \(fresh.components.has(ModelComponent.self))")
        fresh.components.remove(ModelComponent.self)
        print("after remove components \(fresh.components.count) model \(fresh.components.has(ModelComponent.self))")
        fresh.components[ModelComponent.self] = ModelComponent(mesh: MeshResource.generateBox(size: 2), materials: [])
        print("after subscript set \(fresh.components.count) model \(fresh.components[ModelComponent.self] != nil)")
        fresh.components[ModelComponent.self] = nil
        print("after subscript nil \(fresh.components.count)")
        fresh.components.removeAll()
        print("after removeAll \(fresh.components.count)")

        print("find grand \(root.findEntity(named: "grand")?.name ?? "-") find self \(root.findEntity(named: "root")?.name ?? "-") find none \(root.findEntity(named: "nothing") == nil)")
        print("child index \(root.children[0].name) count \(root.children.count)")
    }
}
