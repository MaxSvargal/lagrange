## 1. Absorb every verdict (`coding-loop/FR-10397`)

- [x] 1.1 Write `coding-loop/FR-10397/S1` in `packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs` (a gaming 1.1 and a red 1.2 drained before one turn), then absorb every drained item in `gate_verdicts/4` of `Lagrange.Loop.Runner` and keep a gaming job per change for the next turn of that change. {tokens: 20000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `gate_verdicts/4` with the old `Enum.find_value` that stops at the first gaming item.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs -- `coding-loop/FR-10397/S1`, left `["1.1"]`, right `["1.1", "1.2"]`.

## 2. One classifier (`coding-loop/FR-10398`)

- [x] 2.1 Write `coding-loop/FR-10398/S1` to `S4` in `packages/lagrange_loop/test/lagrange/loop/verdict_corpus_test.exs` with the logs in `packages/lagrange_loop/test/fixtures/verdict_corpus/`, then add `Lagrange.Loop.Verdict` and make `Gate`, `GateClass.of/1`, `HarnessClass.evidence/3` and the runner's and lander's harness checks use it; delete `HarnessVerdict.harness?/1`. {tokens: 60000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/verdict_corpus_test.exs,packages/lagrange_loop/test/lagrange/loop/harness_class_test.exs,packages/lagrange_loop/test/lagrange/loop/harness_verdict_test.exs,packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs,packages/lagrange_loop/test/lagrange/loop/gate_red_step_test.exs,packages/lagrange_loop/test/lagrange/loop/gate_unnamed_red_test.exs,packages/lagrange_loop/test/lagrange/loop/gate_seat_output_test.exs,packages/lagrange_loop/test/lagrange/loop/gate_wall_time_test.exs --wait 1800` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- an exit 137 and unread memory pressure classed `code`, as `harness_class.ex` did.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/verdict_corpus_test.exs -- `coding-loop/FR-10398/S1` (1205-serial-137, 1219-ceiling-137) and `coding-loop/FR-10398/S2`.

## 3. Ceiling from the seat's share (`verification/FR-1179`)

- [x] 3.1 Write `verification/FR-1179/S6` in `packages/gatehouse/test/gatehouse/ceiling_test.exs` over a fake cgroup tree, then add `Gatehouse.Budget.share/1` and read `Gatehouse.Ceiling.ceiling/1` from it. {tokens: 10000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/ceiling_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/ceiling.ex -- the default from `Budget.total()`, the host's RAM.
  Caught-by: packages/gatehouse/test/gatehouse/ceiling_test.exs -- `verification/FR-1179/S6`.

## 4. Verdicts keyed on the base (`coding-loop/FR-10399`)

- [x] 4.1 Write `coding-loop/FR-10399/S1` in `packages/gatehouse/test/gatehouse/readonly_test.exs` and `coding-loop/FR-10399/S2` in `packages/gatehouse/test/gatehouse/verdict_fork_test.exs` with real git, then fail readonly on an unreadable checkout and record and match `fork` on precommit rows in `Gatehouse.Verdicts`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/readonly_test.exs test/gatehouse/verdict_fork_test.exs test/gatehouse/verdict_test.exs test/gatehouse/tree_verdict_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/readonly.ex -- "not a git checkout" ends `skipped`; packages/gatehouse/lib/gatehouse/verdicts.ex -- `fetch/3` keyed on the tree alone.
  Caught-by: packages/gatehouse/test/gatehouse/readonly_test.exs -- `coding-loop/FR-10399/S1`; packages/gatehouse/test/gatehouse/verdict_fork_test.exs -- `coding-loop/FR-10399/S2`.

## 5. Gates

- [x] 5.1 {no-behavior: gate runs} `openspec validate keep-every-gate-verdict-and-class-each-log-once --strict` and `mix gatehouse.openspec.check`. {tokens: 3000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
