# GameplayKit on iOS 6

GameplayKitBackports supplies the GameplayKit classes that iOS 6.1.3 lacks and that the SDK marks as introduced in iOS 10
or earlier, or with no release declared: `GKAgent`, `GKAgent2D`, `GKAgent3D`, `GKCompositeBehavior`, `GKDecisionNode`,
`GKDecisionTree`, `GKMinmaxStrategist`, `GKMonteCarloStrategist`, `GKNoise`, `GKNoiseMap`, `GKScene`,
`GKSKNodeComponent`, and `GKSCNNodeComponent`, which the SDK introduces in iOS 11 and which is built with its SpriteKit
counterpart.
The classes are in `frameworks/Backports/src/GameplayKit/`. The framework is absent from the iOS 6.1.3 image, so these
classes are ours. Where the class is a value, a container or a search, it does what Apple's does; where Apple's result
depends on an algorithm the headers do not give, the section below says what differs.

The oracle is GameplayKit on macOS 27. Each comparison host test compiles one program twice: once against the macOS
framework, and once against the backport, whose classes are renamed `Revenant<Name>` by `tests/GameplayKit/host_names.h`
in the same process. The two outputs must agree line for line, except the lines the test lists as known differences.

## Checks

| Test | What it compares | Result |
|---|---|---|
| `gameplaykit_agent` | defaults, properties, speed setter, composite behaviour, NSSecureCoding of the agent's rotation | 35 lines agree |
| `gameplaykit_goals` | each goal kind, as a property of one step (direction and sign) | 9 agree, 6 known differences (see Agents) |
| `gameplaykit_tree` | learned answers, value, predicate and weighted branches, count errors, root answers | 18 lines agree |
| `gameplaykit_strategist` | minmax best move and value on a Nim game, nil cases, live model unchanged, no-score model, Monte Carlo's winning move | 23 lines agree |
| `gameplaykit_minmax` | minmax root values at depths 4, 6 and 8 on take-1-to-3 games from 1 to 9 stones | 27 lines agree |
| `gameplaykit_tree_numeric` | untied numeric layouts value by value; tied layouts by their examples; non-number answers, plain-object actions, archive round trip | all lines agree |
| `gameplaykit_noise` | constant, checkerboard, cylinders and spheres samples; transforms and arithmetic; noise map grid, interpolation, set and clamp; gradient noise properties; seeds | 32 agree, 2 known differences (see Noise) |
| `gameplaykit_components` | the node components, their copies and coding, entity lookup, scene containers, a missing scene file | 25 lines agree |

The negative controls were run by hand. With the implementation of `GKAgent` left out of the build, the agent program
does not link (`_OBJC_CLASS_$_RevenantGKAgent2D` is undefined). With the default weight of a composite changed from 1.0
to 0.5, the agent program reports the one line where the weight is printed. `gameplaykit_compare.lua` also fails when a
class of `src/GameplayKit/` is missing from `host_names.h`, so a host build cannot define a class twice.

The runtime case `gameplaykit_classes` (`backports_runtime/gameplaykit_classes`) runs on the iOS 6.1.3 emulator. It checks
the seek agent's step, the composite, the learned tree, minmax on Nim, the checkerboard, the grid map and the scene. It
has the negative control the runtime driver requires. It passed on the emulator (`runtime run on iPhone4,1 6.1.3 in 52.4
host s, pass`).

## Behaviours

`GKCompositeBehavior` holds behaviours with their weights. `behaviorWithBehaviors:` gives weight 1; `andWeights:` pads a
short list with 1.0 and ignores a long one (both measured). A nil behaviour raises `NSInvalidArgumentException`, a
subscript past the end raises `NSRangeException`, an unknown behaviour has weight 0, and `copy` returns a `GKBehavior`
holding the composite's own goals, as on macOS.

## Decision trees

