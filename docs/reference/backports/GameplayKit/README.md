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
| `gameplaykit_strategist` | minmax best move and value at depths 1 and 10 on a Nim game, nil cases, Monte Carlo's winning move | 20 lines agree |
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

## Agents

`GKAgent2D` and `GKAgent3D` hold a position, a velocity and an orientation, and `updateWithDeltaTime:` moves them by the
summed, weighted forces of their behaviour. Defaults match the macOS framework: mass 1, radius 0.5, maximum acceleration
1, maximum speed 1; the 2D rotation starts at pi/2; the 3D rotation starts with the columns (0,0,1), (0,1,0), (1,0,0), and
`rightHanded` is YES. Setting `speed` sets the velocity along the heading, as Apple's does. In 3D the first column of the
rotation is the heading, which follows the velocity; the other columns are the right-handed frame with the up axis
(0,1,0), as measured on macOS for a velocity along +z.

Known difference: Apple's agents steer by a heading. Their rotation turns toward the goal and their speed grows along the
heading, so from rest an agent facing away from a target does not move toward it on the first step. This backport steers
the velocity directly, as a point mass with the forces of Reynolds' steering behaviours. For the same goal the
trajectories therefore differ from the first step on. The six goal lines the comparison lists (flee, seek, separate,
intercept, stay on path, and reach target speed from rest) are the ones that show it. The 2D heading convention is
reproduced; the speed curve is not. The trajectory of Apple's heading model was not reverse engineered.

Archive: on macOS the archive of a `GKAgent2D` keeps its rotation and loses its position, velocity, mass, radius,
speeds and behaviour (measured), and a `GKAgent3D` restores its default handedness. This backport keeps every property
in the archive, which is the contract NSSecureCoding states. A `GKBehavior` is not NSCoding and is not archived, as on
macOS.

Goals: the weight of a goal multiplies its force, and a composite's behaviours scale their goals in turn. The backport gives no
force for a goal whose agent is missing or of the other dimension; Apple's answer for that case was not measured. Obstacles are used in 2D as circles and polygons, and in 3D as
spheres; a 2D polygon obstacle is not used by a 3D agent. Wander draws its jitter from `arc4random_uniform`, not from the
agent's random source, so a seed does not reproduce it.

## Behaviours

`GKCompositeBehavior` holds behaviours with their weights. `behaviorWithBehaviors:` gives weight 1; `andWeights:` pads a
short list with 1.0 and ignores a long one (both measured). A nil behaviour raises `NSInvalidArgumentException`, a
subscript past the end raises `NSRangeException`, an unknown behaviour has weight 0, and `copy` returns a `GKBehavior`
holding the composite's own goals, as on macOS.

## Decision trees

