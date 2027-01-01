import Foundation
import simd
import RealityKit

@main
@MainActor
enum TransformMatrix {
    static func main() {
        let axis = SIMD3<Float>(0.3, -0.5, 0.8)
        let samples: [(String, Transform)] = [
            ("identity", Transform()),
            ("translation", Transform(scale: SIMD3<Float>(1, 1, 1), rotation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), translation: SIMD3<Float>(1, -2, 3))),
            ("uniform", Transform(scale: SIMD3<Float>(2, 2, 2), rotation: turn(0.9, axis), translation: SIMD3<Float>(0.5, 0, -1))),
            ("non-uniform", Transform(scale: SIMD3<Float>(1, 3, 0.5), rotation: turn(0.4, SIMD3<Float>(0, 0, 1)), translation: SIMD3<Float>(0, 1, 0))),
            ("negative one", Transform(scale: SIMD3<Float>(-1, 1, 1), rotation: turn(0.3, SIMD3<Float>(0, 1, 0)), translation: SIMD3<Float>(2, 0, 0))),
            ("negative two", Transform(scale: SIMD3<Float>(1, -2, 3), rotation: turn(1.1, axis), translation: SIMD3<Float>(-1, 4, 0))),
            ("all negative", Transform(scale: SIMD3<Float>(-1, -2, -3), rotation: turn(0.6, SIMD3<Float>(1, 0, 0)), translation: SIMD3<Float>(0, 0, 0))),
        ]

        for (name, transform) in samples {
            show("\(name) matrix", transform.matrix)
            let back = Transform(matrix: transform.matrix)
            show("\(name) round trip", back)
            show("\(name) round trip matrix", back.matrix)
            var assigned = Transform()
            assigned.matrix = transform.matrix
            show("\(name) assigned", assigned)
        }

        let sheared = float4x4(columns: (SIMD4<Float>(1, 0, 0, 0), SIMD4<Float>(0.5, 1, 0, 0),
                                         SIMD4<Float>(0, 0, 2, 0), SIMD4<Float>(3, 4, 5, 1)))
        show("sheared decomposed", Transform(matrix: sheared))
        show("sheared matrix", Transform(matrix: sheared).matrix)

        let euler: [(Float, Float, Float)] = [(0, 0, 0), (0.5, 0, 0), (0, 0.5, 0), (0, 0, 0.5),
                                              (0.4, -0.7, 1.2), (-1.0, 2.0, -0.3), (3.0, 0.1, 0.2)]
        for (pitch, yaw, roll) in euler {
            let made = Transform(pitch: pitch, yaw: yaw, roll: roll)
            show("euler \(pitch) \(yaw) \(roll) rotation", made.rotation)
            show("euler \(pitch) \(yaw) \(roll) scale", made.scale)
            show("euler \(pitch) \(yaw) \(roll) translation", made.translation)
            show("euler \(pitch) \(yaw) \(roll) matrix", made.matrix)
        }

        show("default init", Transform(scale: SIMD3<Float>(1, 1, 1)))
        print("identity equal \(Transform() == Transform.identity)")
        print("distinct equal \(Transform(translation: SIMD3<Float>(1, 0, 0)) == Transform())")
    }
}
