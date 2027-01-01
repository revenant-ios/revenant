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
Box2D on this scene set, measured with the test. With the framework's slop, edge radius and restitution threshold
(see below) the largest absolute residual is 1.46 points per second on a 3490 point per second body action (0.042%),
and the largest residual at rest is 0.0003 points.

Textured bodies have their own tolerance, because the convex decomposition is the backport's and not the framework's:
the area and the mass within 3%, and the landing position of a body within 2 points. The measured worst cases are 2.7%
in area (the lowest threshold and the default) and 1.7 points sideways for the disk.

### Settings the framework uses, measured

- Linear slop: 0.0045 metres. With it the prismatic limit stops at the same point as the framework (129.3250); with the
  released 0.005 it stopped 0.075 points short. The rest offset of a circle on an edge also depends on it.
- Edge and polygon radius: twice the slop. A chain clone must keep the radius (a fix in the fork).
- Restitution threshold: 0.1 metres per second (15 points per second). A restitution bounce starts at an approach of 16
  points per second; 10 and 15 give no bounce.
- Contact response: a dynamic body responds to a contact when its `collisionBitMask` includes the other body's
  category. A contact exists when either body responds. A body that does not respond keeps its velocity; the other body
  responds as if the first had infinite mass.

These settings and the one-sided response are Box2D features that the released 2.2.1 does not have. They are the patch
series on `revenant-ios/box2d`, branch `patched/2.2.1` (four commits on the released sources: the per-contact response,
the world's slop, the world's restitution threshold, the chain clone's radius). The package `box2d 2.2.1-patched` is
pinned to commit `6a032e9d` with its archive's sha256. UIKit Dynamics uses the same package; it has no test in the
repository, so its check is that the armv7 UIKit library still builds and links.

### Not matched or not built

- Restitution in a one-sided impact: the framework gives an effective restitution of 0.195 for equal masses and 0.167
  when the body that responds is four times heavier, where Box2D gives 0.2 in both. The three cases are the one-sided
  impacts: equal masses with body A not responding (the framework's B goes to 119.5313 and the backport's to 120.0000),
  equal masses with B not responding (the framework's A goes to 92.0969 and −19.5313, the backport's to 91.6670 and −20),
  and B four times heavier with A not responding (the framework's B goes to 248.5373 and 116.7327, the backport's to
  251.9999 and 120). The test checks each framework line against its recorded value and each backport line against the
  model value (Box2D with restitution 0.2), so a change on either side fails the test. The differences are 0.47, 0.43 and
  3.46 points per second.
- Of the eight two-dynamic-body lines, five agree within the tolerance: both bodies responding (equal and different masses),
  neither responding (equal and different masses), and the heavier body with A responding and B not; the three above are
  the mismatches.
- Texture bodies: the outline is the backport's own: a contour through the centres of the opaque boundary pixels,
  simplified to one pixel, convex decomposition with holes bridged. Area is within 2.7% at the lowest threshold and at the
  default threshold 0.05; the framework's default area for the disk is 0.0781, the backport's 0.0802. The framework's area
  is not monotonic in the threshold, so no single threshold reproduces it exactly. The landing position differs by up to
  1.7 points sideways for the disk (the decomposition is not symmetric) and 0.3 points vertically.
- Fields, built: radial and linear gravity, spring, electric, vortex, custom, magnetic and velocity (vector), with their
  falloff, minimum radius, strength, direction, region, enabled, exclusive, category and body field masks, charge, and
  the node's position, scale and rotation. The formulas and the checks are in the Fields section below.
- Fields, not built (reported once, no effect): drag, velocity by texture, noise and turbulence. Their measurements are
  in the Fields section; none of them matches the framework within the tolerance yet.
- Mass changes: the inertia scales with the mass in the backport; the framework's inertia change is not measured.
- Bodies that are not in a scene: forces, torques and impulses on them are not queued; an impulse changes the stored
  velocity. The framework's behaviour there is not measured.

## Fields

The oracle is `tests/SpriteKit/physics_oracle_main.m` (field samples and body runs), compared within the same tolerance as
the rest of the physics lines.

Centre. A field's centre is its node's position in the scene, through every parent's position, scale and rotation. It is
not the scene origin; the checks that ran with fields at the origin agree with both. The framework's state is latched at
the physics step:
- Until the scene's physics world has stepped with a body in it, the centre is the scene origin, whatever the node's
  position. A scene with no body keeps the origin forever. A field added to a running world is at the origin until the
  next update.
- From the first such step on, the centre is the node's position as of the last update. A move is seen by a sample only
  after the next update. The state stays after the bodies are removed.
- The backport does the same: each physics step takes a snapshot of every field's transform, after the actions have run,
  and samples and forces use the snapshot.
Checked on the framework: a field at (300, 200) with a body at (200, 200) pulls the body to the right (252.49 after 30
updates), and the sample at (310, 200) is −225, which is (150 / 10)². Moving the field to (100, 100) after a step changes
the sample to the value for that centre, and a field moved by an action follows its node (103.33, 101.67 after one
second of the move, with the sample for that position). A field with no body stays at the origin after moves and
parent changes.

Transforms, measured on the framework (the field under a parent at (100, 50)):
- Scale. The distance is measured in the field's own coordinates, and the sample is multiplied by the scale. Scale 2 with
  a scene distance of 50 gives −72 (36 times 2); scale 0.5 with a scene distance of 125 gives −0.18. A region's radius is
  in the field's coordinates too: radius 50 under scale 2 covers 100 points. A body's force follows the sample: the
  ratio of the observed velocity change to 150 times the sample over 60 is 1.00 to 1.06 for scales 0.5, 1, 2 and 3 (the
  spread is the body moving within the tick).
- Rotation. The centre moves with the rotation (pi/2 puts a field at (50, 0) at (100, 150) for a parent at (100, 50)),
  and the radial direction does not turn. The linear direction does turn: (0, −2) becomes (2, 0) at pi/2, and it is
  multiplied by the scale (0, −4 at scale 2). The velocity direction turns neither way: (1, 0) stays (150, 0) at scale 2
  and pi/2, and the velocity is not scaled.
- The custom block receives the field's relative position in metres: the vector from the centre, through the inverse
  transpose of the node's linear transform, divided by 150. Measured at rotations pi/2, pi/4 and −pi/4 and scales 1 and
  2. For non-uniform scale this is not measured.
- Vortex, electric and spring follow the same rules. Under scale 2 and rotation pi/2, at a point 50 points from the
  centre (in scene units): the vortex gives (−2, 0) and the electric gives (0, 12). The spring under rotation pi/2 at a
  point 100 points from the centre gives (0, −0.667).

Sample (the value `sampleFieldsAt:` returns, in points; the default falloff is shown in brackets). Here d is the distance
from the centre in the field's coordinates, at least minimumRadius (default 0.005), and s is the scale of the node:
- radial gravity (2): strength times (150 / d)^falloff times s, directed towards the centre.
- spring (−1): the same form, directed towards the centre.
- electric (1): the same form, directed away from the centre.
- vortex (0): the same magnitude, perpendicular to the radius.
- linear (0): strength times (150 / d)^falloff times the direction vector turned and scaled by the node's transform.
- custom: the block's value (not scaled), with the input given above.
- velocity (vector): the sample is zero; the body rule is below.
- magnetic (1): the sample is zero, measured with the field at (300, 200).
- A region is a limit in the field's coordinates: outside it the sample is zero. A disabled field gives zero. An exclusive
  field in range replaces the other fields in range; identical fields add.

Body. A body is pulled by 150 times its sample times its mass for gravity-type fields (radial, linear, spring, vortex),
so the acceleration is 150 times the sample, independent of mass. Electric acts with the body's charge: force 150 times
charge times sample. Custom gives a force of 150 times the block's output, so a body's acceleration is that divided by its
mass. A field acts on a body when the field's categoryBitMask and the body's fieldBitMask share a bit. The force is
evaluated at each substep at the body's current position, with the field's centre from the last physics step. Checked: a body at (250, 200) with a radial field of strength 1
moves like the sample predicts; the electric body agrees within the tolerance; the region test passes for inside and outside.

Velocity (vector), built. Inside its region, at each substep, a body's velocity is set to 150 times the direction vector
(points per second); outside the region the velocity is left alone, so the body keeps its speed and Box2D damping still
applies. Measured on the framework: strength (0, −1, 10⁻⁶, 0.01, 0.5, 1, 2), falloff (0, 1, 2), the body's mass (0.0140 and
0.0559 kg) make no difference; the field's parent at scale 2 and rotation pi/2 changes neither the velocity nor its
direction (see Transforms). The region is centred on the field's node, like the other kinds. A body in a region of radius 100 with linear damping 0.1
and a (50, 0) field reaches 7450.18 points per second after the test's ticks (the backport agrees within the tolerance,
and so does the outside body). A (0, 2) velocity field without a region gives 300 points per second in the y direction
for a body of mass 4. Two velocity fields acting on one body are summed; that combination is not measured. The
velocity field's category mask is treated like the other kinds'; that is not measured either.

