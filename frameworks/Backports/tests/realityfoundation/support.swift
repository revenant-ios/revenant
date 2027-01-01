import Foundation
import simd
import RealityKit

func rounded(_ value: Float) -> String {
    var number: Double = Double(value)
#if REVENANT_CONTROL
    number += 0.25
#endif
    let scaled: Double = (number * 1000).rounded() / 1000
    if scaled == 0 { return "0" }
    return String(format: "%.3f", scaled)
}

func show(_ label: String, _ value: Float) {
    print("\(label) \(rounded(value))")
}

func show(_ label: String, _ value: SIMD3<Float>) {
    print("\(label) \(rounded(value.x)) \(rounded(value.y)) \(rounded(value.z))")
}

func show(_ label: String, _ value: SIMD4<Float>) {
    print("\(label) \(rounded(value.x)) \(rounded(value.y)) \(rounded(value.z)) \(rounded(value.w))")
}

func show(_ label: String, _ value: simd_quatf) {
    show(label, value.vector)
}

func show(_ label: String, _ value: float4x4) {
    show("\(label).c0", value.columns.0)
    show("\(label).c1", value.columns.1)
    show("\(label).c2", value.columns.2)
    show("\(label).c3", value.columns.3)
}

func show(_ label: String, _ value: Transform) {
    show("\(label).scale", value.scale)
    show("\(label).rotation", value.rotation)
    show("\(label).translation", value.translation)
}

func show(_ label: String, _ box: BoundingBox) {
    show("\(label).min", box.min)
    show("\(label).max", box.max)
}

func turn(_ angle: Float, _ axis: SIMD3<Float>) -> simd_quatf {
    simd_quatf(angle: angle, axis: axis)
}
