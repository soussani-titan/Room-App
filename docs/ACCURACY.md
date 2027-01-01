# Accuracy

A phone scan is good enough to plan with, and not good enough to order from. This page says what to expect and how to do better.

## What to expect

| Source | Typical error | How sure we are |
|---|---|---|
| One scanned wall length | a few centimetres | General experience with RoomPlan. Not yet checked on your phone |
| Thickness of a wall scanned from both sides | about 2 cm | Estimate, from how far rooms drift against each other |
| Thickness of an outside wall | unknown: 30 cm is assumed | A scan can't see the outside |
| A length you measured | as good as your tape | The plan meets it within 3 mm unless measurements contradict each other |

The app's own numbers replace the guesses: after the first tape measure, **Tape Measures** shows how far off the scan was where you checked. Expect about the same everywhere you didn't.

## How tape measures are used

1. Each side of each room can move on its own, towards or away from the room.
2. A measured length is met almost exactly.
3. Everything else stays as close to the scan as it can. A neighbouring room keeps its size and slides along.
4. Walls never turn. **Straighten Walls** does that, for walls within 5 degrees of square.
5. The size of the whole scan is corrected only when at least three long measurements agree that it is off by the same share.

The scan itself is kept. Changing or deleting a tape measure starts from the scan again, so a typo leaves no trace. Moving a wall by hand ends that: the plan you made becomes the new starting point.

When measurements contradict each other, the plan settles in between, and the one whose removal would make the others agree is marked.

In 60 simulated scans of the apartment with 3 cm of noise, measuring two sides in three rooms cut those rooms' average area error from 0.09 to 0.03 m2. The other rooms stayed as they were. Simulated noise is not a real scan, so treat this as a check of the method, not a promise.

## What to measure

1. One long and one short side of every room that gets fitted furniture.
2. Inside walls at a door, without the frame.
3. The ceiling height, once per room.

Measure wall to wall, on the surface as it is today. Say what will still be added (plaster, tiles, screed) under **Still to Be Added**. The plan then shows both sizes.

## Before you order

Measure on site again, after plastering and tiling. Kitchens, wardrobes and worktops are built to the millimetre; no scan is.
