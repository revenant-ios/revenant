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

## Camera: SKCameraNode and SKScene.camera

`SKCameraNode` is a node. `SKScene.camera` (weak) draws the scene through it when the camera is in the scene's tree; a
camera that is set but not added has no effect on drawing and containment, as the framework does. The geometry is in
`frameworks/Backports/src/SpriteKit/SKCamera8.m` (host-compilable), the class in `SpriteKitCamera7.m`, and the
conversions in `SpriteKitScene7.m`.

Measured on the macOS framework (`frameworks/Backports/tests/SpriteKit/camera_main.m`, compared by
`spritekit_camera_test.lua`):

- The camera's position is the point at the view's centre. The visible area is the scene's size times the camera's
  `xScale` and `yScale`, turned by its `zRotation`. The scene's anchor point has no effect while a camera is set.
- Drawing follows the same rule: `spritekit_render` has 12 camera scenes (position, zoom, zoom out, a rotation of 45
  degrees, a non-uniform scale with a quarter turn, a HUD child, anchor 0.5 with the camera at the origin, aspect fill and
  aspect fit in a 3 to 1 view, a camera under a rotated and moved parent, and a camera outside the tree). All agree pixel
  by pixel (0 levels), except the aspect fit scene, below.
- A child of the camera is a HUD: it stays at its own size and position on the screen whatever the camera's scale or
  rotation is.
- `containsNode:` is true when the node's own frame, as a quad through its transform, overlaps the camera's visible
  quad (the two are oriented rectangles; the test is on their edges). A node outside the scene's tree, a camera, a node
  with no size (a plain `SKNode`, whose frame is empty), and a sprite of zero width or height are not contained. Hidden
  nodes and nodes of alpha 0 are contained. The visible area is the scene's size, not the view's: an aspect fit view of
  200 by 100 does not change the answer.
- `containedNodeSet` is the set of nodes of the scene's tree that `containsNode:` accepts, at any depth, the camera's own
  children included.
- `convertPointToView:` and `convertPointFromView:` apply the same transform as drawing, the camera included. The
  framework's view on the Mac has its origin at the bottom left. On iOS the view is a UIKit view, with its origin at the
  top left; the check for that is in `spritekit_camera` on the emulator.
- `SKSpriteNode.frame` is now the bounding box of the sprite's quad in its parent's space (before, it was the position
  with no size, so `calculateAccumulatedFrame` and `intersectsNode:` saw no sprite). The framework gives a 10 point sprite at
  45 degrees, centred on (−6, −6), the frame origin −13.07 and size 14.14; `spritekit_camera` checks that value on the
  emulator, since the host cannot compile the sprite class.

Differences measured:

- The framework's visible rectangle is a little larger than the scene's: at scale 1 its left and bottom edges lie 0.019
  points inside the scene's, and its right and top edges 0.060 points outside. The backport uses the exact rectangle, so
  a node within those margins of an edge is contained by the framework and not by the backport, or the other way round.
  At a camera scale of 2 the margins are 0.009 and 0.030. On a camera rotated 0.3 radians, scale 1.5, the left edge
  differs by 0.014. The comparison allows 0.07 for these edges (the largest measured difference).
- The aspect fit scene at a rotation of 0.3 radians has one pixel of 90000 that differs by 255 levels: the backport draws
  a blue box's edge pixel that the framework leaves black, where the box edge is 0.02 pixels from the pixel centre in the
  backport's geometry. Moving the sample position of the harness by up to 0.45 pixels does not change it, so it is an edge
  difference, not a sampling tie. The scene family has the measured limit (largest 255, mean 0.01) in
  `spritekit_render_test.lua`; the other camera scenes agree exactly.
- Labels and shapes have an empty frame in the backport, so `containsNode:` is false for them and they are not in
  `containedNodeSet`. The framework's label and shape frames (their text and path bounds) are not implemented.
- Not checked: a camera whose scale is zero or negative, and a camera in a scene whose size is zero.

## Crop: SKCropNode

A crop node with a mask shows its children only where the mask is. The mask itself is not visible. The rule, measured on the macOS framework (`spritekit_render`, 14 crop scenes):

