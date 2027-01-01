import simd
import Foundation

public struct CollisionGroup: OptionSet, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public static let `default` = CollisionGroup(rawValue: 1)
    public static let all = CollisionGroup(rawValue: .max)
    public static let sceneUnderstanding = CollisionGroup(rawValue: 1 << 1)
}

public struct CollisionFilter: Equatable {
    public var group: CollisionGroup
    public var mask: CollisionGroup

    public init(group: CollisionGroup, mask: CollisionGroup) {
        self.group = group
        self.mask = mask
    }

    public static let `default` = CollisionFilter(group: .default, mask: .all)
    public static let sensor = CollisionFilter(group: .all, mask: .all)

    public func meets(_ other: CollisionFilter) -> Bool {
        (mask.contains(other.group) || other.mask.contains(group)) && group != .all
    }
}

public enum PhysicsShape {
    case box(halfExtents: SIMD3<Float>)
    case sphere(radius: Float)
    case capsule(radius: Float, halfHeight: Float)
    case convex(points: [SIMD3<Float>])

    public var bounds: BoundingBox {
        switch self {
        case .box(let halfExtents):
            return BoundingBox(min: -halfExtents, max: halfExtents)
        case .sphere(let radius):
            return BoundingBox(min: SIMD3<Float>(repeating: -radius), max: SIMD3<Float>(repeating: radius))
        case .capsule(let radius, let halfHeight):
            return BoundingBox(min: SIMD3<Float>(-radius, -halfHeight, -radius), max: SIMD3<Float>(radius, halfHeight, radius))
        case .convex(let points):
            var box = BoundingBox()
            for point in points { box.extend(with: point) }
            return box
        }
    }

    public var volume: Float {
        switch self {
        case .box(let halfExtents):
            return 8 * halfExtents.x * halfExtents.y * halfExtents.z
        case .sphere(let radius):
            return (4.0 / 3.0) * Float.pi * radius * radius * radius
        case .capsule(let radius, let halfHeight):
            return 8 * radius * radius * halfHeight
        case .convex(let points):
            return ConvexHull.solid(of: points, mass: 1).volume
        }
    }

    public func inertia(forMass mass: Float) -> SIMD3<Float> {
        massFrame(mass: mass).inertia
    }

    func massFrame(mass: Float) -> (inertia: SIMD3<Float>, position: SIMD3<Float>, orientation: simd_quatf) {
        let identity = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        switch self {
        case .box(let halfExtents):
            return (PhysicsShape.boxInertia(mass: mass, halfExtents: halfExtents), .zero, identity)
        case .sphere(let radius):
            return (SIMD3<Float>(repeating: 0.4 * mass * radius * radius), .zero, identity)
        case .capsule(let radius, let halfHeight):
            return (PhysicsShape.boxInertia(mass: mass, halfExtents: SIMD3<Float>(radius, halfHeight, radius)), .zero, identity)
        case .convex(let points):
            let solid = ConvexHull.solid(of: points, mass: mass)
            return (solid.inertia, solid.centre, solid.orientation)
        }
    }

    private static func boxInertia(mass: Float, halfExtents: SIMD3<Float>) -> SIMD3<Float> {
        let (a, b, c) = (2 * halfExtents.x, 2 * halfExtents.y, 2 * halfExtents.z)
        return SIMD3<Float>(mass / 12 * (b * b + c * c), mass / 12 * (a * a + c * c), mass / 12 * (a * a + b * b))
    }

    public var boxCorners: [SIMD3<Float>] { bounds.corners }

    func bounds(transformedBy matrix: float4x4) -> BoundingBox {
        switch self {
        case .box(let halfExtents):
            return BoundingBox(min: -halfExtents, max: halfExtents).transformed(by: matrix)
        case .sphere(let radius):
            let centre = SIMD3<Float>(matrix.columns.3.x, matrix.columns.3.y, matrix.columns.3.z)
            return BoundingBox(min: centre - radius, max: centre + radius)
        case .capsule(let radius, let halfHeight):
            let segment = Swift.max(halfHeight - radius, 0)
            var ends = BoundingBox()
            for end in [SIMD3<Float>(0, -segment, 0), SIMD3<Float>(0, segment, 0)] {
                let placed = matrix * SIMD4<Float>(end, 1)
                ends.formUnion(SIMD3<Float>(placed.x, placed.y, placed.z))
            }
            return BoundingBox(min: ends.min - radius, max: ends.max + radius)
        case .convex(let points):
            var box = BoundingBox()
            for point in points {
                let placed = matrix * SIMD4<Float>(point, 1)
                box.formUnion(SIMD3<Float>(placed.x, placed.y, placed.z))
            }
            return box
        }
    }
}