Magnetic, built. A body with a charge other than zero gets a force at each substep, perpendicular to its velocity:
strength times S times (v_y, −v_x), in metres per second, where S is (150 / d)^falloff times the node's scale, with d
measured from the centre (falloff 1 by default). This is an explicit Euler step of a rotation at rate ω = S · strength /
mass, so the speed grows per tick by 1 + (ωh)², with h = 1/120 and two substeps a tick, and the growth does not depend on
the speed. Measured with the field at (300, 200) and a body at (200, 200): falloff 0 gives 1.3562 per tick, and
1 + (1 / (0.013963 · 120))² = 1.3562; the same body with four times the mass gives 1.053 per tick against 1.050; and
strength 2 raises the rate by a factor of two in ω. The charge only switches the force on: charges −1, 0.5, 1, 2 and 10
give identical motion, and charge 0 gives none. Measured with the field at the origin earlier, the growth at (200, 200)
(distance 283) was 1.10 per tick and at (250, 200) (distance 320) 1.078, which is the same rule with the distance
changed. The oracle runs a charged and an uncharged body, and a body under a scale 2 parent, and the backport agrees
within the tolerance. The sample is zero.

Not built, and what is measured. Each is reported once and has no effect.
- Drag: the speed loss per tick grows with the speed and is smaller for the heavier body (at 100 points per second, a
  10-point circle goes to 45.8, 31.9, 24.7, 20.3, 17.3 and 15.1 after one to six ticks; the 20-point body (four times the
  mass) goes to 82.0, 69.7, 60.7, 53.8, 48.3 and 43.9). A quadratic law a = −K·v·|v|/m with exponent 1.98 to 2.00 fits both
  masses to 0.2 points per second over six ticks. That is outside the tolerance, so the law is not built. The first tick
  drops more than the later ticks, and the order of damping and gravity changes the sequence; the drop is not from the
  attach, since a warm-up gives the same sequence. Area does not matter: density 4 at radius 10 equals density 1 at radius
  20. The fitted constant has no stated origin, so none is used. These runs had the field at the origin and were not
  repeated with the field elsewhere.