`GKDecisionTree` learns with binary splits. A candidate is `attribute == value` (the value's branch against the rest) or,
for an attribute whose examples are all numbers, `attribute <= t` with `t` the midpoint of two adjacent distinct values.
The candidate with the largest information gain is taken. Where several candidates tie, the backport picks one with its
random source (`sharedRandom`, seeded the same in every process). A leaf's attribute is its action. A branch that no value
matches takes the `other` branch, so an unseen string goes to the branch that is not equal to the values it was tested
against.

Query rules (measured on macOS): a numeric node compares the answer as a number; an answer that is not a number, nil or
NSNull takes the lowest threshold branch, as macOS did for `far`, NSNull, NSDate and a missing key. Equality nodes
compare with `isEqual:`. The answer is the action of the leaf reached; a root without branches answers nil.

Measured on macOS, and the reason the learner is not a reproduction:

- macOS does not maximise information gain. On the layout 10 A, 30 B, 60 A the split `== 30` has gain 0.918 and macOS took
  `== 10` (gain 0.25). So its choice among candidates is not the gain rule.
- macOS picks among tied candidates in a way that does not reduce to the candidate order. Over 30 processes the layouts
  5 20 80 and 5 10 15 20 gave the same tree every time, while 10 20 30 40 (ABAB) and 10 30 60 gave two different trees
  across processes. Within one process, 200 trees were identical.
- With two distinct values macOS took the equality test on the lower value, and with more values it often took a threshold.

The comparison test (`gameplaykit_tree_numeric`) holds the untied layouts and the non-number answers to macOS value by
value. For a tied layout macOS itself can answer differently in two runs, so the test asks both for what every such tree
must give: each example is answered with its own action, and any other value with one of the learned actions. Between two
examples of a tied layout the backport can answer with another action than macOS.

Secure coding: the branch and node decode with `decodeObjectOfClasses:forKey:`. The classes allowed are NSString,
NSNumber, NSData, NSDate, NSNull, NSArray, NSDictionary, NSSet, NSURL and NSPredicate. A value of another class in an
archive fails to decode. Values and actions are compared with `isEqual:` and held in arrays, so an object without
`copyWithZone:` works as an action (measured: a plain NSObject action learned and returned, as it does on macOS).

Export and import use an NSKeyedArchiver archive, not Apple's format (Apple's export call did not finish in the probe).
An unarchive that raises returns nil with an NSError.

The SDK declares the `error:` parameter as `NSError * _Nullable`; the implementation takes a pointer to a pointer, and the
file silences the resulting `-Wmismatched-parameter-types` warning.

## Strategists

Both strategists stop at a position where `isWinForPlayer:` or `isLossForPlayer:` is YES for the player searched for. Neither
calls `gameModelUpdatesForPlayer:` there (measured on macOS with a model that still offers moves after a win). A root that
is already won or lost returns nil with no update call.

`GKMinmaxStrategist`: depth default 1 (measured). macOS applies and unapplies on a copy of the application's model and
leaves the live model unchanged (measured by object identity), and so does the backport. minmax returns nil for a model
without `scoreForPlayer:`, even at depth 1 (measured); Monte Carlo does not need it. Players are matched by identity. Each
candidate's `value` is the minimax value. Below the root the search is alpha-beta; each root move is searched with the full
window, so the root values are exact. The values match macOS on 27 positions (Nim-like take-1-to-3 games from 1 to 9
stones at depths 4, 6 and 8; `gameplaykit_minmax`).

