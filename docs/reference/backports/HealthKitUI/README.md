# HealthKitUI on iOS 6

HealthKitBackports provides `HKActivityRingView`, the three activity rings of the Activity app, drawn with CoreGraphics from
an `HKActivitySummary`.

- The outer ring is the move ring (`activeEnergyBurned` against `activeEnergyBurnedGoal`, in kilocalories), the middle ring
  the exercise ring (`appleExerciseTimeGoal`, the name iOS 6 has and iOS 16 keeps as its alias, in minutes), and the inner ring
  the stand ring (`appleStandHours` against `appleStandHoursGoal`, in hours). A ring with no value or no goal has no progress.
- Each ring is a faint track and an arc from the top, clockwise, with round ends, in Apple's colours for move, exercise and
  stand. An arc past its goal runs a second lap in a darker shade, as the Activity app does.
- `setActivitySummary:` sets the summary without animation. `setActivitySummary:animated:` with YES moves each ring from
  the progress it shows to the new one over half a second, with a timer that redraws the view at 60 frames a second.

The colours are Apple's public palette for the rings, and the thickness and spacing are the backport's own proportions of
the view's radius, not Apple's measured values. A comparison with the Activity app on a device is open.

## Tests

- `healthkit_activity_ring` (runtime, emulator only): renders a 200 point view into a bitmap and samples pixels inside and
  outside each arc: a lit move arc, a move track, an exercise arc past its goal with its darker second lap, a stand arc to
  half its goal and its track. It then checks that an animated change starts from the previous ring and ends at the new
  one. Run with `REVENANT_RUNTIME_CASES=healthkit_activity_ring xmake test -P . backports_runtime/healthkit_activity_ring`
  in a `--tests=device` configuration, when no other emulator runs.
- No host test: macOS has no HealthKitUI framework to compare with.

Result on the emulator: the positive run passes every check, and the pixels match the palette and the sweeps: the move
arc is (250, 17, 79), its track (50, 3, 16, alpha 51), the overflow lap of the exercise ring (102, 162, 29) and its
first lap (146, 232, 42), the stand arc (0, 199, 255) and its track (0, 40, 51, alpha 51). The negative control fails.