`GKDecisionTree` learns from examples with ID3: each node tests the attribute with the largest information gain, ties go
to the earlier attribute, and a leaf's attribute is the action. A branch is a value, a predicate (evaluated on the
answer) or a weight (a random draw from the tree's random source). `findActionForAnswers:` follows the branch that
matches the answer for each node's attribute and returns the leaf's attribute, or nil when no branch matches or the root
has no branches (measured for the root case). Learned trees answer their examples as macOS does (measured).

Differences:

- An answer with a value no branch has gives nil. On macOS the same learned tree returned an action (the answer `distance`
  99 gave `jump`), so Apple's fallback for unseen values is not reproduced.
- Examples, actions and attributes that disagree in number: macOS logs the mismatch and returns a tree; the backport logs
  and returns a tree whose root has no branches, so every answer is nil.
- All actions equal: macOS aborts the process with an uncaught C++ exception; the backport returns that action.
- `exportToURL:error:` and `initWithURL:error:` use an NSKeyedArchiver archive, which is not Apple's format. The macOS
  export and import calls did not finish in the probe, so Apple's file format is not known and files are not
  interchangeable with Apple's.
- The SDK declares the `error:` parameter as `NSError * _Nullable`; it is a pointer to a pointer, and the file silences
  the resulting `-Wmismatched-parameter-types` warning.

## Strategists

`GKMinmaxStrategist` searches with `maxLookAheadDepth` turns (default 1, as measured). It applies and unapplies each
update on the model when the model implements `unapplyGameModelUpdate:`, and works on copies otherwise. A terminal
position scores `GKGameModelMaxScore` for a win and `GKGameModelMinScore` for a loss, and `scoreForPlayer:` otherwise.
Players are matched by identity, and a player not in `players` gets nil. Each candidate's `value` is set to its
minimax value. `bestMoveForPlayer:` takes the first best move, or a random one among the ties when `randomSource` is
set. `randomMoveForPlayer:fromNumberOfBestMoves:` chooses among the N best moves. On a Nim game the values and moves
match macOS at depths 1 and 10 (measured).

`GKMonteCarloStrategist` is UCT: budget 15 iterations and exploration 4 by default (measured), selection by win rate plus
`explorationParameter` times the square root of log(parent visits) over visits, random playouts from `randomSource`
(the shared source by default), and the most visited root move. The results are random, so only the winning move of
clear positions is compared (Nim with 4, 5 and 7 stones); macOS and the backport agree on them.

## Noise

The sources `GKConstantNoiseSource`, `GKCheckerboardNoiseSource`, `GKCylindersNoiseSource` and `GKSpheresNoiseSource`
agree with macOS exactly at the sampled points. The checkerboard is the parity of the square indices; cylinders and spheres
are 1 - 4 times the distance from `frequency * r` to the nearest integer. The samples that agree are in the x-y plane
(z = 0); the 3D form of cylinders and spheres was not compared.

The transforms and arithmetic agree with macOS on the samples taken: `moveBy:` shifts the pattern, `scaleBy:` multiplies the
coordinates, `invert`, `applyAbsoluteValue`, `clampWithLowerBound:upperBound:`, `raiseToPower:`, `addWithNoise:`,
`multiplyWithNoise:`, `minimumWithNoise:` and `maximumWithNoise:`.

Known differences and gaps:

- Perlin, billow, ridged and Voronoi values are not Apple's. The backport uses gradient noise with an octave sum and
  Worley distances. The checks are the properties: range within [-1, 1], continuity, the same seed giving the same values,
  and different seeds differing. These were measured on the backport and on macOS.
- `noiseWithComponentNoises:selectionNoise:` picks the component by the selection value, with the boundaries and blend
  distances as the API gives them. macOS does not pick: for constants 0.1 and 0.7 it returned -0.45 for selections up to
  -0.2 and 0.85 above, which a pick cannot produce. The sampled values are in the comparison as the known differences.
- `remapValuesToCurveWithControlPoints:` is not compared: macOS raises an uncaught exception inside its curve modifier when
  the control points have NSNumber keys, as the header declares. The backport interpolates linearly between the points.
- `remapValuesToTerracesWithPeaks:`, `applyTurbulenceWithFrequency:`, `displaceXWithNoise:` and `rotateBy:` are the
  backport's own definitions, not compared with macOS.
- `gradientColors` is stored and returned; nothing draws with it.

## Noise maps

`GKNoiseMap` samples on a grid whose positions run from `origin` to `size` inclusive with `sampleCount` points on each
axis: position i is `origin + i * (size - origin) / (sampleCount - 1)`. Here `size` is the end point, not an extent.
This was measured on macOS with a radial source whose distance from the origin reads each sample's position. A count of
1 places the sample at the origin. Indices outside the grid clamp to the nearest edge for both reading and writing, as
macOS does. `interpolatedValueAtPosition:` interpolates bilinearly in index units.

`seamless` is not Apple's method. The backport makes the first and last sample of each row equal, by averaging them; it
was not compared with macOS, whose tiling was not measured.

## Scenes

`GKScene` is a container: `entities` in insertion order (a duplicate is kept, as on macOS), named graphs, and a root
node. Loading a scene file is not built. `sceneWithFileNamed:` returns nil when the file is not in the main bundle, as
Apple's does for a missing file, and raises `NSInternalInconsistencyException` when the file exists, because the
scene file format is not read. This is a gap in the backport, not Apple's behaviour.

## Node components

`GKSKNodeComponent` holds an `SKNode`; its copy holds a copy of the node, which is what macOS does (measured).
`GKSCNNodeComponent` holds an `SCNNode` and its copy shares it, as macOS does. The SpriteKit component's archive is
compared; the SceneKit one is not. `GKEntity` finds both by class, as in the components test.

## Not checked

- Agent trajectories against Apple's heading model, and the archive of the agent's full state on Apple's side.
- 3D agents with the handedness set to NO, the 3D path and obstacle goals against macOS, and 2D obstacle goals with
  polygons beyond the one sample in the goals test.
- `seamless` maps, turbulence, terraces, displacement and rotation against macOS.
- Monte Carlo's move choice beyond the three positions.
- Any run on a device: the emulator runs the runtime case only.