- Velocity by texture: the texture-to-velocity mapping is not measured.
- Noise and turbulence. The values depend on the node's position as well: with the field at (300, 200) the sample at
  (250, 200) is (−0.280, 0.395), against (0.610, 0.745) with the field at the origin. The statistics below were taken
  with the field at the origin, and have not been repeated elsewhere. Measured on the
  framework with 400 sample points over the scene, at smoothness 0.5 and strength 1:
  the mean is near zero (0.024 and 0.006 per component), the per-component rms is about 0.5, and the largest component is
  about 2; the magnitude scales exactly with the strength (rms 0.266, 0.532 and 1.064 at strength 0.5, 1 and 2).
  Smoothness controls roughness: the rms difference between points 1 point apart is 0.21 at smoothness 0.1, 0.046 at 0.5
  and 0.007 at 1.0. The noise is constant in time at animation speed 0, and changes at animation speed 1 only when the scene
  has a body (the physics world steps; with no body the value does not move). The body response is not established: a body of default mass at the sample point (0.61,
  0.74) gains 84 points per second in one tick, which is far from the 2.5 times the sample that the gravity-type rule
  would give, and it is not proportional to the mass (25.8 at mass 0.056) or the strength (116 at strength 2). Turbulence
  has no sample at speed 0 and gives a velocity change of 0.035 at 50 points per second, 0.15 at 100 and 0.72 at 200,
  which is close to the square of the speed; its direction is not established. Noise and turbulence stay unbuilt.

### Timing on the iPhone 4S (iOS 6.1.3)

`SpriteKitPhysicsBenchmark` (600 frames per run, the physics step only, the device build of commit `570b38c17`):

| dynamic bodies | per frame, three runs |
| --- | --- |
| 10 | 451, 449, 458 µs |
| 100 | 2622, 2622, 2633 µs |

