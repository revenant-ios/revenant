# SpriteKit on iOS 6

The SpriteKit framework is absent from the iOS 6.1.3 image (checked by export name), so the backport supplies the whole
framework. The value classes `SKRange`, `SKConstraint`, `SKReachConstraints` and `SKRegion` are in
`frameworks/Backports/src/SpriteKit/` (`SKRange8.m`, `SKConstraint8.m`, `SKReachConstraints8.m`, `SKRegion8.m`).

## What each class does

- `SKRange`: the limits of a range, with the six factory methods of the framework. A plain `init` and
  `rangeWithNoLimits` give the whole double range, `-CGFLOAT_MAX` to `CGFLOAT_MAX`; a lower or upper limit alone leaves the
  other end at that extreme; a constant value and a value with a variance give the matching limits. The class copies and
  codes its two limits. Equality is identity.
- `SKReachConstraints`: the lower and upper angle limits. A plain `init` gives 0 and 2π. Copy is not part of its protocols.
  Nothing reads the limits yet (see below).
- `SKRegion`: a region is a tree of shapes and operations, and `containsPoint:` computes the answer from that tree. A
  path region holds a copy of the path and tests it with `CGPathContainsPoint`. A radius region is a circle path. A size
  region is the open rectangle centred on the origin. `infiniteRegion` contains every point. The inverse, union,
  difference and intersection are computed from their operands. A radius of zero or less gives the infinite region.
- `SKConstraint`: its kind, ranges, point and target node, with `enabled` and `referenceNode`. The frame applies it
  (below).

## Constraints act each frame

`SKNode.constraints` holds the constraints of a node. Each frame, after physics and before `didApplyConstraints`, the
scene walks its tree (a node before its children) and applies each enabled constraint of a node in array order, each
seeing the result of the one before. The rules, measured against the macOS framework:

- Position (`positionX`, `positionY`, `positionXY`): the local position is clamped in the parent's space. With a
  `referenceNode`, the position is clamped in that node's space, with its full transform (rotation, scale and the chain
  of parents included).
- Distance (`distance:toNode:`, `toPoint:`, `toPoint:inNode:`): the distance to the target is measured in the parent's
  space, and the node moves along the line from the target to the nearest allowed distance. A target node is converted
  from scene space into the parent's space; a point given `inNode:` is converted from that node's space first; a plain
  point is already in the parent's space. The reference node has no effect on distance.
- Rotation (`zRotation:`): the local zRotation is clamped to the range.
- Orientation (`orientToNode:`, `orientToPoint:`, `orientToPoint:inNode:`): the angle from the node to the target, in the
  parent's space, is wrapped into [-π/2, 3π/2), and the zRotation is clamped to the range of offsets around that angle.
  The reference node has no effect.

## Checked against macOS

`frameworks/Backports/tests/spritekit_constraints_test.lua` builds one node tree in
`tests/SpriteKit/constraints_frame_main.m` and runs it with the macOS framework (`SKRenderer` `updateAtTime:`, which
performs the frame). The backport applies its evaluation to the same macOS nodes. The output must agree: 55 frames, to
1e-5, the single-precision rounding SpriteKit uses for positions.

`frameworks/Backports/tests/spritekit_values_test.lua` runs `tests/SpriteKit/value_classes_main.m` against the macOS
framework and the backport: 123 lines agree. These cover the range factories, the region shapes at 20 probe points, the
region algebra on those points, the reach limits, and the constraint defaults, copies and archives.

## Not checked

- The frame hook itself (the call in `SpriteKitView7.m`) runs only on a device, where the backport's scene is driven by a
  display link. No device run was made in this round, so the hook's order is checked by reading the code, not by a run.
- A constraint on a node whose target node is itself constrained: the order in which Apple updates the two is not
  measured.
- Physics: the constraint is checked after physics only by order; no physics frame was compared.

## Where Apple's region algebra differs

These empty-operand results come from the macOS framework; the backport computes the set-theoretic answer, and the
test program leaves these lines out.

- disc intersected with the inverse of the infinite region: the disc (set theory: empty).
- disc united with the inverse of the infinite region: empty (set theory: the disc).
- disc minus the inverse of the infinite region: the infinite region (set theory: the disc).
- the plain-init region united with a disc: empty (set theory: the disc).
- the inverse of the plain-init region: empty (set theory: the infinite region).
- an operation whose operand is the plain-init region crashes in PhysicsKit; the backport does not crash.
- the `path` of a radius region crashes in PhysicsKit (its path is nil); the backport returns the circle path.

## Not implemented

- `reachTo` actions and reach constraints. The backport has no `SKAction` class and no `runAction:`, so no action can
  run, and `SKReachConstraints` has nothing that reads its limits. Building them means the action system (an
  `SKAction` class, `runAction:`, and the per-frame action pass that runs before the constraints) plus an inverse
  kinematics solver that honours the angle limits. The solver's choice between solutions has not been measured against
  the framework.
- The `path` of a size region is nil. Apple's value was not checked.
