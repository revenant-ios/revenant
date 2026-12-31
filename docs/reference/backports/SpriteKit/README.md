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
- Physics: `applyForce:duration:`, `applyForce:atPoint:duration:`, `applyTorque:duration:`,
  `applyImpulse:duration:`, `applyImpulse:atPoint:duration:`, `applyAngularImpulse:duration:`, `changeMassTo:duration:`,
  `changeMassBy`, `changeChargeTo/By`, `falloffTo/By`, `strengthTo/By`. There are no physics bodies (see the plan below).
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

## Physics: measured on macOS, not built

The physics world is not built in this round. What the macOS framework does was measured by
`frameworks/Backports/tests/SpriteKit/physics_oracle_main.m` (run through `SKRenderer updateAtTime:`, 60 frames a second)
so that a later implementation compares the same quantities:

- Units: a circle of radius 10 points has an area of 0.0140, which is its area in square metres at 150 points to the
  metre (π·10² / 150² ≈ 0.01396). Its `mass` is that area times `density` (1 by default), so mass is in kilograms.
- Gravity: the default is (0, −9.8) metres per second squared, which is about −1470 points per second squared at 150
  points to the metre. Free fall from rest over 15 frames reaches about −387 points per second; over 60 frames about
  −1420. After a quarter second the position is 146.6, against 154.1 from the closed form: about 7 points apart. The
  framework steps the world in its own way, so the comparison is on velocity and on the quantities below. The tolerance
  is not set yet: it has to come from the framework's own difference between two runs with the same frames, measured
  before an implementation is compared with it.
- Impulse: `applyImpulse:(10, 0)` on the mass 0.0140 gives a velocity of 713.8 points per second, which is impulse ÷ mass
  with the impulse taken in points. In the first updated frame the body moved 23.8 points, about twice the 11.9 that the
  velocity gives over one 1/60 step. The cause is not identified; the measurement is recorded as it is.
- Contacts: a radius-10 circle dropped on an edge loop of a 400-point square gives two `didBeginContact` and one
  `didEndContact` over five seconds (a bounce), and it does not report `resting` by then. Contacts are compared by count
  and by the pair of bodies, not by the frame of each event.
- Resting: the framework's `resting` flag is not set while the body still bounces, so the comparison is made after the
  body has stopped moving, with `resting` read at that time.

A physics implementation must reproduce these quantities; it does not have to reproduce the framework's step values.

SpriteKit's physics (`SKPhysicsBody`, `SKPhysicsWorld`, `SKPhysicsContact`, `SKPhysicsJoint`, `SKFieldNode`, and the body
actions above) is not built. The plan:

- **Engine and pin.** The repository already pins Box2D 2.2.1 (`packages/b/box2d`, zlib licence) for the UIKit dynamics
  backport, and says PhysicsKit on iOS 7 carries this release. That makes it the first candidate: the same package serves
  both, and the macOS oracle may run the same engine version. Its licence file must be in `LICENSES/` with a REUSE
  annotation if it is not there yet. A newer Box2D (v3, MIT) would need its own package, a new licence entry, and a check
  that its C11 atomics link on iOS 6.
- **Classes.** `SKPhysicsBody` (shapes from circle, rectangle, path or texture; dynamic, mass, friction, restitution,
  damping, bit masks, gravity, rotation, pinning, resting and velocity), `SKPhysicsWorld` (gravity, speed, contact
  delegate), `SKPhysicsContact` (begin and end, with the bodies and the point), `SKPhysicsJoint` (pin, spring, fixed,
  sliding, limit), `SKFieldNode`, and the body actions listed above. Each class is written as a value-holding part
  first, then the world step.
- **Frame.** The world steps between `didEvaluateActions` and `didSimulatePhysics`, copying node transforms into bodies
  and back. The step size and sub-stepping are measured from the framework, not assumed.
- **Comparison.** The macOS framework runs a scene with bodies through `SKRenderer updateAtTime:`. The backport runs the
  same scene on the same nodes and compares positions, angles, contact order and counts after each frame, to a tolerance
  set by a first measurement of the framework's own rounding. Joints and contacts get their own scenes.
- **Limits to state when built.** No physics on the device is tested until the phone runs the comparison; the frame cost
  on the A5 is measured on the device, not on the host.
