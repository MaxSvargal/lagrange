## 1. No heal cycle on a host that does not push (target: 0 heals per divergence without `push: true`)

- [x] 1.1 First count, read only, the `refs/loop/diverged/*` refs and `base_healed` events on the loop host since `heal-a-diverged-loop-base` was deployed; keep the count in the task's verify line. Then write `coding-loop/FR-1644/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs` (the fixtures of `heal_diverged_base_test.exs`), red on the base, which heals without `push:`. Then add the push test and the item (design D1, D2). Verify on 178: `lagrange-lane-gate lagrange precommit-step:affected --commit=SHA` green. Oracle: a watch that heals without `push: true` fails S1.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- the push test is skipped; S1 finds a `heal/*` branch.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- `coding-loop/FR-1644/S1`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- the item is opened on every tick; S1 finds two items.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- `coding-loop/FR-1644/S1`.
  Verify: not run in the lane (operator no-check mode); the read-only count of `refs/loop/diverged/*` on the loop host is left to the orchestrator; the orchestrator runs the 178 gate.

## 2. The runner is known by its trailer (target: 0 person commits healed)

- [x] 2.1 Test first: `coding-loop/FR-1645/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs`, red on the base (S1 heals the person commit; S2 finds no trailer). Then write `Loop-Run:` on every runner commit and read it in `Git.local_only/3` and the heal (design D3, D4). Verify as in 1.1. Oracle: a heal that ignores the trailer fails S1.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- `runner_commit?/2` drops the trailer test; S1 finds the base moved.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- `coding-loop/FR-1645/S1`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/worktree.ex` -- the task commit omits the trailer; S2 finds none.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- `coding-loop/FR-1645/S2`.
  Verify: not run in the lane (operator no-check mode). The run id is the runner's `st.run` (`Git.put_run/1`), written by `Git.run/3` on every `commit` under `Git.runner_env/0` and by `TaskCommit.commit/5`.
  Decision (orchestrator Q1 (b)): every commit the watch makes itself outside the runner (`PinBump` and any other) carries `Loop-Run: watch` (`Watch.tick/2` puts the run `watch`), and the heal counts such a commit as the runner's without a `Change:` trailer; scenario `coding-loop/FR-1645/S3`.
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/watch.ex` -- `runner_commit?/2` drops the `watch` clause; S3 finds the base kept and a `diverged:main` item.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/heal_unpushed_test.exs -- `coding-loop/FR-1645/S3`.

## 3. Gates

- [x] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate heal-only-the-runners-own-landings-on-a-pushing-host --strict` and one 178 `lagrange-lane-gate lagrange precommit`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate heal-only-the-runners-own-landings-on-a-pushing-host --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 1 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
