## 1. Land in one command

- [x] 1.1 Write `coding-loop/FR-249/S1`..`S4` in `ops/test/land_test.exs` (a bare `origin`, a clone, lane branches, a `mix` stub), then add `Ops.Land`, `mix lagrange.land` and `LaneNew`'s `:branch`. Verify: `(cd ops && MIX_ENV=test mix test test/land_test.exs)` passes, 4 tests; `packages/gatehouse_openspec/test/lane_new_test.exs` passes, 5 tests.
  Fault-injection: ops/lib/land.ex -- dropped the ancestor check and pushed HEAD to origin main after the gates
  Caught-by: ops/test/land_test.exs -- "branches merge in a land tree, the gates pass and nothing is pushed" and "origin/main moving during the gates stops the landing before a push"

## 2. Docs and skill

- [ ] 2.1 Name `mix gatehouse.lane.new` and `mix lagrange.land` in `docs/agents/testing-runs.md`, `docs/agents/gates.md` and the orchestrator skill's `references/lanes.md`. Verify: `mix openspec.check` passes (doc references). {no-behavior: docs and skill text; no logic}

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
