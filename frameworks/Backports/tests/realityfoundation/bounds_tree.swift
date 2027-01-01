import Foundation
import simd
import RealityKit

@main
@MainActor
enum BoundsTree {
    static func main() {
        let box = BoundingBox(min: SIMD3<Float>(-1, -2, -3), max: SIMD3<Float>(3, 2, 1))
        show("box min", box.min)
        show("box max", box.max)
        show("box center", box.center)
        show("box extents", box.extents)
        show("box bounding radius", box.boundingRadius)
        print("box empty \(box.isEmpty) default empty \(BoundingBox().isEmpty) static empty \(BoundingBox.empty.isEmpty)")
        show("default min", BoundingBox().min)
        show("default max", BoundingBox().max)
        show("static empty min", BoundingBox.empty.min)
        show("static empty max", BoundingBox.empty.max)
        show("empty extents", BoundingBox().extents)
        show("empty center", BoundingBox().center)
        show("empty radius", BoundingBox().boundingRadius)
        show("union point", box.union(SIMD3<Float>(5, -4, 0)).max)
        show("union point min", box.union(SIMD3<Float>(5, -4, 0)).min)
        show("union point inside", box.union(SIMD3<Float>(0, 0, 0)).max)
        let other = BoundingBox(min: SIMD3<Float>(2, 1, 0), max: SIMD3<Float>(6, 9, 2))
        show("union box min", box.union(other).min)
        show("union box max", box.union(other).max)
        var folded = BoundingBox()
        folded.formUnion(SIMD3<Float>(1, 5, -2))
        folded.formUnion(SIMD3<Float>(-4, 0, 7))
        show("folded min", folded.min)
        show("folded max", folded.max)
        folded.formUnion(other)
        show("folded with box min", folded.min)
        show("folded with box max", folded.max)
        print("contains inside \(box.contains(SIMD3<Float>(0, 0, 0)))")
        print("contains border \(box.contains(SIMD3<Float>(3, 2, 1)))")
        print("contains outside \(box.contains(SIMD3<Float>(3.5, 0, 0)))")
        print("contains box \(box.contains(BoundingBox(min: SIMD3<Float>(0, 0, 0), max: SIMD3<Float>(1, 1, 1))))")
        print("contains box partly \(box.contains(other))")
        print("intersects \(box.intersects(other))")
        print("intersects apart \(box.intersects(BoundingBox(min: SIMD3<Float>(10, 10, 10), max: SIMD3<Float>(11, 11, 11))))")
        print("intersects touching \(box.intersects(BoundingBox(min: SIMD3<Float>(3, 0, 0), max: SIMD3<Float>(4, 1, 1))))")
        show("distance inside", SIMD3<Float>(box.distanceSquared(toPoint: SIMD3<Float>(0, 0, 0)), 0, 0))
        show("distance outside", SIMD3<Float>(box.distanceSquared(toPoint: SIMD3<Float>(5, 4, 0)), 0, 0))
        let moved = box.transformed(by: Transform(scale: SIMD3<Float>(2, 1, -1), rotation: turn(0.6, SIMD3<Float>(0, 1, 1) / Float(2).squareRoot()), translation: SIMD3<Float>(1, 0, 2)).matrix)
        show("transformed min", moved.min)
        show("transformed max", moved.max)
        var inPlace = box
        inPlace.transform(by: Transform(scale: SIMD3<Float>(1, 3, 1), rotation: turn(0.2, SIMD3<Float>(1, 0, 0)), translation: SIMD3<Float>(0, 0, 0)).matrix)
        show("in place min", inPlace.min)
        show("in place max", inPlace.max)
        print("box equal \(box == BoundingBox(min: SIMD3<Float>(-1, -2, -3), max: SIMD3<Float>(3, 2, 1)))")
        print("box differs \(box == other)")

        let root = Entity()
        root.transform = Transform(scale: SIMD3<Float>(2, 1, 0.5), rotation: turn(0.7, SIMD3<Float>(0, 1, 0)),
                                   translation: SIMD3<Float>(1, 2, 3))
        let model = ModelEntity(mesh: MeshResource.generateBox(size: 1))
        model.transform = Transform(scale: SIMD3<Float>(1, 2, 1), rotation: turn(0.3, SIMD3<Float>(1, 0, 0)),
                                    translation: SIMD3<Float>(0, 0.5, 0))
        let sibling = ModelEntity(mesh: MeshResource.generateBox(width: 2, height: 1, depth: 0.5))
        sibling.transform = Transform(scale: SIMD3<Float>(1, 1, 1), rotation: turn(0.2, SIMD3<Float>(0, 0, 1)),
                                      translation: SIMD3<Float>(-3, 1, 0))
        let deep = ModelEntity(mesh: MeshResource.generateSphere(radius: 0.5))
        deep.transform = Transform(scale: SIMD3<Float>(1, 1, 3), rotation: turn(0.5, SIMD3<Float>(1, 1, 0) / Float(2).squareRoot()),
                                   translation: SIMD3<Float>(0, 0, 2))
        let empty = Entity()
        empty.transform = Transform(scale: SIMD3<Float>(1, 1, 1), rotation: turn(0.1, SIMD3<Float>(0, 1, 0)),
                                    translation: SIMD3<Float>(0, 4, 0))
        root.addChild(model)
        root.addChild(sibling)
        model.addChild(deep)
        root.addChild(empty)

        let references: [(String, Entity?)] = [("nil", nil), ("root", root), ("model", model), ("deep", deep), ("sibling", sibling), ("empty", empty)]
        let recursions = [true, false]
        let inactive = [false, true]
        for (refName, reference) in references {
            for recursive in recursions {
                for exclude in inactive {
                    let bounds = root.visualBounds(recursive: recursive, relativeTo: reference, excludeInactive: exclude)
                    show("root visual \(refName) recursive \(recursive) exclude \(exclude) min", bounds.min)
                    show("root visual \(refName) recursive \(recursive) exclude \(exclude) max", bounds.max)
                }
            }
            let modelBounds = model.visualBounds(recursive: true, relativeTo: reference, excludeInactive: false)
            show("model visual \(refName) min", modelBounds.min)
            show("model visual \(refName) max", modelBounds.max)
            let emptyBounds = empty.visualBounds(recursive: true, relativeTo: reference, excludeInactive: false)
            show("empty visual \(refName) min", emptyBounds.min)
            show("empty visual \(refName) max", emptyBounds.max)
        }

        deep.isEnabled = false
        let hidden = root.visualBounds(recursive: true, relativeTo: nil, excludeInactive: true)
        show("disabled excluded min", hidden.min)
        show("disabled excluded max", hidden.max)
        let shown = root.visualBounds(recursive: true, relativeTo: nil, excludeInactive: false)
        show("disabled included min", shown.min)
        show("disabled included max", shown.max)
    }
}