At 100 bodies the step takes about 16% of a 60 Hz frame. From the two counts the cost is about 211 µs per frame plus
about 24 µs per body. Build `e87c76c27`, before the fields took their node's transform, gave 453 to 464 and 2648 to 2670 µs.
The scene has no field; the cost of a field on the phone is not measured.

On the host (macOS, the same step, 100 bodies), a sample profile has the Box2D step at about 90% of the time: the
solver, the contact update and the time of impact against the edge loop (about 29% inclusive). The backport's own code
(the pending list, the transform writes and the node reads) is about 1%. Writing each body's transform every frame was
removed, which made no measurable host difference (100.7 to 102.5 µs for 100 bodies, within the noise). So the fixed
cost on the phone is inside the Box2D step, and a profile on the phone is needed to split it further.

## Keyframe sequences: SKKeyframeSequence

`frameworks/Backports/src/SpriteKit/SKKeyframeSequence8.m`. The test is `frameworks/Backports/tests/spritekit_keyframes_test.lua`:
it compiles `tests/SpriteKit/keyframes_main.m` against the macOS framework and against the backport, compares 158 lines
exactly, and checks that the archive the framework writes is read by the backport. The class is not on the frame path yet
(no action or node reads it), so no frame time is claimed for it.

What the framework does, measured:

- Values are numbers (`NSNumber`) or colours, interpolated component by component (RGBA, in the device RGB space). Any other
  value is stored, the framework logs `SKKeyframeSequence values must be either SKColors or NSNumbers`, and a sample between
  two keys of which one is such a value returns nil (measured with a string value at 0.5). The backport logs the same
  message and returns nil there; a sample before the first or after the last key with such a value was not measured.
- Times are single precision, and so is the interpolation: 7.66666651, not 7.66666667. The backport computes in `float`.
- A sample at `t` finds the first keyframe whose time is greater than `t` (in array order). Before it there is no such
  key: the result is the first value. Past the last key, no key is greater: the result is the last value. Otherwise the
  pair of keys before and after is used. For keys in time order this is the usual rule; for keys out of order it is the
  same search, so the result follows the array (measured with times 2, 1, 4).
- `SKInterpolationModeStep` gives the value of the key before that first greater key.
- `SKRepeatModeLoop` wraps `t` by the last key's time (`t mod lastTime`, so `-1` becomes `2` for times 0, 1, 3), not by the
  span of the keys. With a last time of 0 there is no wrap.
- `copy` keeps the keys and resets `interpolationMode` and `repeatMode` to linear and clamp. The framework does this; the
  backport does the same.
- Errors: a count mismatch raises `NSInvalidArgumentException`; an index out of range raises `NSRangeException` for get,
  set and remove.
- The archive keys are `_interpolationMode`, `_repeatMode` (integers), `_times` and `_values` (arrays). The framework's
  archive decodes in the backport. The backport's archive has not been read by the framework.

Not built: `SKInterpolationModeSpline`. Sampling in that mode raises `NSInvalidArgumentException` with the name of the
mode, so that no wrong curve is returned silently. The framework's curve is not one this was fitted to: with keys at times
0, 1, 3 and values 0, 10, 20 the slope just before the key at 1 is 10 and just after it is about 5, so the curve is not C1
there. With two keys it is the smoothstep `10 (3u² − 2u³)`. A curve that matches the framework at every sample is not
known yet, so the mode stays unimplemented.

Not compared: `removeLastKeyframe` on an empty sequence (the backport does nothing; the framework was not measured).

## Drawing: batches and the OpenGL ES 2 layer

The view draws the scene each frame in two steps. `frameworks/Backports/src/SpriteKit/SKRender8.m` (plain C and
Objective-C, with no OpenGL) turns the tree into draw runs: vertices in pixel coordinates, one texture and one blend mode
per run, quads sorted by accumulated `zPosition` and then by tree order. `frameworks/Backports/src/SpriteKit/SKGL8.m`
(iOS only) uploads the textures, writes one vertex buffer per frame and issues one `glDrawArrays` per run.
`SpriteKitView7.m` calls it after the background clear.

Step 1 draws sprites (`SKSpriteNode` with a texture or a colour), the node transforms, alpha, `hidden`, blend modes and
the scene's scale mode, and labels and shapes (see the section below). Crop and effect nodes, `textureFromNode:`, and the
statistics are not drawn yet.
A texture without an image (`textureWithData:`) is not drawn; it is skipped.

