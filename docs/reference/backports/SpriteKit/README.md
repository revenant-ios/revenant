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

## The frame

Each frame, the scene runs its steps in the order Apple documents, on the backport's `SKView` display link:
`update:`, then the node actions (`RevenantSKStepActions`, in `SpriteKitView7.m`), then `didEvaluateActions`, then
physics (none is built), then `didSimulatePhysics`, then the constraints, then `didApplyConstraints`, then
`didFinishUpdate`.

## Actions

`SKAction` and `runAction:` (with `runAction:completion:`, `runAction:withKey:`, `actionForKey:`, `hasActions`,
`removeActionForKey:`, `removeAllActions`) are in `frameworks/Backports/src/SpriteKit/SKAction8.m` and
`SKActionEngine8.m`. Each node keeps its own clock. An idle node is not
visited, so it costs nothing per frame. A node is registered only while it has actions. A frame allocates nothing per action
in steady state, except one run object per sequence step or repeat iteration.

Built with the framework's signatures. The frames compared with the macOS framework (`SKRenderer updateAtTime:`, frame by
frame) cover these: `moveBy`, `moveByX:y:`, `moveTo`, `moveToX:`, `rotateByAngle:`, `rotateToAngle:`, `scaleTo`,
`fadeAlphaTo`, `fadeOutWithDuration:`, `hide`, `unhide`, `removeFromParent`, `runBlock`, `customActionWithDuration:`,
`waitForDuration:`, `sequence`, `group`, `repeatAction:count:`, `repeatActionForever`, `reversedAction` (relative
channels), and the node's and the action's `speed`. Built but not compared on their own: `scaleBy`, `scaleXBy:y:`,
`scaleXTo:y:`, `scaleXTo:`, `scaleYTo:`, `moveToY:`, `fadeIn`, `fadeAlphaBy`.

- `duration`, `speed` (on the action and on the node), `timingMode` (linear, ease in, ease out, ease in ease out, with the
  curves the framework gives: 2t²−t³, its mirror, and 3t²−2t³) and `timingFunction`. The timing modes are compared.
- `reversedAction` for relative channels, sequences, groups and repeats.
- The timing rules, as measured: an action's clock starts in the frame it runs in, so the first frame moves nothing.
  Relative channels are increments on the node's current value, so two actions on one node add up. A sequence carries
  the time left over from one child into the next in the same frame. An instant child (block, hide, remove, a zero
  wait) reached by chaining runs one frame later; the first child of a sequence runs at once. A block that adds or
  removes an action takes effect in the list order of the node. An action added in a frame is first stepped in the next
  one.
- A paused node or scene holds its clock; on resume the gap is taken as elapsed time, as the framework does.

The comparison is `frameworks/Backports/tests/spritekit_actions_test.lua`: 160 lines of frames agree with the macOS
framework to 1e-5. The program is `tests/SpriteKit/actions_frame_main.m`; the chaining and mutation measurements are in
`tests/SpriteKit/actions_jump_main.m`.

### Not built, and why

- Physics actions (`applyForce`, `applyTorque`, and the other body actions): the backport has no physics bodies.
- `warpTo` and `warpBy` (`SKWarpGeometry`), `stereoPan`: the backport has no warp geometry and no audio stack for them.
- `reachTo` actions and `SKReachConstraints`: the limits are stored, but nothing reads them; the inverse kinematics solver
  that honours the limits is not written, and the framework's choice between solutions is not measured.
- `playSoundFileNamed:`: not built; it needs an audio player, which is not wired here.
- `setTexture:`, `animateWithTextures:timePerFrame:`: not built; they need the sprite's texture property.
- `followPath:`: not built; it needs the arc-length parameterisation of the path.
- `colorizeWithColor:`: not built; it needs the colour blend on the sprite.
- `resizeByWidth:` and `resizeToWidth:`: not built; they need the sprite's size.
- `customActionWithDuration:actionBlock:` is built; its elapsed time is measured.

### Measured as not matched or not measured

- A node paused before its first frame: the framework advances it a quarter second late, and this is not reproduced. The
  comparison leaves that case out. Pausing mid-run, pausing the scene, and resuming match.
- A child of a paused node: not measured; the backport pauses only the node's own actions.
- Speed of a parent node on its children's actions: not measured; the backport uses the node's own speed only.
- Reversed absolute actions (`moveTo`, `rotateTo`, `fadeAlphaTo`) and custom actions: not measured; they reverse to
  themselves in the backport.
- `scaleBy` in the middle of its duration: the backport interpolates linearly in the scale value; not measured.
- `rotateToAngle:shortestUnitArc:` and `waitForDuration:withRange:`: the backport interpolates the plain angle and draws
  the wait's extra time uniformly; neither is measured.
- Two absolute actions on one channel: the later one overwrites; not measured.

## Speed and timing of the device run

`frameworks/Backports/tests/SpriteKit/actions_benchmark.m` (target `SpriteKitActionsBenchmark`) runs three scenes in a live
`SKView` for 300 frames each: nothing, 500 idle nodes, and 500 nodes each with a repeating group of a move and a rotate.
It prints the mean and worst time of the action pass per frame, from `update:` to `didEvaluateActions`. Build it with
`xmake f -P . -p iphoneos -a armv7` and `xmake build -P . SpriteKitActionsBenchmark`, then run it on the phone (the
`device-session` skill). Nothing has been run on a device.

## The constraints on the phone

`frameworks/Backports/tests/SpriteKit/constraints_displaylink.m` (target `SpriteKitConstraintsDisplayLink`) builds four
constrained nodes in a live `SKView` and prints their positions after the second frame, with the macOS values to compare
with as the expected text. It is built the same way and run on the phone; nothing has been run on a device.

## Constraints act each frame

`SKNode.constraints` holds the constraints of a node. Each frame, after the actions and before `didApplyConstraints`,
the scene walks its tree (a node before its children) and applies each enabled constraint of a node in array order, each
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

`frameworks/Backports/tests/spritekit_constraints_test.lua` builds one node tree in
`tests/SpriteKit/constraints_frame_main.m` and runs it with the macOS framework (`SKRenderer updateAtTime:`), and the
backport applies its evaluation to the same macOS nodes: 55 frames agree to 1e-5.

`frameworks/Backports/tests/spritekit_values_test.lua` runs `tests/SpriteKit/value_classes_main.m` against the macOS
framework and the backport: 123 lines agree. These cover the range factories, the region shapes at 20 probe points, the
region algebra on those points, the reach limits, and the constraint defaults, copies and archives.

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

## Not checked

- The constraints and actions hooks run only through the device's display link. The host tests run the same code
  through direct calls, so the hook's position in the frame is checked by reading the code, not by a device run.
- A constraint on a node whose target node is itself constrained: the order in which Apple updates the two is not
  measured.
- Physics: no physics frame was compared; the order of the steps is by reading the code.
