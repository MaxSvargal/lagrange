## 1. Warm build of main on the check host (target: median CPU of a green precommit unit under 900 s)

- [ ] 1.1 Write `deployment/FR-552/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_warm_test.exs`, with two seat clones, a fixture remote whose `main` moved, and a compile stub that records the files it is asked to build. S1 is red on the base, where a seat compiles from its own last tree. Then add the `warm` subcommand, the timer and the seeding step (design D1). Verify S1 and S2, then read the journal's CPU per unit for a day.

## 2. Fetch only on a moved lock

- [ ] 2.1 Write `deployment/FR-553/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, with a `mix` stub that records calls. S1 is red on the base, which runs `mix deps.get` on every run. Then add the lock hash check (design D2). Verify S1 and S2. Oracle: a run that skips `deps.get` after the lock moved fails S2.
