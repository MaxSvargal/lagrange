## 1. Named docker errors and the bind race (target: 0 starter reds shown as a bare MatchError)

- [ ] 1.1 Test first: `platform/FR-342/S1`, `platform/FR-343/S1` and `S2` in `ops/test/starter_docker_test.exs`, with a `docker` stub script on `PATH` that records its calls and plays a scripted answer per call. FR-337/S1 and FR-338/S1 are red on the base, which raises a MatchError. Then add the `docker!/2` helper, the retry and the port pool to `ops/lib/starter.ex`, and the environment class of the raise in `ops/lib/gates.ex` (design D1, D2). Verify: `nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test ops/test/starter_docker_test.exs --max-cases 2` green. Oracle: the base's `{id, 0}` match fails FR-337/S1. {tier: standard}
  Fault-injection: `ops/lib/starter.ex` -- retry every docker failure; FR-338/S2 sees three `run` calls.
  Caught-by: `ops/test/starter_docker_test.exs` (`platform/FR-343/S2`).
  Fault-injection: `ops/lib/starter.ex` -- leave out `rm -f` of the failed container; FR-338/S1 sees no `rm -f`.
  Caught-by: `ops/test/starter_docker_test.exs` (`platform/FR-343/S1`).

## 2. Spaced step names (target: every step runnable through lagrange-lane-gate step:)

- [ ] 2.1 Test first: `deployment/FR-1615/S1` and `S2` in `packages/gatehouse/test/gatehouse/step_run_slug_test.exs`, red on the base (`no step "packages_compile_alone"`). Then resolve a slug in `packages/gatehouse/lib/gatehouse/step_run.ex` (design D3); the entry's character check at `lagrange-lane-gate` line 138 stays. Verify: `cd packages/gatehouse && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/gatehouse/step_run_slug_test.exs --max-cases 2` green, then one 178 `lagrange-lane-gate lagrange step:packages_compile_alone --wait` runs the step. Oracle: the base refuses the slug. {tier: standard}
  Fault-injection: `packages/gatehouse/lib/gatehouse/step_run.ex` -- read `_` as a space before the exact name; S2 resolves `a_b` to `a b`.
  Caught-by: `packages/gatehouse/test/gatehouse/step_run_slug_test.exs` (`deployment/FR-1615/S2`).

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate name-a-starter-container-failure-and-run-a-spaced-step-by-name --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
