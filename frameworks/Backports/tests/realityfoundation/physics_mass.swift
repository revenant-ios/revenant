import Foundation
import simd
import RealityKit

@main
@MainActor
enum PhysicsMass {
    static func main() {
        let shapes: [(String, ShapeResource)] = [
            ("box", ShapeResource.generateBox(size: SIMD3<Float>(1, 2, 3))),
            ("sphere", ShapeResource.generateSphere(radius: 1.5)),
            ("capsule", ShapeResource.generateCapsule(height: 2, radius: 0.5)),
            ("convex", ShapeResource.generateConvex(from: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(2, 0, 0),
                                                            SIMD3<Float>(0, 3, 0), SIMD3<Float>(0, 0, 4)])),
            ("offset box", ShapeResource.generateBox(size: SIMD3<Float>(1, 2, 3)).offsetBy(translation: SIMD3<Float>(0, 1, 0))),
            ("convex cube", ShapeResource.generateConvex(from: [SIMD3<Float>(-1, -1, -1), SIMD3<Float>(1, -1, -1), SIMD3<Float>(-1, 1, -1),
                                                               SIMD3<Float>(1, 1, -1), SIMD3<Float>(-1, -1, 1), SIMD3<Float>(1, -1, 1),
                                                               SIMD3<Float>(-1, 1, 1), SIMD3<Float>(1, 1, 1), SIMD3<Float>(0, 0, 0),
                                                               SIMD3<Float>(0, -1, 0.5)])),
        ]
        for (name, shape) in shapes {
            let byMass = PhysicsMassProperties(shape: shape, mass: 2)
            print("\(name) mass \(rounded(byMass.mass))")
            show("\(name) inertia", byMass.inertia)
            show("\(name) centre", byMass.centerOfMass.position)
            show("\(name) centre orientation", byMass.centerOfMass.orientation)
            let byDensity = PhysicsMassProperties(shape: shape, density: 1.5)
            print("\(name) density mass \(rounded(byDensity.mass))")
            show("\(name) density inertia", byDensity.inertia)
        }
        let defaults = PhysicsMassProperties()
        print("default mass \(rounded(defaults.mass)) equal \(PhysicsMassProperties.default == defaults)")
        show("default inertia", defaults.inertia)
    }
}