- The mask's rendered alpha is a threshold: a pixel shows the children when its alpha is above 0.05 (the cut-off lies
  between 0.05 and 0.051, so the stored alpha byte must be 13 or more). A mask colour of alpha 0.04 hides the children,
  0.06 shows them; a texture with an alpha ramp shows from the same level. The mask's own `alpha` multiplies into its
  rendered alpha before the threshold: a mask at alpha 0.5 shows its children in full, and a mask at alpha 0 hides them.
- The crop node's own `alpha` has no effect on its children, at 0.03, 0.07, 0.2 and 0.5 (measured). A parent's alpha
  does apply: a parent at 0.5 gives a white child of 127.
- A crop with a mask is a drawing unit at the crop's `zPosition`: its children are sorted among themselves, and a sibling
  at a higher z than the crop is drawn over all of them, even a child at a z of 3 (measured with a sibling at z 1).
- A crop with no mask (`maskNode` nil) draws its children as an ordinary node: they sort with the rest of the scene by
  their own z (measured: a child at z 3 inside a nil-mask crop is above a sibling at z 1).
- A hidden mask, or a mask at alpha 0, hides all its children. Nested crops show the intersection of their masks. A mask
  with several children is the union of them. The mask is in the crop's space, so a moved or rotated crop moves its mask
  and its children together. Under a camera the mask is scaled with the rest of the scene.

How the backport draws it (`SKGL8.m`): a crop with a mask is one group in the draw list, at the crop's z. The renderer
draws a group one of two ways, chosen once per frame, and only for frames that have a group:

- Stencil, when the GL has a stencil to use. The framebuffer needs 8 stencil bits, or it needs no depth buffer and the
  GL must advertise `GL_OES_packed_depth_stencil`; then the renderer attaches a packed depth-stencil renderbuffer of the
  framebuffer's size for that frame, clears its stencil, and detaches it at the end (discarding it when the GL has
  `GL_EXT_discard_framebuffer`). Nesting level `n` owns stencil bit `n`. The mask is drawn with a program that discards
  the fragments whose alpha is 0.05 or less, and sets bit `n` only where bits `0` to `n - 1` are already set, so nested
  masks intersect and a union of mask children is the union of their bits. The children are then drawn straight onto
  the framebuffer where bits `0` to `n` are set, with no copy, so their blend modes act on the screen as they do in
  SpriteKit. Bit `n` is cleared in the group's bounding box when the group starts.
- Offscreen passes, when the GL has no stencil (the iOS 6.1.3 emulator, and the framebuffers that carry their own depth
  buffer). The mask is drawn into a texture, alpha over clear. When every child of the group uses the alpha blend mode,
  the children are drawn with the same alpha mode into a second texture cleared to transparent, and that texture is
  composited over the parent with the alpha mode wherever the mask's alpha is above 0.05. Colours are premultiplied in
  this renderer, so that is the same colour as drawing the children onto the parent, and it needs no copy of the
  background. When a child uses another blend mode, the background under the group is copied into the texture first,
  the children are drawn over the copy, and the copy is drawn back over the parent where the mask shows. A pass saves
  the framebuffer and the viewport it starts from and restores them when it composites; the textures are kept per
  nesting level and deleted in `dealloc`. On this path a group whose bounding box is larger than `GL_MAX_TEXTURE_SIZE`
  is not drawn. The composite runs in its own program, so the ordinary program has no `discard` and keeps its speed.
- The pass textures are the next power of two when the GL advertises none of `GL_OES_texture_npot`,
  `GL_IMG_texture_npot` or `GL_APPLE_texture_2D_limited_npot`; the composite then samples the used part only. The
  iPhone 4S advertises none of them, so its passes are power-of-two too.

Nesting is 8 levels deep on both paths; a ninth is not drawn. The renderer leaves the renderbuffer binding it found, and
`SKView` binds its own renderbuffer before it presents, so a frame with a crop presents the view's buffer.

The groups are kept in the draw list with their buffers between frames, and a reused group starts empty. The draw list
keeps the group being filled by index, not by pointer, because a nested crop may grow the group array. The host
`spritekit_crop_asan` test builds 40 crops nested 3 deep twice under AddressSanitizer.

A sprite's colour is read with `getRed:green:blue:alpha:`, and a grey colour such as `whiteColor` can fail that call, so
the renderer then reads `getWhite:alpha:`. Colour bytes are truncated (`value * 255`), not rounded: a parent of alpha 0.5
gives a child of 127 and a parent of 0.05 gives a mask that hides its children, which is what SpriteKit shows on the Mac.

