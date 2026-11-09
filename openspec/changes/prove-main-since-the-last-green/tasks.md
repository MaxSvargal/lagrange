## 1. Baseline (measure before any change)

- [x] 1.1 Time today's whole `mix prepush` against `mix prepush --since G` on two or three recent `main` ranges G..T, locally, with the real commands on a scratch clone that shares the lane's `deps/` and `_build/` and restores one snapshot of the test pass stores before each run, and write the walls, the per-step seconds and the method into design.md Context as `MEASURED <date>` with the load average. Done when `rg -n "MEASURED" openspec/changes/prove-main-since-the-last-green/design.md` finds each range's figures.
  {no-behavior: a measurement; no logic}

## 2. A gate run since a ref (`verification/FR-1180`)

- [x] 2.1 Write `verification/FR-1180/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_since_test.exs` over a fixture repository and a two-step gate, one step with `paths: ["lib/**"]`; red on the base, where `since:` is ignored and both steps run. Then compute the paths changed since the ref in `Gatehouse.Gates`, pass them as `changed:` from `run_steps/3` and `run_with_ledger/3` for every gate but `precommit`, record no commit pass for a scoped run, and add `--since` to `mix gatehouse.run`. Done when S1 to S3 and `test/mix/tasks/gatehouse_run_test.exs` pass. Oracle: a `notes.md` change runs only the unscoped step and leaves no pass; a `.gatehouse.exs`, `mix.lock` or `config/runtime.exs` change, a ref that is no ancestor and an unknown ref each run both steps; a ref that is a branch with an upstream is diffed from its own commit.
  Fault-injection: the paths are not passed as `changed:`; the global check is dropped; the ancestor check reads only `rev-parse`; a scoped run records its pass; the ref is diffed by name instead of by sha; `--since` is not forwarded by the task.
  Caught-by: `packages/gatehouse/test/gatehouse/gates_since_test.exs`, `packages/gatehouse/test/mix/tasks/gatehouse_run_test.exs`.

## 3. The landed main proved since green, and whole each night (`deployment/FR-295`)

- [x] 3.1 Write `deployment/FR-295/S1` to `S4` first in `packages/lagrange_host/test/loop_host_green_since_test.exs`, running the role's `lagrange-green` against a bare mirror and a stub helper, and the helper and unit cases in `packages/lagrange_host/test/loop_host_prepush_test.exs`; red on the base, where every proof is whole and no timer exists. Then give `lagrange-prepush` its SINCE argument, make `lagrange-green` prove since `green` when `green` is an ancestor of the tip and the last whole proof did not fail, record each whole verdict in `lagrange-green-full`, and add `lagrange-green-full.timer` and `.service` with the second `PathChanged=` and the green service's request loop. Done when S1 to S4 and the existing `deployment/FR-258` and `FR-262` cases pass. Oracle: a tip with `green` as its ancestor is proved with SINCE; no `green`, a failed whole record, and a request each prove whole; a request for a tip whose whole record is already there proves nothing; a red whole proof writes the marker and keeps the next proof whole.
  Fault-injection: `lagrange-green` never passes SINCE; the full record is never written; the request is ignored; a failed whole record does not force the next proof whole; `lagrange-prepush` drops its SINCE argument.
  Caught-by: `packages/lagrange_host/test/loop_host_green_since_test.exs`, `packages/lagrange_host/test/loop_host_prepush_test.exs`.
- [x] 3.2 Name the since proof and the nightly timer in `docs/agents/gates.md` and in the `Ops.DiffScope` moduledoc. Done when `mix precommit` passes the doc steps.
  {no-behavior: docs only}
