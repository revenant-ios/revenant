import Foundation
import simd
import RealityKit

@main
@MainActor
enum CollisionShapes {
    static func main() {
        let shapes: [(String, ShapeResource)] = [
            ("box size", ShapeResource.generateBox(size: SIMD3<Float>(1, 2, 3))),
            ("box width", ShapeResource.generateBox(width: 0.5, height: 1, depth: 4)),
            ("sphere", ShapeResource.generateSphere(radius: 1.5)),
            ("capsule", ShapeResource.generateCapsule(height: 2, radius: 0.5)),
            ("convex", ShapeResource.generateConvex(from: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(2, 0, 0),
                                                            SIMD3<Float>(0, 3, 0), SIMD3<Float>(0.5, 0.5, 4),
                                                            SIMD3<Float>(0.2, 0.2, 0.2)])),
        ]
        for (name, shape) in shapes {
            show("\(name) bounds min", shape.bounds.min)
            show("\(name) bounds max", shape.bounds.max)
        }

        let moved = ShapeResource.generateBox(size: SIMD3<Float>(1, 2, 3)).offsetBy(translation: SIMD3<Float>(1, -1, 2))
        show("offset translation min", moved.bounds.min)
        show("offset translation max", moved.bounds.max)

        let turned = ShapeResource.generateBox(size: SIMD3<Float>(1, 2, 3)).offsetBy(rotation: turn(0.5, SIMD3<Float>(0, 0, 1)))
        show("offset rotation min", turned.bounds.min)
        show("offset rotation max", turned.bounds.max)

        let both = ShapeResource.generateSphere(radius: 1).offsetBy(rotation: turn(0.3, SIMD3<Float>(1, 0, 0)),
                                                                    translation: SIMD3<Float>(0, 2, 0))
        show("offset both min", both.bounds.min)
        show("offset both max", both.bounds.max)

        let capsuleBox = ShapeResource.generateCapsule(height: 2, radius: 0.5).offsetBy(rotation: turn(0.7, SIMD3<Float>(0, 1, 0)))
        show("capsule rotated min", capsuleBox.bounds.min)
        show("capsule rotated max", capsuleBox.bounds.max)

        print("shape equal same \(shapes[0].1 == shapes[0].1)")
    }
}
