## Why

From 2026-12-05 04:25 to 2026-12-07 02:40 no loop landing of the 217
Lagrange watch landed: the first entry of its land queue failed at the
`lane` step every tick ("no worktree") and the lander stops at the first
failure, so 29 finished changes waited behind it. Its change had been handed
off again by a newer run, so `Lagrange.Loop.Train.handed_off/2`
(`packages/lagrange_loop/lib/lagrange/loop/train.ex:186`) read only the
newer hand-off and never took the old entry out (`## Evidence` in the
design).

## What Changes

- The watch takes out of the land queue each entry whose newest outcome
  failed and that no waiting hand-off names, and removes its lane. Its
  branch stays. Entries under the train's intake prefix are left to the
  intake.

## Impact

`Lagrange.Loop.Train`. No setting, no data.
