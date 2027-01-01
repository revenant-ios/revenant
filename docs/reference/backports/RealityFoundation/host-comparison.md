# RealityFoundation: what is compared with Apple's RealityKit, and what is not

The Backports module `RealityFoundation` (`frameworks/Backports/src/RealityFoundation`) is the Swift module that a port
writes `import RealityKit` for, with `RealityKit` re-exporting it. Its interface was written against the SDK; its arithmetic
was not. This page records which functions are checked against Apple's framework, what the check found and fixed, and what
is still different.

## How it is checked

`frameworks/Backports/tests/realityfoundation_oracle_test.lua` runs in `xmake test -P .` as `backports/realityfoundation`.
For each client program in `frameworks/Backports/tests/realityfoundation/*.swift` it:

1. compiles the client against Apple's RealityKit from the macOS SDK;
2. compiles the same client against the module built for macOS from the sources in `frameworks/Backports/src/RealityFoundation`;
3. runs both and requires the same lines. Each value is printed rounded to three decimals, with zero printed without a sign.

A control guards the comparison: the backport build of every client is compiled again with `-D REVENANT_CONTROL`, which adds
0.25 to every printed value, and the harness requires that control to differ from Apple. `support.swift` holds the printing
helpers. `host/RealityKit.swift` is a one-line module that re-exports `RealityFoundation` for the macOS build: the real
`RealityKit` imports UIKit and does not build for macOS.

The macOS build is not a device build. The armv7 check is separate (below).

## The clients and what they compare

| Client | Functions compared | Lines |
|---|---|---|
| `entity_relative.swift` | hierarchy and children; `position`, `scale`, `orientation`, `transformMatrix` read relative to nil, self, root, child, grandchild and sibling; `convert` of position, direction, normal and transform to and from each reference; `setPosition`, `setOrientation`, `setTransformMatrix`, `move(to:)`, `look(at:from:)` for each reference; `addChild`, `setParent` and `removeFromParent` with and without `preservingWorldTransform` | 1987 |
| `transform_matrix.swift` | `Transform.matrix` and `Transform(matrix:)` round trips, the `matrix` setter, non-uniform, negative and mirrored scale, a sheared matrix, `Transform(pitch:yaw:roll:)`, equality | 159 |
| `bounds_tree.swift` | every `BoundingBox` member Apple declares; `visualBounds(recursive:relativeTo:excludeInactive:)` of a tree with box and sphere models, for reference nil, the root, a model, a grandchild, a sibling and an empty entity, recursive and not, and with a disabled entity excluded and included | 114 |
| `mesh_bounds.swift` | `MeshResource.bounds` of the box (sizes as scalars and vectors, corner radius, split faces), plane, sphere, cylinder and cone generators | 26 |
| `clone_components.swift` | `clone(recursive:)`, `components` count, `has`, `set`, `remove`, subscript and `removeAll`, `children`, `findEntity(named:)`, `isEnabled` and `isEnabledInHierarchy` | 31 |
| `collision_shapes.swift` | `ShapeResource.bounds` of box, sphere, capsule and convex shapes, and with `offsetBy` by translation, by rotation and by both | 19 |
| `physics_mass.swift` | `PhysicsMassProperties(shape:mass:)` and `(shape:density:)`: mass, inertia, centre of mass and orientation of box, sphere, capsule, a tetrahedral convex shape, a cube with an interior point and a point on a face, and an offset box; the default value | 38 |

## What the check fixed

- **Entity spaces.** Reads with nil returned the local value, and a read relative to the entity itself returned the world
  matrix instead of the identity. Writes ignored the position they were given when a reference was set, and did not go
  through the parent's inverse. Now a read relative to a reference is the reference's inverse times the entity's world
  matrix; a write takes its value in the reference's space and stores the local value.
- **Hierarchy moves.** `addChild`, `setParent` and `removeFromParent` with `preservingWorldTransform` multiplied by the
  root instead of the new parent, and removing an entity multiplied its world matrix by the root's.
- **Normals and transforms.** `convert(normal:)` now uses the inverse transpose of the point conversion. `convert(transform:)`
  to and from nil goes through the entity's world matrix.
- **Transform decomposition.** A matrix with a negative determinant keeps the sign in the scale, and its rotation is
  Gram-Schmidt over the columns with the first two columns signed, as Apple's is. Before, the sign was lost.
