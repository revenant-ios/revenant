import Foundation
import simd
import RealityKit

@MainActor
struct Tree {
    let root: Entity
    let child: Entity
    let grand: Entity
    let sibling: Entity

    var nodes: [(String, Entity)] {
        [("root", root), ("child", child), ("grand", grand), ("sibling", sibling)]
    }

    init() {
        let root = Entity()
        let child = Entity()
        let grand = Entity()
        let sibling = Entity()
        root.name = "root"
        child.name = "child"
        grand.name = "grand"
        sibling.name = "sibling"
        root.transform = Transform(scale: SIMD3<Float>(2, 2, 2), rotation: turn(.pi / 2, SIMD3<Float>(0, 1, 0)),
                                   translation: SIMD3<Float>(1, 2, 3))
        child.transform = Transform(scale: SIMD3<Float>(1, 3, 1), rotation: turn(.pi / 6, SIMD3<Float>(1, 0, 0)),
                                    translation: SIMD3<Float>(0, 0, 1))
        grand.transform = Transform(scale: SIMD3<Float>(1, 1, -2), rotation: turn(.pi / 3, SIMD3<Float>(0, 0, 1)),
                                    translation: SIMD3<Float>(0.5, 0, 0))
        sibling.transform = Transform(scale: SIMD3<Float>(1, 1, 1), rotation: turn(.pi / 4, SIMD3<Float>(0, 0, 1)),
                                      translation: SIMD3<Float>(4, 0, 0))
        root.addChild(child)
        child.addChild(grand)
        root.addChild(sibling)
        self.root = root
        self.child = child
        self.grand = grand
        self.sibling = sibling
    }

    static func parentName(of name: String) -> String? {
        switch name {
        case "child", "sibling": return "root"
        case "grand": return "child"
        default: return nil
        }
    }

    func references(of node: Entity) -> [(String, Entity?)] {
        [("nil", nil), ("self", node), ("root", root), ("child", child), ("grand", grand), ("sibling", sibling)]
    }
}

@MainActor
func dump(_ label: String, _ node: Entity) {
    show("\(label) local", node.transform)
    show("\(label) world position", node.position(relativeTo: nil))
    show("\(label) world scale", node.scale(relativeTo: nil))
    show("\(label) world orientation", node.orientation(relativeTo: nil))
    show("\(label) world matrix", node.transformMatrix(relativeTo: nil))
}

@MainActor
func readNodes(_ label: String, _ tree: Tree) {
    for (name, node) in tree.nodes {
        dump("\(label) \(name)", node)
    }
}

