## Why

The systemic review of 2026-12-19 (`~/manual/review-1219/gates.md`, defects D2, D3, D4, D7, D9) found that the loop's verdicts are lost or differ by classifier and by host:

- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:4176` stops at the first gaming item of a drained `TaskGate` batch; every later verdict of that batch is never absorbed, recorded or stashed.
- The same log gets different owners: `packages/lagrange_loop/lib/lagrange/loop/gate.ex:31` makes "could not compile dependency" an agent compile red while `packages/lagrange_loop/lib/lagrange/loop/gate_class.ex:20` makes it `harness cold-build`; `packages/lagrange_loop/lib/lagrange/loop/harness_verdict.ex:29` makes a wall-time stop the coder's while `packages/lagrange_loop/lib/lagrange/loop/gate_class.ex:81` makes it harness; `packages/lagrange_loop/lib/lagrange/loop/harness_class.ex:59` reads unread memory pressure as a calm seat.
- `packages/gatehouse/lib/gatehouse/ceiling.ex:39` takes the VM ceiling from the host's RAM, not the seat's share, and `packages/lagrange_loop/lib/lagrange/loop/harness_class.ex` then calls every exit 137 at the ceiling a red of the tree.
- `packages/gatehouse/lib/gatehouse/base.ex:327` ends readonly `skipped` (a pass) when git cannot read the checkout; `packages/gatehouse/lib/gatehouse/gates.ex:1318` reuses a precommit pass by tree alone, whatever base it judged.

Incidents: 12-04 hostname error misclassed, 12-05 serial exit 137, 12-13 dependency compile charged to the coder, 12-19 VM-ceiling halt (`incidents.md`, class 9).

## What Changes

- **Absorb every verdict (`coding-loop/FR-10397`).** The runner absorbs every item a drain returns; a gaming item refuses the next turn of its own change.
- **One classifier (`coding-loop/FR-10398`).** `Lagrange.Loop.Verdict.classify/1` gives one owner, `code`, `harness` or `base_red`, and a cause; `Gate`, `GateClass`, `HarnessVerdict` callers and `HarnessClass` use it. A dependency compile failure, a wall-time stop, an exit 137 and unread memory pressure are the harness's. A replay corpus of stored incident logs and a scan that allows one `classify` keep it so.
- **Ceiling from the seat's share (`verification/FR-1179`, `coding-loop/FR-10398`).** Without `GATEHOUSE_VM_CEILING` the ceiling is a quarter of the least of RAM and the run's control-group memory limits; a halt there is harness.
- **Verdicts keyed on the base (`coding-loop/FR-10399`).** readonly fails where git cannot read the checkout; a precommit row records the fork it judged and is reused for that fork only.

## Non-Goals

- Judging readonly from an explicit base sha and the committed tree only: the front guard judges an uncommitted turn, whose new files are untracked, and dropping `@{upstream}` without an explicit base would refuse lane commits after a merge of `origin/main` over a stale local `main`. That waits for the guard spawn of the review's S1/S3.
- `Gatehouse.EnvClass` and `Lagrange.Loop.VerdictClass` (gatehouse's lane rerun list and the verdict-row class) stay as they are; `verification/FR-1585` keeps a lane's ceiling report.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-10397`, `coding-loop/FR-10398`, `coding-loop/FR-10399` added.
- `verification`: `verification/FR-1179` modified.

## Metric

- Harness reds charged to the coder (repair turns or culprit searches on a log `Lagrange.Loop.Verdict` classes harness): target 0.

## Impact

- `packages/lagrange_loop`: `runner.ex`, `verdict.ex` (new), `gate.ex`, `gate_class.ex`, `harness_class.ex`, `harness_verdict.ex`, `land.ex`; tests `runner_task_gate_test.exs`, `verdict_corpus_test.exs` (new) and `test/fixtures/verdict_corpus/`.
- `packages/gatehouse`: `ceiling.ex`, `budget.ex`, `verdicts.ex`, `readonly.ex`; tests `ceiling_test.exs`, `readonly_test.exs`, `verdict_fork_test.exs` (new).