- **setScale.** It multiplies the local scale and takes the scale of the rebuilt matrix; the rotation and translation stay.
- **Look at.** `look(at:from:upVector:relativeTo:)` keeps the scale and sets the rotation and the position.
- **BoundingBox.** The members Apple declares: an empty box with infinite corners, `empty`, `isEmpty`, `center` and `extents`
  zero when empty, `boundingRadius`, `union` and `formUnion` for points and boxes, `contains` and `intersects` with inclusive
  edges, `distanceSquared(toPoint:)`, `transformed(by:)`, `transform(by:)`, `Hashable`. The members Apple does not declare are
  gone from the public surface.
- **visualBounds.** It is the union of the model bounds of the entities it covers, each transformed by its matrix relative to
  the reference. An entity without a model adds nothing; an entity with no scene is inactive for `excludeInactive`. The unit
  box an entity used to contribute is gone, and so are the `visualBounds` properties Apple does not declare.
- **Box generator.** The two X faces had a zero right axis, so each collapsed to one point. They now span Y and Z.
- **Models.** Setting a model no longer adds a collision component.
- **Shape bounds.** `ShapeResource.bounds` ignored the offset. It is now the bounds of the shape's geometry under its offset.
  A sphere and a capsule about its own axis keep their bounds under rotation, as Apple's do.
- **Convex shapes.** `ConvexHull` was a stub whose hull was the bounding box corners and whose volume was the box volume. It
  now computes the hull faces from the points, the volume, the centre of mass, the inertia tensor and its principal frame.
- **Capsule mass.** A capsule has the mass and inertia of a box with half extents (radius, half height, radius), as Apple's.

## Still different, and how they are kept out of the check

- **setScale against references that are not the entity's parent, self or nil.** Apple's result for a child, a grandchild or a
  sibling of the entity, and for a grandchild against nil, is not reproduced by the rule that matches the other cases (8 of
  the 24 reference pairs differ). `entity_relative.swift` checks setScale only against self, the parent, and nil for the
  entity kinds that match.
- **Non-unit quaternions in a hierarchy.** Apple composes a world matrix from a quaternion that is not unit length with a
  formula that differs from `simd_float3x3(quaternion)`, which the local `Transform.matrix` uses and which matches Apple.
  `bounds_tree.swift` normalises its axes, so the check does not include this case.
- **Zero scale.** `Transform(matrix:)` of a matrix with a zero column gives a NaN rotation here. Apple gives the identity
  rotation and negative scales, and that rule is not reproduced. The Transform client leaves the case out.
- **Vertex data.** `MeshResource.contents` (models, parts, positions, normals, texture coordinates, indices) is not in the
  interface, so the mesh check compares bounds only. Bounds do not show a degenerate face, so the X-face fix is not verified
  against Apple's vertex order or winding.
- **Corner radius.** `generateBox` accepts `cornerRadius` and does not round the box. The bounds of a rounded box match Apple's
  because the corner radius does not change them; the surface does.
- **Large convex hulls.** Apple's hull has at most 255 faces and is made simpler beyond that: an ellipsoid of 129 points keeps
  its volume, one of 200 loses 2.8 percent and one of 1000 4.7 percent against the exact hull. Ours stays exact, so its mass and
  volume are larger there.
- **Not compared at all.** Ray and convex casts (`Simulation.swift`), animation timing and blending (`Animation.swift`),
  queries (`Query.swift`), physics bodies and joints beyond the mass properties (`Physics.swift`), particles, inverse
  kinematics, materials, and the anchoring and synchronisation components. Casts and physics need a scene, and animation
  playback needs the scene timebase; a host run without a scene cannot show their values, so they are open.

## The armv7 check

`frameworks/Backports/src/RealityFoundation` and `frameworks/Backports/src/RealityKit` typecheck for armv7 iOS 6.0 against the
SDK and the Swift runtime of the package store, with `-typecheck` and the lowered overlay. The check ran outside xmake, with
the paths of the sibling store. It does not run the programs, and it does not build the packages; `packages/r/realityfoundation`
and `packages/r/realitykit` build them on the device path.

## The convex hull

The faces are found by walking from face to face over their shared edges, so the cost grows with the number of points times the
number of faces. On the Mac 200 points take 0.7 ms (58 ms when every triple of points was tested), 325 points 0.7 ms (340 ms), and
2145 points 16 ms. Points closer than the tolerance count as one, and faces are told apart by their corners: the hull of a round
200-point shape had lost 12 faces and 3 percent of its volume before. The time on a device is not measured.

The principal axes of inertia are reached by rotating from the body's own axes, as Apple's are, so a body already aligned keeps
the identity orientation and its moments stay in the order x, y, z.