A mask's alpha is multiplied by the alpha of its parents before the threshold. Measured on macOS with SpriteKit: a white
child under a mask in a parent of alpha 0.05 is hidden (centre pixel 0), and in a parent of alpha 0.5 it is 127. The
backport gives 0 and 127 (`spritekit_render`, the two `crop under a parent of alpha` scenes).

The renderer does not clear the colour buffer; the view does, with its background colour, before each frame, and the
renderer sets no clear colour of its own. A pass clears its texture with transparent black.

The framebuffer of the iPhone 4S is a PowerVR SGX 543 with GL ES 2.0 (`IMGSGX543`, renderer `PowerVR SGX 543`). It
advertises `GL_OES_packed_depth_stencil` and a complete `GL_DEPTH24_STENCIL8_OES` framebuffer, and it refuses
`GL_STENCIL_INDEX8` (`GL_INVALID_ENUM`; no `GL_OES_stencil8`). It advertises no NPOT texture extension.

Measured on the iPhone 4S with `SpriteKitCropPhone` (below), 120 frames after 10 warm-up, each frame cleared, drawn and
waited for on the GPU. Milliseconds per frame, from two runs each, the range given:

| scene | `origin/main` | this change |
| --- | --- | --- |
| four sprites, no crop, framebuffer with a stencil attached for the frame (no group, so no stencil work) | 2.38 | 2.40 (2.40 to 2.40) |
| the same, in a framebuffer with a packed depth-stencil buffer | 4.14 | 4.16 (4.14 to 4.17) |
| one mask and one child, stencil attached by the renderer | (not a crop on `origin/main`) | 4.33 to 4.35 |
| one mask and one child, offscreen passes (a depth buffer makes the renderer use them) | (not a crop on `origin/main`) | 6.23 |

The no-crop scene is unchanged within about 1%, which is the run-to-run spread of these numbers. The first version of
the offscreen passes copied the background for every group and used power-of-two textures without the NPOT extension;
an earlier version of the phone check measured it at 85 ms per frame for the same crop. The stencil change saves that
copy for every alpha group.

The phone check is `frameworks/Backports/tests/SpriteKit/crop_phone_main.m`, the target `SpriteKitCropPhone`
(`set_group("device")`, built with the `revenant::apple-ios` rule, which links with the pinned ld64 and runs on the
phone; the Xcode linker's output crashes there). It runs six scenes in three framebuffers: the offscreen passes, a
framebuffer the renderer attaches the stencil to, and a framebuffer with its own packed buffer. The scenes are one mask
with a child; one mask with a translucent child; nested crops with a translucent child after the inner crop; one mask
with Add, Multiply, Subtract and Screen children (the copying path); nested crops with a translucent sibling; and three
nested crops with a plain sibling. It requires the stencil output to differ from the offscreen output by at most one
level in every channel, and the scenes to be lit. The measured difference is 0 levels in all six scenes, in both
stencil framebuffers. It also draws frames through an `SKView` on the phone and requires that every frame binds the
view's own renderbuffer for presentation; that check failed on the commit before the renderbuffer fix (frame 0 bound
the depth-stencil buffer) and passes now. It is not run by `xmake test`; build it with
`xmake build -P . SpriteKitCropPhone`, copy the binary to the phone with `xmake l frameworks/SwiftUI/tools/device.lua
copy`, and run it with `xmake device run`, under the phone lock.

