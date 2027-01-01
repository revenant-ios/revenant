import Foundation
import simd
import RealityKit

@main
@MainActor
enum MeshBounds {
    static func main() {
        let boxes: [(String, MeshResource)] = [
            ("box size 1", MeshResource.generateBox(size: 1)),
            ("box size vector 0.5 1 2", MeshResource.generateBox(size: SIMD3<Float>(0.5, 1, 2))),
            ("box width height depth 2 3 4", MeshResource.generateBox(width: 2, height: 3, depth: 4)),
            ("box size 2 corner 0.3", MeshResource.generateBox(size: 2, cornerRadius: 0.3)),
            ("box size vector corner 0.2", MeshResource.generateBox(size: SIMD3<Float>(1, 2, 3), cornerRadius: 0.2)),
            ("box split faces", MeshResource.generateBox(width: 1, height: 2, depth: 3, cornerRadius: 0, splitFaces: true)),
            ("box thin", MeshResource.generateBox(width: 0.25, height: 0.5, depth: 8)),
        ]
        for (name, mesh) in boxes {
            show("\(name) min", mesh.bounds.min)
            show("\(name) max", mesh.bounds.max)
        }

        let planes: [(String, MeshResource)] = [
            ("plane width height 2 3", MeshResource.generatePlane(width: 2, height: 3)),
            ("plane width depth 2 3", MeshResource.generatePlane(width: 2, depth: 3)),
            ("plane corner radius", MeshResource.generatePlane(width: 2, height: 3, cornerRadius: 0.5)),
        ]
        for (name, mesh) in planes {
            show("\(name) min", mesh.bounds.min)
            show("\(name) max", mesh.bounds.max)
        }

        let round: [(String, MeshResource)] = [
            ("sphere radius 1.5", MeshResource.generateSphere(radius: 1.5)),
            ("cylinder height 2 radius 0.5", MeshResource.generateCylinder(height: 2, radius: 0.5)),
            ("cone height 3 radius 1", MeshResource.generateCone(height: 3, radius: 1)),
        ]
        for (name, mesh) in round {
            show("\(name) min", mesh.bounds.min)
            show("\(name) max", mesh.bounds.max)
        }
    }
}
