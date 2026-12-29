## 1. The step and its plan

- [x] 1.1 Write `testing/FR-1539/S1` to `S3` first in `packages/gatehouse/test/gatehouse/planner/diff_test.exs`; they are red on the base, where the scope `credo` is not planned. Then add the `plan("credo", paths, read)` clause of design D2 and its row in `Gatehouse.Planner.Diff`'s table. {tokens: 12000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/planner/diff_test.exs` green.
  Fault-injection plan: (a) `.heex` kept in the source pattern: S1 fails on `lib/d.heex`; (b) the deleted file kept: S1 fails on `lib/c.ex`; (c) `.formatter.exs` as the whole-run trigger: S2 fails. Caught-by: `testing/FR-1539/S1`, `testing/FR-1539/S2`.
  Fault-injection: packages/gatehouse/lib/gatehouse/planner/diff.ex -- keep the removed file in the lint plan
  Caught-by: packages/gatehouse/test/gatehouse/planner/diff_test.exs -- testing/FR-1539/S1
- [x] 1.2 After 1.1, write `testing/FR-1539/S4` and `S5` first in `packages/gatehouse/test/gatehouse/steps_test.exs`, with a stub `Mix.Tasks.Credo` defined in the test that records its arguments and raises `Mix.Error` for `lib/bad.ex`. S4 is red on the base. Then add `step(:credo)` of design D1 and name it in `Gatehouse.Steps`' moduledoc list. {after: 1.1} {tokens: 15000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/steps_test.exs test/gatehouse/planner/diff_test.exs` green.
  Fault-injection plan: (a) `--strict` dropped: S4 fails on the recorded arguments; (b) `:credo` added to `@product_precommit`: S5 fails. Caught-by: `testing/FR-1539/S4`, `testing/FR-1539/S5`.
  Fault-injection: packages/gatehouse/lib/gatehouse/steps.ex -- drop --strict from the Credo arguments
  Caught-by: packages/gatehouse/test/gatehouse/steps_test.exs -- testing/FR-1539/S4

## 2. Gates and docs

- [x] 2.1 Add the step to the step table in `docs/agents/` that lists the built-in steps (`mix gatehouse.brief --gates`), and a `packages/gatehouse/CHANGELOG.md` entry. Verify both name `credo` and its planner rule. {after: 1.2} {tokens: 5000} {no-behavior: documentation}
- [x] 2.2 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate lint-only-the-changed-files-with-credo --strict`. Verify each exits 0. {after: 2.1} {tokens: 8000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