The emulator's GL (`--graphics software`) has no packed depth-stencil, no stencil and no NPOT extension, so
`spritekit_crop` runs the offscreen passes there, and it passes. On this emulator `glCopyTexSubImage2D` copies nothing
(the copied texture stays black, with no error; filed as revenant-ios/emulator#21), and `glGetFloatv(GL_COLOR_CLEAR_VALUE)`
and the framebuffer attachment queries fail. The renderer treats a failed attachment query as unknown, so it takes the
offscreen path and attaches nothing. The emulator case does not run a group with a non-alpha child blend mode, because
those copy the background.

The host comparison below runs the CPU rasteriser of the same draw list (`render_main.m`), which checks the mask rule,
the order of the groups and the parent alpha, and its negative control (a crop drawn without its mask) must differ.

Compared with `SKRenderer` (`spritekit_render`, the crop scenes):

| scenes | largest difference | mean difference | limit (largest, mean) |
| --- | --- | --- | --- |
| opaque mask, nil mask, nested, two-sprite union, hidden and transparent masks, z unit, alpha, rotated and moved, under a camera, threshold 0.04 and 0.06, texture ramp, parent of alpha 0.5 and 0.05 | 0 | 0 | 2, 2 |
| label mask (`Hg`, 120 points, one 400 point child) | 255 | 0.82 | 255, 1 |
| shape mask (an ellipse, one 400 point child) | 255 | 0.22 | 255, 1 |

The label and shape differences are the raster's edge pixels: an edge pixel whose alpha lies at the threshold is drawn
in one renderer and not the other, which is a full 255 in the crop. 386 of 120000 values for the label and 175 for the
shape. The limits in `spritekit_render_test.lua` are these measured values.

Open, not done:

- Blend modes other than alpha on the offscreen path copy the background, and the emulator copies nothing (#21), so
  the emulator case does not check them. The phone check does (Add, Multiply, Subtract and Screen, 0 levels).
- The copying path costs a full copy of the group's region per group on a GL without stencil. That cost is not measured
  on a device without stencil; the iPhone 3GS and 4 may be such devices, and their GL was not measured.
- The premultiplied layer path costs about 2.7 ms over the children on the iPhone 4S, the stencil 2.0 ms; both were
  measured with one crop size only.
- A crop inside a mask. The backport does not draw a crop inside a mask; the framework's behaviour is not measured.
- Nesting deeper than 8, and a group whose bounding box is larger than the texture limit on the offscreen path.
- The framework's own limit on nesting, and whether its masks are computed at the view's resolution.
- The phone check is a build target with a documented run, not a test in the `xmake test` run, and the view check reads
  the bound renderbuffer, not the pixels on the screen.

## Atlas: SKTextureAtlas

`SKTextureAtlas` loads the compiled atlas that Xcode's asset compiler writes (`name.atlasc`, a folder with a property
list and the packed sheets). `SKTextureAtlas8.m` reads the list with `NSPropertyListSerialization`, which iOS 6 reads
in binary as well, and `SpriteKitTextureAtlas7.m` is the class. Frames are textures of the sheet.

Scale of a frame: the file name of its sheet carries the scale. `in.1@2x.png` holds `@2x` frames, `in.1.png` holds 1x
frames. The list's `textureRect`, `spriteOffset` and `spriteSourceSize` are in pixels of the sheet, and SpriteKit divides
the offset and the source size by the sheet's scale to get points. The frame's name does not decide it: a frame called
`two.png` on a `@2x` sheet is half its pixel size, and a frame called `one@2x.png` on a 1x sheet is not divided. Measured
on the Mac with `TextureAtlas` (the asset compiler in Xcode): a 24 by 20 pixel `@2x` frame with `spriteSourceSize` 24 by
20 has size 12 by 10 points, and a 16 by 8 pixel `@2x` frame has size 8 by 4.

- `textureRect` is the frame's pixel rectangle normalised to the sheet, with the origin at the bottom left, as SpriteKit
  reports it. `size` is the frame's untrimmed size in points.
- A trimmed frame is drawn at its offset in points: its bottom-left corner sits at the offset from the sprite's
  bottom-left corner, scaled by the sprite's size over the texture's size. Its image is the rectangle's size in pixels
  divided by the scale. A rotated frame is stored turned 90 degrees in the sheet: its unrotated image is the rectangle's
  height by its width, and the sheet point `(sx, sy)` (from the rectangle's top-left) holds image point
  `(ix, iy) = (sy, imageHeight - 1 - sx)`. The draw path takes the geometry in points and the sheet coordinates in pixels.
  Plain frames take the ordinary path.
- `textureNamed:` looks up candidates in this order: the exact name; then, for a screen of scale s, `name@Sx~device.png`
  and `name@Sx.png` for the scales S the screen uses, then `name.png`. A name with `@` or ending in `.png` is looked up
  as it is (with `.png` added where needed). `~device` is `~iphone` on an iPhone and `~ipad` on an iPad. On a 2x screen
  the scales are 2, then 1: a frame that exists only as `@3x` is not used. The order is measured on the Mac at scale 2:
  - a `@3x`-only frame `f` gives the placeholder (`textureNamed:@"f@3x.png"` finds it);
  - with a 1x frame `g.png` and a `@3x` frame `g@3x.png`, `g` gives the 1x frame;
  - with `k@2x.png` and `k@2x~iphone.png`, `k` gives `k@2x.png` on the Mac, which is not an iPhone, and the explicit
    name `k@2x~iphone.png` gives the `~iphone` frame.
  On a 1x screen the backport uses the 1x frame, then `@2x`, then `@3x`, so that a frame that exists only as `@2x` is
  drawn at its points size. That order is not measured: the Mac is a 2x screen, and no 1x firmware is installed for the
  emulator. The `~ipad` choice on an iPad is not measured on an iPad; `spritekit_atlas_2x` covers the iPhone rule.
- `textureNames` lists the frames in the list's order, then the aliases of each frame, as SpriteKit lists them: a frame
  with an alias is found by both names and both are listed.
- A frame whose sheet cannot be read gives the placeholder, as an unknown name does. A subimage without a name, or with
  a size that cannot be read, is skipped and does not raise.
- Sheets are held by the atlas that loaded them and by every texture drawn from them. A second `atlasNamed:` of the same
  folder returns the same atlas while any atlas or texture of it is alive, so the textures are the same objects.
  A texture keeps its sheet even when its atlas has been released; the atlas does not keep the textures.
- Preloading (`preloadWithCompletionHandler:` and `preloadTextureAtlasesNamed:withCompletionHandler:`) runs on a background
  queue. It decodes each sheet once, into the one image that the atlas keeps, so the first use does not decode again.
  The handler is called off the main thread; Apple's queue is not identified. A sheet stays in memory while the
  application keeps its atlas (or a texture of it); when both are released, the sheet is released, and the next
  `atlasNamed:` reads it again. Apple's release rule is not measured.
- `atlasNamed:` reads `name.atlasc` from the main bundle. An uncompiled `name.atlas` folder gives an atlas with no names,
  as on the Mac.
- `atlasWithDictionary:` takes `NSURL`, `NSString` and `UIImage` values, one texture each. Any other class raises
  `NSInvalidArgumentException`, as SpriteKit does.

Checked against the macOS SpriteKit:

- `spritekit_atlas_2x` (host, `atlas2x_apple_main.m` and `atlas_backport_main.m`, test `spritekit_atlas_2x`): the sizes,
  normalised rectangles and the selections of a compiled `@2x` atlas and of a ladder of 1x, 2x and 3x sheets agree with
  SpriteKit's on the Mac; the 1x and iPad rules are the backport's own and are marked so in the test.
- `spritekit_atlas`, `spritekit_atlas_scale` (host): the names, sizes and normalised rectangles of a compiled test atlas,
  and of a folder with `foo.png`, `foo@2x.png` and an alias, agree with SpriteKit's.
- iOS 6.1.3 emulator, `spritekit_atlas`: a plain, a trimmed and a rotated 1x frame, each 12 by 12 pixel grid agrees with
  SpriteKit's drawing of the same atlas to 2 levels; the negative control fails.
- iOS 6.1.3 emulator, `spritekit_atlas_2x`: the plain, trimmed and rotated `@2x` frames have their sizes in points and
  each 12 by 12 grid agrees with SpriteKit's drawing to 2 levels; the negative control fails. On the previous commit the
  sizes are doubled and the grids differ by up to 251 levels.
- iOS 6.1.3 emulator, `spritekit_atlas_more`: the scale choice, the alias, the placeholder for an unreadable sheet, the
  sharing of atlases and the off-main-thread preload; its negative control fails. On the previous commit the same case
  fails: the loader raises on a subimage without a name.
- iOS 6.1.3 emulator, `spritekit_atlas_preload`: after the preload the atlas still holds its sheet, the texture uses the
  same image, and the first use is faster than a cold first use: 6.2 ms against 41.9 ms on the emulator, including the
  draw. The negative control fails.
  On the previous commit the sheet was released after the preload and the first use cost the same as a cold one
  (41.8 ms against 40.2 ms).

The draw checks are on the emulator; the host compares the metadata only, because on the Mac the sprite's draw is
SpriteKit's own.

Not matched:

- `.spriteatlas` folders in an asset catalog (`Assets.car`) are not read. The catalog reader looks up one rendition by
  its name and cannot list the members of a group, so a sprite atlas in a catalog is not read by this backport.
- The queue that SpriteKit's preload handler runs on is not identified; this backport uses a background queue.
- `atlasWithDictionary:` does not pack the images into a sheet. SpriteKit packs them, so its `textureRect` of each
  texture is a packed rectangle of a sheet, while this backport gives each texture the whole image. The drawn pixels
  are the same.
- The pixels of the placeholder for an unknown name.
- Trimmed frames under `centerRect` (nine-slice): the trim is not applied there.
- The 1x and 3x selection rules above, the iPad `~ipad` choice and the release rule of a preloaded sheet are not measured
  on a device or on Apple's system.
- The memory of one decoded copy of a sheet is not measured; the copy is one by construction (the decoded image is the
  only one kept, and the file's image is released when decoding ends).
- A crop or a draw inside a frame of a trimmed atlas is not measured beyond the grids above.

Cost: a plain scene of eight sprites, four with a texture and four with a colour, measured on the iPhone 4S with the
render path before and after this change: 2.52 and 2.52 ms per frame before, 2.53 and 2.52 ms after. The only added
work for a plain sprite is one call that reads whether its texture is a frame, and it is within the noise.

The atlas frame draw path changed after that measurement (points for the geometry, pixels for the sheet coordinates,
and the frame's scale from its sheet). Its per-sprite arithmetic is the same, but it has not been measured on the
phone: the phone benchmark does not draw atlas frames. The number is open until it is measured.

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

### The view, the context and large textures

- The view draws at the screen's scale. Its `contentScaleFactor` and its layer's `contentsScale` follow the window's screen
  unless the application sets `contentScaleFactor`; a value the application sets holds. A change of either rebuilds the
  renderbuffer. Measured on the iPhone 4S emulator image (screen scale 2): before, the view and its layer were at 1; now
  they are at 2.
- While the application resigns active or enters the background, the view stops its display link after a `glFinish`, so
  no GL call is made in the background; it resumes when the application is active again. The scene's `paused` property
  is not changed. Measured: the scene stops stepping and steps again after activation.
- A frame saves the current EAGL context, draws in the view's context and restores the saved one. The renderer takes its
  context in `initWithContext:`, makes it current only for its own calls, and frees its textures and buffers in its
  context. The view deletes its framebuffer and renderbuffer in `dealloc`.
- A texture larger than `GL_MAX_TEXTURE_SIZE` (2048 on the emulator and on the older devices) is split into tiles of that
  size minus two pixels, with one pixel of overlap on each interior edge, so bilinear sampling at a tile's edge reads the
  neighbouring texel as it does in the whole image. The batch builder splits each quad at the tile boundaries, and the vertex shader maps the
  tile's part of the image to its texture. A texture within the limit is one tile, as before. Measured on the emulator
  (limit 2048): a 2088-pixel texture draws across its tile seam with no differing column. On the host the limit is 16:
  the comparison with `SKRenderer` has no differing pixel, and with tiling turned off the upload check fails.

### Measured against SKRenderer

`frameworks/Backports/tests/SpriteKit/render_main.m` renders 53 scenes with the Mac's `SKRenderer` into an RGBA texture and
with the backport's batches, rasterised on the CPU (`frameworks/Backports/tests/spritekit_render_test.lua`). The
comparison is of the batch rules on the macOS node objects; the backport's own node classes are not in the host build.
Each scene is compared pixel by pixel. The sprite, blend, z-order, scale-mode, centerRect and texture scenes agree within
2 levels of 255; the label and shape scenes agree within the limits in "Labels and shapes". The host harness models the
GL texture limit at 16 pixels: a run whose upload would exceed it fails the test.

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

No known gap remains among the sprite and texture scenes of `spritekit_render`.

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
- The size is in points. `textureWithImage:` of a `UIImage` at scale 2 takes the image's point size (a 64 by 32 pixel
  image gives 32 by 16; the backport gave 64 by 32 before, and the emulator measures the fix). `textureWithCGImage:` has
  the image's pixel size, and a sub-texture's size is its rectangle of the parent's point size.

### Labels and shapes

`SKRaster8.m` (host-compilable) rasterises a label or a shape into a premultiplied bitmap, which the builder then draws as a
quad in the node's space, with the node's alpha and blend mode. The raster is cached on the node (associated object),
keyed by the properties that change it (the text, font, size, colours, alignments; the path, line width, glow width,
caps, joins, miter limit), so a frame that changes nothing does no text layout and no drawing.

The raster is made at the density it is drawn at:

- The density is the device pixels per point along each axis of the node (from its transform and the view's pixel
  size), rounded up to a quarter octave (2 to the power of k over 4). A scale action therefore re-rasterises at most four
  times per doubling of its scale.
- A cached raster is reused while it is at least as fine as needed and at most four times finer. Shrinking a node does
  not re-rasterise until the raster is four times too fine.
- The raster is limited to 2040 pixels per side; a larger label or shape is drawn at a lower density.
- The node's origin is moved to a whole device pixel when the quad is placed, so the ink of a label starts on the pixel
  grid. The framework does the same (see below).
- The glow width is converted to device pixels, and its distance is an exact distance transform over the stroke's
  pixels (a linear pass per row and column), so a large glow costs the same as a small one.

What the framework does, measured on the Mac with `SKRenderer`:

- Defaults: a label with no font set uses `HelveticaNeue-UltraLight` at 32 points, white, centred horizontally and on the
  baseline. A shape has a clear fill, a white stroke of width 1, no glow, butt caps, bevel joins and a miter limit of 0.5.
  The backport's classes use the same defaults.
- Label alignment, with `A` the font's ascent and `D` its descent (both from the font): the horizontal `center`, `left`
  and `right` put the centre, the left edge and the right edge of the line at the node's x. Vertically `baseline` puts the
  baseline at the node's y, `top` puts it at `y - A`, `bottom` at `y + D`, and `center` at `y - (A - D) / 2`. At 40 points
  Helvetica with `Hg`: ascent 30.8, descent 9.2, and the measured glyph rows agree with these within a pixel.
- Label origins snap to whole pixels. The ink of a label at x 100.25 starts one column to the right of one at 100.0, and
  the rows change between 100.25 and 100.5. The backport snaps the node's origin the same way.
- Shape line width 0 draws no stroke. The stroke is centred on the path. A red fill with a 4-point white stroke on a
  60-point square, at the edge row, has the stroke covering two points either side of the edge.
- Glow: the glow is drawn over the fill, so it shows inside the shape too. Its intensity falls linearly from about 0.93 next
  to the stroke, to zero at about `glowWidth + lineWidth / 2` outside the path and about `glowWidth` inside it (measured on a
  4-point stroke with a glow of 10: zero at 12 points out and 10 in).

Compared with `SKRenderer` (`spritekit_render`, 53 scenes in all, the label and shape scenes included; the last column is
the limit the test enforces):

| scenes | largest difference | mean difference | limit (largest, mean) |
| --- | --- | --- | --- |
| labels at 1x, default font (`HelveticaNeue-UltraLight`) | 245 | 0.92 | 255, 5 |
| labels at 1x, Helvetica 40, centre and baseline, and the other alignments | 228 to 255 | 0.78 to 2.59 | 255, 5 |
| labels, alpha 0.5 | 115 | 0.20 | 255, 5 |
| labels scaled 1.5 by 0.75, and scaled 0.3 | 214 and 191 | 1.02 and 0.19 | 255, 5 |
| labels at a 2x view (400 by 400 pixels for 200 points) | 255 | 0.78 | 255, 5 |
| shape fill and stroke | 88 | 0.69 | 100, 1 |
| shape default colours (circle) | 49 | 0.24 | 100, 1 |
| shape glow 10 | 72 | 2.03 | 255, 3 |
| shape glow 10 at a 2x view | 67 | 2.01 | 255, 3 |
| textures over the GL limit (tiles of 16 pixels on the host) | 0 | 0 | 2, 2 |

Before the raster changed, the same 1x label scenes measured 203 to 255 (largest) and 1.03 to 2.69 (mean), with the
alpha-half label at 0.26, so the device-density snap changes the means by a few tenths either way and the largest
differences stay at the glyph edges. At a 2x view, rasterising at one pixel per point (a scratch copy with the density
forced to 1) leaves 7701 pixels over two levels, against 2871 with the device density; the glow does not change.

The limits in `spritekit_render_test.lua` are these measured values, so a regression fails. They are not a claim that labels
are pixel-exact.

On the emulator (`spritekit_labels`, SwiftShader), the ink of `Hg` at 20 points is 94 pixels at one pixel per point and 378
at a 2x view: a ratio of 4.02, which is the device density. The shape's fill is red at its centre, its stroke is white
on its centre line, and the glow's pixel at x 14 (6 points outside the path) is 154, at x 10 is 59, and at x 3 is 0
(`spritekit_labels`).

Glow, measured on row 100 of the 4-point stroke with a glow of 10 (`render_main.m` profile, scratch): on the outside the
framework's glow falls about 23 levels per point and reaches 0 at x 37; the backport falls 24 levels per point and reaches
0 at about x 37.5, so the zero crossing is within half a point. Inside the box the framework falls 33 levels per point
and the backport 24, so the interior differs most, and that is the mean difference of about 2. The two-point offset the
review reported is not reproduced on this scene.

Not built, or not matched:

- The glow's interior falloff is a linear distance ramp; the framework's is steeper inside the path (33 levels per point
  against 24). The mean difference of about 2 comes from that.
- The re-rasterisation bound (four times per doubling) is by construction; no test runs an action that scales a label
  through the bound and counts the rasters.
- Multi-line labels, label wrapping, and fonts that the device does not have (they fall back to Helvetica) are not checked.
- The device path (CoreText on the phone) is exercised on the emulator (`spritekit_labels`) and not on the phone.

### Cost on the A5

The steady state allocates no object per node per frame: the children array is cached and changes only when the tree
changes, the draw list is a C array reused between frames, and the texture cache is a map table keyed by the token.
The GL layer sends one vertex buffer per frame and one bind and one draw per run; the bound texture, the tile uniforms
and the blend state are cached, so a run changes only what differs from the run before.

Measured on an iPhone 4S (iOS 6.1.3) with `SpriteKitSpriteBenchmark` (`frameworks/Backports/tests/SpriteKit/sprite_benchmark.m`):
the nodes move in a 320 by 480 scene at aspect fill for 10 seconds each, frames are counted in `update:`, and the process's
CPU time per frame and resident memory are read at the end. The sprites alternate a 16-point textured sprite and a 12-point
coloured one over seven z levels; the labels are 14-point `Hg` in sixteen hues.

| nodes | before: fps, CPU ms per frame, MB after | after: fps, CPU ms per frame, MB after |
| --- | --- | --- |
| sprites 100 | 59.7, 4.77, 8.0 | 59.9, 4.46, 7.7 |
| sprites 300 | 60.1, 8.53, 8.6 | 60.1, 7.34, 8.3 |
| sprites 1000 | 38.1, 26.27, 10.0 | 48.7, 20.52, 9.3 |
| labels 100 | 59.1, 6.13, 11.8 | 59.6, 5.55, 11.5 |
| labels 300 | 58.8, 13.07, 17.5 | 58.8, 11.53, 17.0 |
| labels 1000 | 20.7, 48.30, 42.1 | 24.1, 41.50, 40.7 |

"Before" is this change without the GL state cache; "after" is with it. The committed HEAD was not run on the phone, because
its view and raster paths are not the ones measured here. Each row is one run of the benchmark on the phone, with the same
benchmark code.

Where the time goes (temporary timers around the three parts, removed afterwards), at 1000 sprites: the scene step 5.0 ms,
of which most is the benchmark's own `update:` (about a dozen messages per node), the draw-list build 7.4 ms, and the GL
pass 13.3 ms before the cache and 7.1 ms after it. At 300 labels the first frame rasterises them and uploads their
textures, about 190 ms in all; that is the 58.8 fps, and the steady state is 11.5 ms per frame with the frame budget at
16.7 ms.

The aim, 60 frames per second with a few hundred sprites, is met at 300 sprites (60.1 fps, 7.3 ms per frame). With 1000
nodes the rate is 48.7 (sprites) and 24.1 (labels), so the next costs are the per-node property messages in the build and
one texture bind per run: the benchmark alternates textures, so it has about one run per quad. An atlas, which merges
runs of one texture, would remove most of the second.

### Not checked

- The GL layer runs on the emulator (`spritekit_view`, `spritekit_textures`, `spritekit_labels`: readback of the view's
  state, of a texture across the GL limit, and of labels and shapes) and on the phone (a screenshot of the 1000-sprite run
  shows the sprites drawn at the phone's 640 by 960 pixels). It is not compared pixel by pixel with the host rasteriser
  on the phone.
- The emulator's drawable does not follow the layer's `contentsScale`: with the scale at 1 the renderbuffer stayed at 640
  by 960, so the drawable's size for a changed scale is not checked on the emulator. It is a phone check.
- The placeholder texture and the physics bitmap check their allocations on the device only; the host does not compile them.
- ResizeFill is not compared with the framework.
