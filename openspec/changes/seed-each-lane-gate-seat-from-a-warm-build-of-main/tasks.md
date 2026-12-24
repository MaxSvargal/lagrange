## 1. Warm build of main on the check host (target: median CPU of a green precommit unit under 900 s)

- [ ] 1.1 Write `deployment/FR-1523/S1` and `S2` first in a new `packages/lagrange_host/test/loop_host_lane_gate_seed_test.exs` (the existing `loop_host_lane_gate_warm_test.exs` holds `deployment/FR-457`), with two seat clones, a fixture remote whose `main` moved, and a compile stub that records the files it is asked to build. S1 is red on the base, where a seat compiles from its own last tree. Then add the `warm` subcommand, the timer and the seeding step (design D1). Verify S1 and S2, then read the journal's CPU per unit for a day. Oracle: a seat that compiles from its own last tree when a newer warm build exists fails S1. {tokens: 40000} {tier: standard}

## 2. Fetch only on a moved lock

- [ ] 2.1 Write `deployment/FR-1524/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, with a `mix` stub that records calls. S1 is red on the base, which runs `mix deps.get` on every run. Then add the lock hash check (design D2). Verify S1 and S2. Oracle: a run that skips `deps.get` after the lock moved fails S2. {tokens: 15000} {tier: standard}
