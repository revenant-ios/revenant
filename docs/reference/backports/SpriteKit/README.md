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
the physics world (`RevenantSKStepPhysics`, in `SKPhysics8.mm`), then `didSimulatePhysics`, then the constraints, then
`didApplyConstraints`, then `didFinishUpdate`.

## Actions

`SKAction` and `runAction:` (with `runAction:completion:`, `runAction:withKey:`, `actionForKey:`, `hasActions`,
`removeActionForKey:`, `removeAllActions`) are in `frameworks/Backports/src/SpriteKit/SKAction8.m` and
`SKActionEngine8.m`. Each node keeps its own clock. A node is registered only while it has actions; an idle node is not
visited, so it costs nothing per frame. A frame allocates nothing per action in steady state, except one colour object
per frame while a colour action runs.

The state of a running action is a tree of C structures, made once when the action starts and reset in place when it
repeats. Reference counting on iOS 6 goes through a locked table, and with an object per step it took more than half of the
pass. On an iPhone 4S with iOS 6.1.3, 500 nodes that each run `repeatActionForever:` of a group of a move and a rotation:

| | mean per frame | worst frame |
| --- | --- | --- |
| an object per step | 11.6 ms | 33 ms |
| C structures | 1.7 ms | 4.5 ms |

Compared with the macOS framework (`SKRenderer updateAtTime:`, frame by frame). The times given to it are the media clock's:
the framework also reads that clock itself, and with times counted from zero a speed or a pause gives answers no program
sees.

- `frameworks/Backports/tests/spritekit_actions_test.lua`: 160 lines, the timing curves, nesting, leftover time,
  mutation from blocks, and pausing.
