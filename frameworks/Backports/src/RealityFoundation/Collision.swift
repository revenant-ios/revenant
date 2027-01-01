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

    static func faces(of points: [SIMD3<Float>]) -> [[SIMD3<Float>]] {
        guard points.count >= 4 else { return [] }
        var box = BoundingBox()
        for point in points { box.formUnion(point) }
        let eps = 1e-6 * Swift.max(1, simd_length(box.extents))
        var planes: [(normal: SIMD3<Float>, offset: Float)] = []
        for i in points.indices {
            for j in points.indices where j > i {
                for k in points.indices where k > j {
                    var normal = simd_cross(points[j] - points[i], points[k] - points[i])
                    let length = simd_length(normal)
                    if length <= eps { continue }
                    normal /= length
                    let offset = simd_dot(normal, points[i])
                    var above = false
                    var below = false
                    for point in points {
                        let distance = simd_dot(normal, point) - offset
                        if distance > eps { above = true } else if distance < -eps { below = true }
                        if above && below { break }
                    }
                    if above == below { continue }
                    if above { normal = -normal }
                    let planeOffset = above ? -offset : offset
                    if planes.contains(where: { simd_dot($0.normal, normal) > 1 - 1e-5 && abs($0.offset - planeOffset) <= eps }) { continue }
                    planes.append((normal, planeOffset))
                }
            }
        }
        return planes.map { plane in
            let coplanar = points.filter { abs(simd_dot(plane.normal, $0) - plane.offset) <= eps }
            return counterclockwise(coplanar, normal: plane.normal)
        }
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
        let (values, vectors) = eigen(tensor)
        let order = [0, 1, 2].sorted { values[$0] > values[$1] }
        var columns = order.map { vectors[$0] }
        if simd_dot(columns[0], simd_cross(columns[1], columns[2])) < 0 {
            columns[2] = -columns[2]
        }
        let basis = simd_float3x3(columns: (SIMD3<Float>(columns[0]), SIMD3<Float>(columns[1]), SIMD3<Float>(columns[2])))
        return Solid(volume: Float(volume), centre: SIMD3<Float>(centre),
                     inertia: SIMD3<Float>(Float(values[order[0]]), Float(values[order[1]]), Float(values[order[2]])),
                     orientation: simd_quatf(basis))
    }

    private static func outer(_ vector: SIMD3<Double>) -> simd_double3x3 {
        simd_double3x3(columns: (vector * vector.x, vector * vector.y, vector * vector.z))
    }

    private static func eigen(_ matrix: simd_double3x3) -> (SIMD3<Double>, [SIMD3<Double>]) {
        var a = [[matrix.columns.0.x, matrix.columns.1.x, matrix.columns.2.x],
                 [matrix.columns.0.y, matrix.columns.1.y, matrix.columns.2.y],
                 [matrix.columns.0.z, matrix.columns.1.z, matrix.columns.2.z]]
        var r: [[Double]] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        for _ in 0..<64 {
            var off = 0.0
            for i in 0..<3 { for j in 0..<3 where i != j { off += a[i][j] * a[i][j] } }
            if off < 1e-30 { break }
            for p in 0..<3 {
                for q in (p + 1)..<3 {
                    if abs(a[p][q]) <= 1e-14 * (abs(a[p][p]) + abs(a[q][q])) { continue }
                    let theta = (a[q][q] - a[p][p]) / (2 * a[p][q])
                    let t = (theta >= 0 ? 1.0 : -1.0) / (abs(theta) + (theta * theta + 1).squareRoot())
                    let c = 1 / (t * t + 1).squareRoot()
                    let s = t * c
                    for k in 0..<3 {
                        let akp = a[k][p], akq = a[k][q]
                        a[k][p] = c * akp - s * akq
                        a[k][q] = s * akp + c * akq
                    }
                    for k in 0..<3 {
                        let apk = a[p][k], aqk = a[q][k]
                        a[p][k] = c * apk - s * aqk
                        a[q][k] = s * apk + c * aqk
                    }
                    for k in 0..<3 {
                        let rkp = r[k][p], rkq = r[k][q]
                        r[k][p] = c * rkp - s * rkq
                        r[k][q] = s * rkp + c * rkq
                    }
                }
            }
        }
        let values = SIMD3<Double>(a[0][0], a[1][1], a[2][2])
        let vectors = (0..<3).map { column in SIMD3<Double>(r[0][column], r[1][column], r[2][column]) }
        return (values, vectors)
    }

    private static func counterclockwise(_ points: [SIMD3<Float>], normal: SIMD3<Float>) -> [SIMD3<Float>] {
        let helper: SIMD3<Float> = abs(normal.x) < 0.9 ? SIMD3<Float>(1, 0, 0) : SIMD3<Float>(0, 1, 0)
        let u = simd_normalize(simd_cross(normal, helper))
        let v = simd_cross(normal, u)
        let planar = points.map { (point: $0, x: simd_dot($0, u), y: simd_dot($0, v)) }
            .sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        func turn(_ o: (point: SIMD3<Float>, x: Float, y: Float), _ a: (point: SIMD3<Float>, x: Float, y: Float),
                  _ b: (point: SIMD3<Float>, x: Float, y: Float)) -> Float {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [(point: SIMD3<Float>, x: Float, y: Float)] = []
        for item in planar {
            while lower.count >= 2 && turn(lower[lower.count - 2], lower[lower.count - 1], item) <= 0 { lower.removeLast() }
            lower.append(item)
        }
        var upper: [(point: SIMD3<Float>, x: Float, y: Float)] = []
        for item in planar.reversed() {
            while upper.count >= 2 && turn(upper[upper.count - 2], upper[upper.count - 1], item) <= 0 { upper.removeLast() }
            upper.append(item)
        }
        return (lower.dropLast() + upper.dropLast()).map { $0.point }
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

