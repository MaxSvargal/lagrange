## 1. The predicate and the staging guard

- [ ] 1.1 Write `coding-loop/FR-602/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/staging_from_verdict_test.exs`, a new `describe` with a row built as `lagrange-verdict end` writes it (design D2); S1 is red on the base, where the guard at `staging.ex:125` refuses `green`. Then add `Lagrange.Loop.Verdicts.passed?/1`, call it from `Staging.from_verdict/3`, and replace the status lists at `steward.ex:371`, `steward/chain_waiter.ex:136` and `steward/metrics.ex:110` with it. Oracle: a guard that keeps `"ok"` only fails S1; a predicate that takes any non-red status passes a `cancelled` row and fails S2 on its `cancelled` row. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/staging_from_verdict_test.exs test/lagrange/loop/chain_waiter_test.exs test/lagrange/loop/metrics_steward_test.exs` green, S1 red on the base.

## 2. Figures and gates

- [ ] 2.1 Before 1.1 lands, count on the dev server the steward `deploy` actions whose result was "the row is not a green prepush row of a commit" since the steward's first pass, from the steward's action log, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 10000} {no-behavior: a measurement}
- [ ] 2.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate stage-a-main-whose-host-prepush-row-is-green --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