- `frameworks/Backports/tests/spritekit_actions_more_test.lua`: 94 lines, the follow-path variants, shortest-arc rotation,
  children of paused and speed-changed parents, reversed absolute actions, scale by a factor mid-run, a node paused
  before its first frame, colourise, resize, set-texture, texture animation, and wait with a range (checked against the
  framework's bounds, because the random values cannot match line by line).

### The rules the comparisons fix

- Each action's clock starts in the frame it runs in, so the first frame moves nothing. Linear motion then follows the
  elapsed time from that frame.
- Relative channels (`moveBy`, `rotateBy`, `fadeAlphaBy`, `resizeBy`, `speedBy`) are increments on the node's current
  value, so two actions on one node add up, and a reversed relative action cancels its forward one.
- Absolute channels (`moveTo`, `rotateTo`, `scaleTo`, `fadeAlphaTo`, `resizeTo`, `colorize`, `speedTo`) interpolate from
  the value at the start to the target.
- The timing modes: linear, ease in (2t²−t³), ease out (the mirror), and ease in ease out (3t²−2t³). A `timingFunction`
  block is used in place of the mode.
- `scaleBy` interpolates the scale value linearly to start × factor (measured from a start of 2).
- A sequence starts each timed child in the frame it is reached and carries the leftover time into it. An instant child
  (block, hide, remove, texture, a zero wait) reached by chaining runs one frame later. The first child of a sequence
  runs at once.
- A block that adds or removes an action takes effect in the node's list order; an action added in a frame is first
  stepped in the next one.
- An action added to a node that is paused already, or whose ancestor is, runs as if the node were not paused. A pause set
  during a run holds it, and resuming takes the gap as elapsed time.
- An action's time is scaled by the speed of its node and of every ancestor.
- Shortest-arc rotation (`rotateToAngle:duration:shortestUnitArc:`) moves the start angle to the representation nearest
  the target, then interpolates.
- `followPath` builds the path into a polyline by arc length. The speed variant is offset and oriented by default. The
  absolute variant places the node on the path at the first frame. Orientation is the tangent less a quarter turn, applied
  from the first step after the start.
- Reversing an absolute action gives a wait of the same length: it does not move the node, as the framework does.
- `animateWithTextures:timePerFrame:` shows texture `floor(elapsed / timePerFrame)` and stops on the last one. Its duration
  is the count times the time per frame.
- `setTexture:` sets the texture and takes its size. Both `resize` settings did so in the measurement.
- `waitForDuration:withRange:` draws uniformly from half the range either side of the duration, as the framework's
  samples show.

### Variants compared with the framework

`frameworks/Backports/tests/spritekit_actions_variants_test.lua` (52 lines) compares `scaleXBy:y:`, `scaleXTo:y:`,
`scaleXTo:`, `scaleYTo:`, `scaleTo:`, `scaleBy:`, `moveToY:`, `fadeInWithDuration:`, `fadeAlphaBy:`, `speedBy:` (a
multiplicative change: a factor of 1 leaves the speed unchanged), `speedTo:`, `performSelector:onTarget:`,
`animateWithTextures:timePerFrame:resize:restore:` with `restore` set (the initial texture comes back when the animation
ends), `followPath:duration:` (offset and oriented by default), `scaleToSize:` (the scale becomes the requested size over
the base size), and `runAction:onChildWithName:` (an instant action that runs its action on the child, whose clock starts
in the frame that adds it). `resizeToWidth:`, `resizeToHeight:`, `colorizeWithColorBlendFactor:` and `setNormalTexture`
follow the same rules; they are not compared one by one.

The sprite's `size` is its base size times its scale, as the framework reports it; setting it stores the value divided by
the scale. The device class (`SpriteKitSprite7.m`) follows this rule; the armv7 build checks it, the host test cannot,
since UIKit is not on the Mac.

### Not built: reported once, then complete

These actions exist and say so once per process through `revenant_say_once_for` (in `SKAction8.m`, the log line names
the action), then complete at once without doing anything. This is the reporting the other backports use.

- Sound: `playSoundFileNamed:waitForCompletion:`, `play`, `pause`, `stop`, `changeVolumeTo/By`,
  `changePlaybackRateTo/By`. There is no sound output in the backport yet.
- Fields: `changeChargeTo/By`, `falloffTo/By`, `strengthTo/By`. Charge, falloff and strength act through `SKFieldNode`,
  which is not built yet, so these six actions are reported and do nothing. The body actions are built (see Physics).
- Reach: `reachTo:rootNode:duration:`, `reachToNode:rootNode:duration:`. `SKReachConstraints` holds its limits and nothing
  reads them; the inverse kinematics solver is not written, and the framework's choice between solutions is not measured.

### Warp and stereo

`warpTo:duration:` (`SKWarpGeometry`) and `stereoPanTo:duration:` / `stereoPanBy:duration:` (`SKAudioNode`) exist and
report once, then complete. Warp geometry and stereo output are not built.

### Measured as not matched

- A speed that changes while an action runs: the macOS framework multiplies the whole time since the action started by the
  new speed, so the node jumps (to the start with a speed of 0, and back when the speed returns). The backport applies the
  speed from the frame it is set, as Apple's documentation describes the property.
- Reversed absolute actions inside a sequence with a block after them: the block runs one frame after the wait ends, as for
  other chained instants. Measured once; not compared line by line.
- `rotateToAngle:shortestUnitArc:` and `followPath` with `orientToPath` on an absolute path that does not start at the
  node: not measured beyond the cases above.

## Physics: built on Box2D 2.2.1, compared with the framework

The physics classes are built on `packages/b/box2d` (Box2D 2.2.1, zlib licence). `SKPhysicsWorld`, `SKPhysicsBody`,
`SKPhysicsContact` and the five `SKPhysicsJoint` classes are in `SKPhysics8.mm`; the body actions are in
`SKPhysicsActions8.m`; the scene accessor and the benchmark function are in `SKPhysicsScene8.m`. The test
`frameworks/Backports/tests/spritekit_physics_test.lua` compiles one program, `tests/SpriteKit/physics_oracle_main.m`,
against the macOS framework and against the backport, and compares the printed lines.

The measured rules the backport follows (all from the framework, through `SKRenderer updateAtTime:`):

- Units: 150 points to the metre. Mass is the area in square metres times `density`, so a circle of radius 10 has mass
  0.013963. Gravity is (0, −9.8) metres per second squared, about −1470 points per second squared.
- Steps: a frame runs two substeps of 1/120 second for each unit of `speed`, so speed 2 runs four. Free fall matches to
  about 0.005 points at 60 frames only with this step.
- Damping: the framework applies `v ← v / (1 + h·c)` per substep, with `c` the damping and `h` the substep. Box2D 2.2.1
  multiplies by `1 − h·c`, so the backport gives Box2D the coefficient `c / (1 + c·h)`, which is the same map.
- Defaults: restitution 0.2 (a body, and an edge loop too), friction 0.2, linear and angular damping 0.1, density 1, and
  dynamic, allowsRotation and affectedByGravity all YES. An edge loop reports `dynamic` YES but has no mass and does not
  move.
- Restitution combines by the larger of the two bodies' values: 0.6 against 0.2 bounces as 0.2 against 0.6 does.
- Forces: `applyForce` acts on every substep of the frame it was queued in, then is cleared, so a force lasts one frame.
  `applyImpulse` changes the velocity at once by impulse ÷ mass. `applyTorque` and `applyAngularImpulse` take raw Box2D
  units; both saturate at 60π radians per second, Box2D's rotation limit per substep.
- Body actions with a duration: a force or torque acts on each frame of the duration except its first, with an impulse
  spread as impulse ÷ duration. `changeMassTo` and `changeMassBy` move the mass linearly and keep the final value.
- Contacts: a contact exists when a dynamic body's `collisionBitMask` includes the other body's category; a static body's
  mask is ignored. `contactTestBitMask` reports begin and end without a response. `collisionImpulse` is the sum of the
  normal impulses in points.
- Resting: the node's transform is written into each dynamic body every frame, which wakes it. A body at rest sleeps after
  half a second, so `resting` is YES for the frame that ends the first half second and NO afterwards.
- Joints: pin (revolute), spring (distance), fixed (weld), limit (rope) and sliding (prismatic, without limits) match. The
  reactions are Box2D's last substep impulse in raw units.
- Queries: `bodyAtPoint`, `bodyInRect` and the ray methods match on presence. A ray hit's normal is the unit normal times
  150, as the framework returns it.
- Coding: a secure-coded body and pin joint decode to the same values, and `copy` keeps the values.

### Tolerance

The comparison accepts a difference of 0.02, or 0.05% of the framework's value if that is larger. This is not a
run-to-run tolerance: the framework gives identical output on identical runs. It is the residual between the framework and
Box2D 2.2.1 on this scene set, measured with the test: the largest absolute residual is 1.46 points per second on a
3490 point per second body action (0.042%), and the largest residual at rest is 0.0145 points (0.13% of 10.9). Those
values are what the tolerance covers. A tighter test needs a different engine version, which is the owner's decision.

### Not matched or not built

- The prismatic joint's limit stops 0.075 points from the framework's limit (Box2D 2.2.1's limit solver). The test uses
  the sliding joint without its limit, so the limit is not in the test.
- Two dynamic bodies, one of which does not respond to the other's category: the framework leaves that body's velocity
  unchanged; Box2D responds on both sides. The contact is created, but the response is not one-sided.
- `SKFieldNode`, `sampleFieldsAt:`, and the charge, falloff and strength actions: not built.
- `bodyWithTexture:size:` and `bodyWithTexture:alphaThreshold:size:` (iOS 8 API): not built. They need the texture's
  alpha mask, which the backport does not read.
- Mass changes: the inertia changes with the mass in the backport; the framework's inertia change is not measured.
- Bodies that are not in a scene: forces, torques and impulses on them are not queued; an impulse changes the stored
  velocity. The framework's behaviour there is not measured.
- Timing on the device: the benchmark (`RevenantSKPhysicsBenchmark`, run by `SpriteKitPhysicsBenchmark`, and the
  100-body scenario of `SpriteKitActionsBenchmark`) is built for armv7 but has not been run on a phone; the host cannot
  time the A5.

Still open: `SKFieldNode` and the field-driven parts of physics (see Not matched or not built above). The device has the
physics accessors (`SKNode.physicsBody`, `SKScene.physicsWorld`) and the frame step; the step's cost on the A5 is to be
measured with `SpriteKitPhysicsBenchmark` on a phone, and no figure is recorded here until it is.
