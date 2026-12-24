## 1. Seed the train worktree (`coding-loop/FR-951`)

- [x] 1.1 Write `coding-loop/FR-951/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_seed_test.exs` (`async: true`, a fixture repository with a stub warm store whose seed records its lock key, and a stub compile that records the files it compiled); S1 is red on the base, where the train copies from a fixed clone and always runs `deps.get`. Then seed the train worktree in `Gatehouse.OpenSpec.Land.Train` from `Lagrange.Loop.Warm` by the base's lock key (design D1, D2) and refresh a stale key (D3). Verify both scenarios and `land_train_test.exs`. Fault-injection: seed from the newest key instead of the matching one; S2 must fail. {tokens: 40000}
  Fault-injection: accept the newest existing key without refreshing it, in `Land.Seed`.
  Caught-by: `coding-loop/FR-951/S2` in `land_train_seed_test.exs`.
- [x] 1.2 After 1.1, write `S3` and `S4` first in the same file; S4 runs two seeders in two processes against one store. Then run `deps.get` only on a lock difference and take the warm store's lock file for a refresh. Verify S1 to S4. Fault-injection: drop the lock file around the refresh; S4 must see two builds and fail. {tokens: 30000}
  Fault-injection: take the refresh with no lock file, in `Land.Seed`.
  Caught-by: `coding-loop/FR-951/S4` in `land_train_seed_test.exs`.
- [x] 1.3 After 1.2, write a case first in the same file that reads the train's event line (compile seconds and files per step), red with no such fields; then print them. Verify the case and S1 to S4. Fault-injection: print the wall seconds of the step instead of its compile seconds; the case gives a step with 0 compiled files and must fail. {tokens: 15000}
  Fault-injection: report the wall seconds of a step as its compile seconds, in `Land.Seed.step/4`.
  Caught-by: the event-line case in `land_train_seed_test.exs`.

## 2. The bridge

- [ ] 2.1 {no-behavior: orchestrator note} Name in the hand-back the two lines of the bridge script that copy from the fixed clone, and the warm clone to use instead, for the orchestrator to change; no repository file changes. Verify the hand-back names them. {tokens: 5000} {tier: standard}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 1.3 is on main and trains run through it, read the event lines of three trains: compile seconds and files of the cheap check and the first approval. Record them with `MEASURED <date>` in `docs/agents/measurements.md` against design.md, Evidence. Verify each train with an unchanged lock compiled at most 300 files in its cheap check (proposal.md, Metric). {tokens: 10000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate seed-each-train-checkout-from-a-warm-build-of-mains-lock --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