@MainActor
open class ShapeResource {
    public let shape: PhysicsShape
    public let offset: simd_quatf
    public let offsetTranslation: SIMD3<Float>

    public init(shape: PhysicsShape, offset: simd_quatf, offsetTranslation: SIMD3<Float>) {
        self.shape = shape
        self.offset = offset
        self.offsetTranslation = offsetTranslation
    }

    public var bounds: BoundingBox {
        shape.bounds(transformedBy: Transform(rotation: offset, translation: offsetTranslation).matrix)
    }

    public func offsetBy(rotation: simd_quatf) -> ShapeResource {
        ShapeResource(shape: shape, offset: offset * rotation, offsetTranslation: offsetTranslation)
    }

    public func offsetBy(translation: SIMD3<Float>) -> ShapeResource {
        ShapeResource(shape: shape, offset: offset, offsetTranslation: offsetTranslation + translation)
    }

    public func offsetBy(rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
                         translation: SIMD3<Float> = SIMD3<Float>()) -> ShapeResource {
        ShapeResource(shape: shape, offset: offset * rotation, offsetTranslation: offsetTranslation + translation)
    }

    public static func __makeShapeResource(_ shapes: [ShapeResource]) -> ShapeResource {
        var box = BoundingBox()
        for shape in shapes { box.extend(with: shape.shape.bounds.min); box.extend(with: shape.shape.bounds.max) }
        let half = (box.max - box.min) / 2
        return ShapeResource(shape: .box(halfExtents: half), offset: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
                             offsetTranslation: (box.min + box.max) / 2)
    }

    public static func generateBox(size: SIMD3<Float>) -> ShapeResource {
        ShapeResource(shape: .box(halfExtents: size / 2), offset: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
                      offsetTranslation: .zero)
    }

    public static func generateBox(width: Float, height: Float, depth: Float) -> ShapeResource {
        generateBox(size: SIMD3<Float>(width, height, depth))
    }

    public static func generateSphere(radius: Float) -> ShapeResource {
        ShapeResource(shape: .sphere(radius: radius), offset: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), offsetTranslation: .zero)
    }

    public static func generateCapsule(height: Float, radius: Float) -> ShapeResource {
        ShapeResource(shape: .capsule(radius: radius, halfHeight: height / 2),
                      offset: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), offsetTranslation: .zero)
    }

    public static func generateConvex(from points: [SIMD3<Float>]) -> ShapeResource {
        ShapeResource(shape: .convex(points: ConvexHull.vertices(of: points)),
                      offset: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), offsetTranslation: .zero)
    }
}

extension ShapeResource: Hashable {
    nonisolated public static func == (lhs: ShapeResource, rhs: ShapeResource) -> Bool { lhs === rhs }

    nonisolated public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

enum ConvexHull {
    struct Solid {
        let volume: Float
        let centre: SIMD3<Float>
        let inertia: SIMD3<Float>
        let orientation: simd_quatf
    }

    private struct Plane {
        var normal: SIMD3<Double>
        var offset: Double

        func distance(to point: SIMD3<Double>) -> Double { simd_dot(normal, point) - offset }
    }

    private struct Edge: Hashable {
        let start: Int
        let end: Int
    }

