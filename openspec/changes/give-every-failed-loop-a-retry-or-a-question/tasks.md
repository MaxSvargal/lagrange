## 1. Triage

- [x] 1.1 Write `coding-loop/FR-570/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/failed_triage_test.exs` over loop and event rows built in the store; S1 and S3 are red on the base, where the watch starts nothing and opens no item. Then add the class reader of design D2 and the retry and park of D1, D3 and D4 to `Lagrange.Loop.Watch`, and `failed_retries` to `Lagrange.Loop.Config`. Oracle: a triage that runs before the existing paths retries the platform crash of `coding-loop/FR-325` twice over; a park keyed by change alone opens one item for two classes. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_triage_test.exs test/lagrange/loop/platform_crash_test.exs test/lagrange/loop/loop_health_test.exs` green, S1 and S3 red on the base.
  Fault-injection: a class reader that ignores `harness_fault` leaves S1 waiting on the six-hour merits retry; an alert that keys the item by change alone keeps the transient item open after the merits failure.
  Caught-by: `failed_triage_test.exs` S1 (no start at 11 minutes) and "a failure of another class closes the item of the first".
  Lane note (2026-12-03, operator mode; the lane ran no check, the edit hook ran `failed_triage_test.exs`): the triage sits inside `Lagrange.Loop.Failures` (`coding-loop/FR-665`), which already takes every failed loop the other paths leave; the class picks the retry rule. `merits` keeps FR-665's retry on a moved base or after `failed_retry_hours:` and gets the orchestrator item while it waits; a final `merits` head keeps FR-665's person item. `failed_retries:` keeps its default 1: `watch_failed_retry_test.exs` asserts 1 against FR-570's 2, and FR-665 retries `merits` where FR-570 parks them; both need an SCR (hand-back).

## 2. The wait line and metrics

- [x] 2.1 After 1.1, write `coding-loop/FR-571/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/failed_wait_line_test.exs`, then change `ran_reason/2` and the dependants' blocker words, and add the counts to `metrics` and the warning to `status`. Oracle: a line that names the class but not the retry time passes S2 and fails S1. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_wait_line_test.exs test/lagrange/loop/status_metrics_test.exs` green.
  Fault-injection: a wait line without the retry time fails S1's pattern; a `untriaged/1` that also counts loops with an open `failed` item fails S2's single warning.
  Caught-by: `failed_wait_line_test.exs` S1 and S2.
  Lane note (2026-12-03, operator mode; the lane ran no check): the failed head's line and blocker come from `Lagrange.Loop.Failures` (`failed (CLASS); retries at TIME (retry N of M)` or `failed (CLASS); parked, item ID; ...`), so `ran_reason/2` is unchanged: a failed change never reaches its default clause. `status_metrics_test.exs` does not exist on this base; the metrics figures (`failed_transient`, `failed_merits`, `retries_converged`, `untriaged`) come from `Failures.days/2` and S2 reads them through the `metrics --json` task.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count the failed loops of the 7 days before on the RESHER and Lagrange watches by class and by what followed (retry, item, nothing), and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-every-failed-loop-a-retry-or-a-question --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