### Measured against SKRenderer

`frameworks/Backports/tests/SpriteKit/render_main.m` renders 30 scenes with the Mac's `SKRenderer` into an RGBA texture and
with the backport's batches, rasterised on the CPU (`frameworks/Backports/tests/spritekit_render_test.lua`). The
comparison is of the batch rules on the macOS node objects; the backport's own node classes are not in the host build.
Each scene is compared pixel by pixel. Every scene agrees within 2 levels of 255.

The rules, measured:

- `zPosition` accumulates along the path. A higher value is drawn later (on top), whatever the sibling order. On equal
  values the later sibling is drawn on top. A child of a node at z 10 with its own z 0 is above a sibling at z 5.
- `hidden` removes the node and its subtree. `alpha` multiplies down the tree (0.5 of a parent at 0.5 gives 0.25).
- Scale modes, with the scene at 100 by 50 in a view of 300 by 100: Fill stretches to the view (3 by 2); AspectFill
  scales by the larger factor and centres, so the sides are cut; AspectFit scales by the smaller and centres. The scene
  anchor (default 0,0) moves the scene's origin to `anchor * size`; 0.5 puts the origin at the view centre.
  ResizeFill cannot be measured off screen: SpriteKit sets the scene size to the view's, and the renderer here has no view.
  The backport sets the size to the view's bounds.
- Sprite `size` reports the size times the scale (a base of 10 by 20 at scale 2 by 3 reports 20 by 60). The batch divides
  by the scale to get the base size.
- `colorBlendFactor` on a textured sprite: the result is the texture times `(1 - f) + f * colour`, so a factor of 1 with a
  red colour on a grey texture gives half the red. A colour-only sprite draws its colour with its alpha.
- Blend modes (the result is with the source premultiplied by its alpha, `s`, and the destination `d`):

| mode | result | GL blend (premultiplied source) |
| --- | --- | --- |
| alpha | `s + d (1 - a)` | `ONE, ONE_MINUS_SRC_ALPHA` |
| add | `s + d` | `ONE, ONE` |
| subtract | `d - s a` | `REVERSE_SUBTRACT`, `SRC_ALPHA, ONE` |
| multiply | `s d` | `DST_COLOR, ZERO` |
| multiplyX2 | `2 s d` | `DST_COLOR, SRC_COLOR` |
| screen | `s (1 - d) + d` | `ONE_MINUS_DST_COLOR, ONE` |
| replace | `s` | `ONE, ZERO` |
| multiplyAlpha | `s d + d (1 - a)` | `DST_COLOR, ONE_MINUS_SRC_ALPHA` |

- `centerRect` (9-slice). The corner size depends on the node's own scale, and the middle stretches to fill the rest.
  - Both `xScale` and `yScale` exactly 1: each corner is the texture's size in points times the inset (a 0.25 inset of a
    9-pixel image gives 2.25 points). Measured on a 9 by 9 ramp on a 100-point sprite: the one-point corner texels sit at
    x 50 and 51 on the left and 148 and 149 on the right, and the stretched texels start at 52.
  - Any other scale on either axis, and also a rotated sprite or a scaled parent: each corner is the inset times the
    sprite's base size (its size divided by its own scale), in the parent's space. Measured at x scales 0.5, 1.5, 2, 3
    and at y scales 0.5, 1.5, 2, with base sizes 20, 40 and 60, and with a rotation of 0.5 radians and a parent scale of
    2: every one agrees within 2 levels. At scale 1.0001 the corners are already of this kind, so the switch is exact,
    not a threshold on size.
  - The inner boundary of a corner is the same in both cases: the middle stretches over the sprite minus the two corners.
- Textured sprites are sampled with the texture's filter: nearest for `SKTextureFilteringNearest`, bilinear otherwise.
  The host rasteriser samples nearest where the texture asks for it; the GL layer uses the same filter.

No known gap remains among the 30 scenes of `spritekit_render`.

### Textures

- `textureWithRect:inTexture:` shares the parent's image and composes the rectangle with the parent's: a sub-texture of a
  sub-texture is inside the parent's rectangle. The composition is the backport's own rule; it is not measured against
  the framework.