Cost, measured on the host with the benchmark game (take 1 to 3 from 17 stones, the best move's root search): depth 6
went from 1092 to 112 update calls, depth 8 from 8016 to 512 update calls, and the time went from about 2 ms to under 1 ms
(clock granularity).

`GKMonteCarloStrategist`: UCT with budget 15 and exploration 4 by default (measured). macOS copies the model for every
playout and never unapplies (measured), and so does the backport. Playouts stop at terminal positions. The result is the
most visited root move; random, so only the winning move of clear positions is compared (Nim with 4, 5 and 7 stones).

## Agents

`GKAgent2D` and `GKAgent3D` hold a position, a velocity and an orientation, and `updateWithDeltaTime:` moves them by the
summed, weighted forces of their behaviour. Defaults match the macOS framework: mass 1, radius 0.5, maximum acceleration
1, maximum speed 1; the 2D rotation starts at pi/2; the 3D rotation starts with the columns (0,0,1), (0,1,0), (1,0,0), and
`rightHanded` is YES. Setting `speed` sets the velocity along the heading, as Apple's does. In 3D the first column of the
rotation is the heading, which follows the velocity.

Known difference: Apple's agents steer by a heading, not a point mass. The backport steers the velocity directly, so from
rest an agent facing away from a target does not move the same way. The six goal lines the comparison lists (flee, seek,
separate, intercept, stay on path and reach target speed from rest) are the ones that show it.

OpenSteer check (`SimpleVehicle`, MIT; the repository's COPYING.OPENSTEER gives the licence, copyright Sony Computer
Entertainment America, 2002 to 2005, Craig Reynolds). Its seek update, with the cone limit at low speed and smoothing,
was simulated against macOS on four seek scenarios:

- Scenario with the target straight ahead (0,10), maximum speed 2, acceleration 1, step 1: the normalised-force variant
  matches all six steps exactly (error 0.0000). The truncated-force variant is off by 0.016.
- Off-axis targets, with their steps of 0.5 and 0.25: the best variant is off by 0.09 (target (5,5), speed 1, acceleration 2,
  step 0.5), and by 6.2 and 0.69 for (10,0) and (-3,4). The macOS trajectories turn more slowly than the model.

The model fits straight-ahead seeks and not the general case, so the point mass stays. The numbers are in this section and
the OpenSteer source is not in the repository.

Path following: the backward goal aims at the start point of the current segment (`segment`), as the forward goal aims at
its end point (`segment + 1`). The previous version aimed one point before it.

Archive: the archive of an agent keeps every property, which is more than macOS keeps (macOS keeps only the rotation).
This is deliberate.

Goals: the weight of a goal multiplies its force, and a composite's behaviours scale their goals in turn. A goal with a
missing agent, or an agent of the other dimension, gives no force here; Apple's answer was not measured. Obstacles are used in
2D as circles and polygons, and in 3D as spheres. Wander draws its jitter from `arc4random_uniform`, not from the agent's
random source, so a seed does not reproduce it.

## Scenes

`GKScene` is a container: `entities` in insertion order (a duplicate is kept, as on macOS), named graphs, and a root node.

Lookup (measured with an interposer that records the files opened): `sceneWithFileNamed:` looks for `.sks` in the main bundle,
then `.scn`. A name with an extension is not found. A file that is not found gives nil.

Loading is not built. For a found file the backport raises `NSInternalInconsistencyException` ("the scene file reader is not
built"). This exception is a gap, kept until the reader is built in its own issue. Neither `.sks` nor `.scn` files were
read: macOS also returned nil for every file made in the probes (a plain SpriteKit scene, a GKScene archive, and an
SKScene archive with GameplayKit keys), so the key that macOS reads the GameplayKit data from is not known.

What a `.sks` file is (from a file made with the macOS SpriteKit, `SKScene` archived with NSKeyedArchiver and loaded by
SpriteKit's `nodeWithFileNamed:`): a binary keyed archive whose top dictionary has the key `root`, with the scene object
as its value. The objects are of the classes `SKScene`, `SKLabelNode`, `PKPhysicsWorld`, `PKPhysicsBody`, `NSArray`,
`NSDictionary`, `NSValue` and `NSMutableArray`. The scene's own properties are stored under their names (for example
`affectedByGravity`, `linearVelocity`, `gravity`, `speedMultiplier`), with the physics body as a separate object.

A GKScene archived by NSKeyedArchiver has the keys `_entities` and `_graphs` and no root node.

## Node components

`GKSKNodeComponent` holds an `SKNode`; its copy holds a copy of the node, which is what macOS does (measured).
`GKSCNNodeComponent` holds an `SCNNode` and its copy shares it, as macOS does. Both decode the node with
`decodeObjectOfClass:forKey:` and the node's class, so an archive holding another class fails. `GKEntity` finds both by class,
as in the components test.

## Not checked

- Agent trajectories beyond the OpenSteer comparison above; Apple's own heading rule was not recovered.
- The remaining tie rule of the decision tree, and the macOS answers for mixed types in one tree.
- Monte Carlo's move choice beyond the three positions; `seamless` maps, turbulence, terraces, displacement and rotation.
- Scene files: the reader, and the key macOS reads GameplayKit data from.
- Any run on a device beyond the emulator runtime case.
