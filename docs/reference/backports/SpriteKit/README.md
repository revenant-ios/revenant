# SpriteKit value classes on iOS 6

SpriteKitBackports adds four classes that iOS 6 lacks: `SKRange`, `SKConstraint`, `SKReachConstraints` and `SKRegion`.
Each one is in its own file in `frameworks/Backports/src/SpriteKit/` (`SKRange8.m`, `SKConstraint8.m`,
`SKReachConstraints8.m`, `SKRegion8.m`).

## What each class does

- `SKRange`: the limits of a range, with the six factory methods of the framework. A plain `init` and
  `rangeWithNoLimits` give the whole double range, `-CGFLOAT_MAX` to `CGFLOAT_MAX`; a lower or upper limit alone leaves the
  other end at that extreme; a constant value and a value with a variance give the matching limits. The class copies and
  codes its two limits. Equality is identity.
- `SKReachConstraints`: the lower and upper angle limits. A plain `init` gives 0 and 2π. Copy is not part of its protocols.
- `SKRegion`: a region is a tree of shapes and operations, and `containsPoint:` computes the answer from that tree. A
  path region holds a copy of the path and tests it with `CGPathContainsPoint` (the nonzero rule, so the boundary
  counts as the path decides). A radius region is a circle path. A size region is the open rectangle centred on the
  origin. `infiniteRegion` contains every point. The inverse, union, difference and intersection of regions are
  computed from their operands. A radius of zero or less gives the infinite region, as the framework does.
- `SKConstraint`: stores its definition (the kind, the ranges, the point and the target node) and its `enabled` flag and
  `referenceNode`. The factory methods keep their arguments. Copies and archives keep all of them.

## What was checked against macOS

`frameworks/Backports/tests/spritekit_values_test.lua` runs one program, `tests/SpriteKit/value_classes_main.m`, against
the macOS SpriteKit framework and against the backport. The output must be equal: 123 lines. The lines cover the range
factories and the copies and archives of ranges; the region shapes at 20 probe points, including the edges and corners
of each shape; the region algebra on those points; the reach limits; and the constraint defaults, the factory
referenceNode values, the copies and the archives.

## Where the framework differs from the backport (not checked, not matched)

Apple's region algebra gives other answers than the set operations when one operand is the empty region. The oracle
results, with the backport's set-theoretic answer in brackets:

- disc intersected with the inverse of the infinite region: the disc (empty).
- disc united with the inverse of the infinite region: empty (the disc).
- disc minus the inverse of the infinite region: the infinite region (the disc).
- the plain-init region united with a disc: empty (the disc).
- the inverse of the plain-init region: empty (the infinite region).
- an operation whose operand is the plain-init region crashes in PhysicsKit; the backport does not crash.
- the `path` of a radius region crashes in PhysicsKit (its path is nil); the backport returns the circle path.

These lines are left out of the oracle program, so the test does not guard them.

## Not implemented

- Constraint evaluation. `SKConstraint` is never applied to a node, because the backport's `SKNode` has no `constraints`
  property. An application that sets `constraints` on a node fails. Evaluating them needs a per-frame pass in
  `SKScene` that applies each enabled constraint after actions and physics, which is an engine feature.
- Inverse kinematics driven by `SKReachConstraints`. The class holds the limits; no action reads them.
- The `path` of a size region is nil. Apple's value was not checked.