- `textureWithImageNamed:` of a missing name logs `SKTexture: Error loading image resource: "NAME"` and returns a 128 by
  128 placeholder, as the framework does. The framework's placeholder is its own image, which is not copied. The
  backport's placeholder is a white square with an orange square in the middle; the size and the log line match, the
  pixels do not.
- A texture's image is kept by a token (`RevenantSKImageToken`) shared with its sub-textures, so the GL layer uploads one
  texture per image and filter.

### Labels and shapes

`SKRaster8.m` (host-compilable) rasterises a label or a shape once into a premultiplied bitmap, which the builder then draws
as a quad in the node's space, with the node's alpha and blend mode. The raster is cached on the node (associated object),
keyed by the properties that change it (the text, font, size, colours, alignments; the path, line width, glow width,
caps, joins, miter limit), so a frame that changes nothing does no text layout and no drawing.

What the framework does, measured on the Mac with `SKRenderer`:

- Defaults: a label with no font set uses `HelveticaNeue-UltraLight` at 32 points, white, centred horizontally and on the
  baseline. A shape has a clear fill, a white stroke of width 1, no glow, butt caps, bevel joins and a miter limit of 0.5.
  The backport's classes use the same defaults.
- Label alignment, with `A` the font's ascent and `D` its descent (both from the font): the horizontal `center`, `left`
  and `right` put the centre, the left edge and the right edge of the line at the node's x. Vertically `baseline` puts the
  baseline at the node's y, `top` puts it at `y - A`, `bottom` at `y + D`, and `center` at `y - (A - D) / 2`. At 40 points
  Helvetica with `Hg`: ascent 30.8, descent 9.2, and the measured glyph rows agree with these within a pixel.
- Label origins snap to whole pixels. The ink of a label at x 100.25 starts one column to the right of one at 100.0, and
  the rows change between 100.25 and 100.5. The backport does not snap yet (see the gap below).
- Shape line width 0 draws no stroke. The stroke is centred on the path. A red fill with a 4-point white stroke on a
  60-point square, at the edge row, has the stroke covering two points either side of the edge.
- Glow: the glow is drawn over the fill, so it shows inside the shape too. Its intensity falls linearly from about 0.93 next
  to the stroke, to zero at about `glowWidth + lineWidth / 2` outside the path and about `glowWidth` inside it (measured on a
  4-point stroke with a glow of 10: zero at 12 points out and 10 in).

Compared with `SKRenderer` (`spritekit_render`, 47 scenes in all, the label and shape scenes included):

| scenes | largest difference | mean difference | what differs |
| --- | --- | --- | --- |
| labels, default and Helvetica 40 in all alignments, alpha 0.5 | up to 255 at glyph edges | 1 to 5 | glyph rasterisation (ours is about a point narrower on the `H` stems) and the whole-pixel snap |
| shape fill and stroke, default colours (circle) | 49 to 88 | 0.2 to 0.7 | antialiasing of the edge |
| shape glow 10 | up to 72 | about 2 | the glow's zero crossing and its falloff near the path differ by about two points |

The limits in `spritekit_render_test.lua` are these measured values, so a regression fails. They are not a claim that labels
are pixel-exact.

Not built, or not matched:

- Label origins are not snapped to whole pixels, so a label at a fractional position is up to a pixel off the framework.
- Labels and shapes are rasterised at one pixel per point. On a double-resolution screen the framework renders them at
  device resolution; the backport's rasters are blurrier there. Measured on the host only.
- The glow's zero crossing and its falloff near the path are approximated (the distance from the stroke's pixels, not from
  the path); the error is about two points.
- Multi-line labels, label wrapping, and fonts that the device does not have (they fall back to Helvetica) are not checked.
- The device path (CoreText on the phone) is compiled for armv7 and arm64 only, and is not run on the emulator or the phone.

### Cost on the A5 (not measured yet)

The steady state allocates no object per node per frame: the children array is cached and changes only when the tree
changes, the draw list is a C array reused between frames, and the texture cache is a map table keyed by the token. The
GL layer sends one vertex buffer per frame and one draw per run. These are the design points; the frame time, frame rate
and memory on the iPhone 4S are not measured yet (see the step report).

### Not checked

- The GL layer has not run: it compiles for armv7 and arm64 (iOS SDK, syntax only). Its pixel output is not compared with
  the host rasteriser, on the emulator or the phone.
- The placeholder texture is device code and is not run on the host.
- ResizeFill is not compared with the framework.