    static func faces(of points: [SIMD3<Float>]) -> [[SIMD3<Float>]] {
        var box = BoundingBox()
        for point in points { box.formUnion(point) }
        let eps = 1e-6 * Double(Swift.max(1, simd_length(box.extents)))
        var distinct: [SIMD3<Float>] = []
        var cloud: [SIMD3<Double>] = []
        for point in points {
            let precise = SIMD3<Double>(point)
            if cloud.contains(where: { simd_distance_squared($0, precise) <= eps * eps }) { continue }
            distinct.append(point)
            cloud.append(precise)
        }
        guard cloud.count >= 4 else { return [] }
        guard let first = firstPlane(of: cloud, eps: eps),
              cloud.contains(where: { first.distance(to: $0) < -eps }) else { return [] }
        var planes = [first]
        var polygons = [boundary(of: cloud, on: first, eps: eps)]
        var walked = Set<Edge>()
        var visited = 0
        while visited < polygons.count {
            let polygon = polygons[visited]
            visited += 1
            let edges = polygon.indices.map { Edge(start: polygon[$0], end: polygon[($0 + 1) % polygon.count]) }
            walked.formUnion(edges)
            for edge in edges where !walked.contains(Edge(start: edge.end, end: edge.start)) {
                guard let next = pivot(from: cloud[edge.end], to: cloud[edge.start], over: cloud, eps: eps) else { continue }
                let known = planes.indices.contains { index in
                    simd_dot(planes[index].normal, next.normal) > 1 - 1e-5
                        && polygons[index].allSatisfy { abs(next.distance(to: cloud[$0])) <= eps }
                }
                if known { continue }
                polygons.append(boundary(of: cloud, on: next, eps: eps))
                planes.append(next)
            }
        }
        return polygons.map { polygon in polygon.map { distinct[$0] } }
    }

    private static func firstPlane(of cloud: [SIMD3<Double>], eps: Double) -> Plane? {
        guard let corner = cloud.min(by: { ($0.x, $0.y, $0.z) < ($1.x, $1.y, $1.z) }),
              let leaning = pivot(from: corner, to: corner + SIMD3<Double>(0, 1, 0), over: cloud, eps: eps) else { return nil }
        let touching = boundary(of: cloud, on: leaning, eps: eps)
        if touching.count >= 3 { return leaning }
        guard touching.count == 2 else { return nil }
        return pivot(from: cloud[touching[0]], to: cloud[touching[1]], over: cloud, eps: eps)
    }

    private static func pivot(from start: SIMD3<Double>, to end: SIMD3<Double>, over cloud: [SIMD3<Double>], eps: Double) -> Plane? {
        func plane(through point: SIMD3<Double>) -> (plane: Plane, reach: Double)? {
            let normal = simd_cross(end - start, point - start)
            let length = simd_length(normal)
            guard length > eps else { return nil }
            return (Plane(normal: normal / length, offset: simd_dot(normal / length, start)), length)
        }
        var best: (plane: Plane, reach: Double)?
        for point in cloud {
            guard let current = best else {
                best = plane(through: point)
                continue
            }
            if current.plane.distance(to: point) > eps, let higher = plane(through: point) { best = higher }
        }
        guard let found = best else { return nil }
        var widest = found
        for point in cloud where abs(found.plane.distance(to: point)) <= eps {
            if let candidate = plane(through: point), candidate.reach > widest.reach { widest = candidate }
        }
        return widest.plane
    }

    static func vertices(of points: [SIMD3<Float>]) -> [SIMD3<Float>] {
        var found: [SIMD3<Float>] = []
        for polygon in faces(of: points) {
            for point in polygon where !found.contains(point) {
                found.append(point)
            }
        }
        return found
    }

    static func solid(of points: [SIMD3<Float>], mass: Float) -> Solid {
        var volume = 0.0
        var moment = SIMD3<Double>.zero
        var second = simd_double3x3(columns: (.zero, .zero, .zero))
        for polygon in faces(of: points) where polygon.count >= 3 {
            let corners = polygon.map { SIMD3<Double>($0) }
            for index in 1..<(corners.count - 1) {
                let a = corners[0], b = corners[index], c = corners[index + 1]
                let tetra = simd_dot(a, simd_cross(b, c)) / 6
                let sum = a + b + c
                volume += tetra
                moment += tetra * sum / 4
                second += (tetra / 20) * (outer(a) + outer(b) + outer(c) + outer(sum))
            }
        }
        guard volume != 0 else {
            return Solid(volume: 0, centre: .zero, inertia: .zero, orientation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1))
        }
        let centre = moment / volume
        let covariance = second - volume * outer(centre)
        let trace = covariance.columns.0.x + covariance.columns.1.y + covariance.columns.2.z
        let tensor = (Double(mass) / volume) * (simd_double3x3(diagonal: SIMD3<Double>(repeating: trace)) - covariance)
        let (values, orientation) = principalFrame(of: tensor)
        return Solid(volume: Float(volume), centre: SIMD3<Float>(centre), inertia: SIMD3<Float>(values),
                     orientation: simd_quatf(vector: SIMD4<Float>(orientation.vector)))
    }