@main
@MainActor
enum EntityRelative {
    static func main() {
        let point = SIMD3<Float>(1, -2, 0.5)
        let direction = SIMD3<Float>(0.3, 0.2, 1)
        let normal = SIMD3<Float>(0, 1, 0)
        let tree = Tree()

        print("hierarchy parent root \(tree.root.parent == nil) child \(tree.child.parent?.name ?? "-") grand \(tree.grand.parent?.name ?? "-") sibling \(tree.sibling.parent?.name ?? "-")")
        print("hierarchy children root \(tree.root.children.map { $0.name }) child \(tree.child.children.map { $0.name })")
        print("find grand \(tree.root.findEntity(named: "grand")?.name ?? "-") self \(tree.child.findEntity(named: "child")?.name ?? "-") missing \(tree.root.findEntity(named: "nothing") == nil)")
        readNodes("initial", tree)

        for (name, node) in tree.nodes {
            for (refName, reference) in tree.references(of: node) {
                show("\(name) position \(refName)", node.position(relativeTo: reference))
                show("\(name) scale \(refName)", node.scale(relativeTo: reference))
                show("\(name) orientation \(refName)", node.orientation(relativeTo: reference))
                show("\(name) matrix \(refName)", node.transformMatrix(relativeTo: reference))
                show("\(name) convert position from \(refName)", node.convert(position: point, from: reference))
                show("\(name) convert position to \(refName)", node.convert(position: point, to: reference))
                show("\(name) convert direction from \(refName)", node.convert(direction: direction, from: reference))
                show("\(name) convert direction to \(refName)", node.convert(direction: direction, to: reference))
                show("\(name) convert normal from \(refName)", node.convert(normal: normal, from: reference))
                show("\(name) convert normal to \(refName)", node.convert(normal: normal, to: reference))
                show("\(name) convert transform from \(refName)", node.convert(transform: node.transform, from: reference).matrix)
                show("\(name) convert transform to \(refName)", node.convert(transform: node.transform, to: reference).matrix)
            }
        }

        for (name, node) in tree.nodes {
            for (refName, _) in tree.references(of: node) {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.setPosition(point, relativeTo: reference)
                dump("setPosition \(name) \(refName)", target)
            }
        }

        for (name, _) in tree.nodes {
            for (refName, _) in tree.references(of: tree.root) where refName == "self" || refName == Tree.parentName(of: name) || (refName == "nil" && name != "grand") {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.setScale(SIMD3<Float>(2, 4, 8), relativeTo: reference)
                dump("setScale \(name) \(refName)", target)
            }
        }

        for (name, _) in tree.nodes {
            for (refName, _) in tree.references(of: tree.root) {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.setOrientation(turn(0.7, SIMD3<Float>(0, 0, 1)), relativeTo: reference)
                dump("setOrientation \(name) \(refName)", target)
            }
        }

        for (name, _) in tree.nodes {
            for (refName, _) in tree.references(of: tree.root) {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.setTransformMatrix(Transform(scale: SIMD3<Float>(1, 2, 1), rotation: turn(0.4, SIMD3<Float>(1, 0, 0)), translation: point).matrix, relativeTo: reference)
                dump("setTransformMatrix \(name) \(refName)", target)
            }
        }

        for (name, _) in tree.nodes {
            for (refName, _) in tree.references(of: tree.root) {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.move(to: Transform(scale: SIMD3<Float>(1, 1, 3), rotation: turn(0.2, SIMD3<Float>(0, 1, 0)), translation: point), relativeTo: reference)
                dump("move \(name) \(refName)", target)
            }
        }

        for (name, _) in tree.nodes {
            for (refName, _) in tree.references(of: tree.root) {
                let fresh = Tree()
                let target = fresh.nodes.first { $0.0 == name }!.1
                let reference = fresh.references(of: target).first { $0.0 == refName }!.1
                target.look(at: SIMD3<Float>(3, 1, -2), from: point, relativeTo: reference)
                dump("look \(name) \(refName)", target)
            }
        }

        let adopt = [true, false]
        for preserving in adopt {
            let fresh = Tree()
            let free = Entity()
            free.transform = Transform(scale: SIMD3<Float>(1, 2, 1), rotation: turn(0.5, SIMD3<Float>(0, 1, 0)), translation: point)
            fresh.grand.addChild(free, preservingWorldTransform: preserving)
            dump("addChild preserving \(preserving) free", free)
            let moved = Tree()
            moved.grand.addChild(moved.sibling, preservingWorldTransform: preserving)
            dump("addChild preserving \(preserving) sibling", moved.sibling)
            moved.sibling.removeFromParent(preservingWorldTransform: preserving)
            dump("removeFromParent preserving \(preserving) sibling", moved.sibling)
            let detached = Tree()
            detached.child.removeFromParent(preservingWorldTransform: preserving)
            dump("removeFromParent preserving \(preserving) child", detached.child)
            dump("removeFromParent preserving \(preserving) grand", detached.grand)
            let reparented = Tree()
            reparented.sibling.setParent(reparented.grand, preservingWorldTransform: preserving)
            dump("setParent preserving \(preserving) sibling", reparented.sibling)
            reparented.sibling.setParent(nil, preservingWorldTransform: preserving)
            dump("setParent nil preserving \(preserving) sibling", reparented.sibling)
        }
    }
}