    private static func outer(_ vector: SIMD3<Double>) -> simd_double3x3 {
        simd_double3x3(columns: (vector * vector.x, vector * vector.y, vector * vector.z))
    }

    private static func principalFrame(of tensor: simd_double3x3) -> (values: SIMD3<Double>, orientation: simd_quatd) {
        var orientation = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
        var turned = tensor
        for _ in 0..<32 {
            let axes = simd_double3x3(orientation)
            turned = axes.transpose * tensor * axes
            let coupling = SIMD3<Double>(abs(turned[1][2]), abs(turned[0][2]), abs(turned[0][1]))
            let axis = coupling.x > coupling.y && coupling.x > coupling.z ? 0 : coupling.y > coupling.z ? 1 : 2
            let first = (axis + 1) % 3, second = (axis + 2) % 3
            let scale = abs(turned[first][first]) + abs(turned[second][second])
            if coupling[axis] <= 1e-14 * scale { break }
            let cotangent = (turned[first][first] - turned[second][second]) / (2 * turned[first][second])
            let tangent = (cotangent < 0 ? -1.0 : 1.0) / (abs(cotangent) + (cotangent * cotangent + 1).squareRoot())
            var direction = SIMD3<Double>.zero
            direction[axis] = 1
            orientation = simd_normalize(orientation * simd_quatd(angle: atan(tangent), axis: direction))
        }
        return (SIMD3<Double>(turned[0][0], turned[1][1], turned[2][2]), orientation)
    }

    private static func boundary(of cloud: [SIMD3<Double>], on plane: Plane, eps: Double) -> [Int] {
        let helper = abs(plane.normal.x) < 0.9 ? SIMD3<Double>(1, 0, 0) : SIMD3<Double>(0, 1, 0)
        let u = simd_normalize(simd_cross(plane.normal, helper))
        let v = simd_cross(plane.normal, u)
        let planar = cloud.indices.filter { abs(plane.distance(to: cloud[$0])) <= eps }
            .map { (index: $0, x: simd_dot(cloud[$0], u), y: simd_dot(cloud[$0], v)) }
            .sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        func chain(_ items: [(index: Int, x: Double, y: Double)]) -> [Int] {
            var kept: [(index: Int, x: Double, y: Double)] = []
            for item in items {
                while kept.count >= 2 {
                    let o = kept[kept.count - 2], a = kept[kept.count - 1]
                    let reach = ((item.x - o.x) * (item.x - o.x) + (item.y - o.y) * (item.y - o.y)).squareRoot()
                    if (a.x - o.x) * (item.y - o.y) - (a.y - o.y) * (item.x - o.x) > eps * reach { break }
                    kept.removeLast()
                }
                kept.append(item)
            }
            return kept.dropLast().map { $0.index }
        }
        return planar.count < 2 ? planar.map { $0.index } : chain(planar) + chain(planar.reversed())
    }
}

@frozen public struct CollisionComponent: Component, Equatable {
    public enum Mode: Hashable {
        case `default`
        case trigger
    }

    public var shapes: [ShapeResource]
    public var mode: Mode
    public var filter: CollisionFilter

    public init(shapes: [ShapeResource], mode: Mode = .default, filter: CollisionFilter = .default) {
        self.shapes = shapes
        self.mode = mode
        self.filter = filter
    }

    public static func == (a: CollisionComponent, b: CollisionComponent) -> Bool {
        a.mode == b.mode && a.filter == b.filter && a.shapes.count == b.shapes.count
            && zip(a.shapes, b.shapes).allSatisfy { $0 === $1 }
    }
}

@MainActor
extension HasCollision {
    public var collision: CollisionComponent? {
        get { coreEntity.component(of: CollisionComponent.self) }
        set {
            if let newValue {
                coreEntity.setComponent(newValue)
            } else {
                coreEntity.removeComponent(of: CollisionComponent.self)
            }
        }
    }
}

