## 1. Triage

- [ ] 1.1 Write `coding-loop/FR-570/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/failed_triage_test.exs` over loop and event rows built in the store; S1 and S3 are red on the base, where the watch starts nothing and opens no item. Then add the class reader of design D2 and the retry and park of D1, D3 and D4 to `Lagrange.Loop.Watch`, and `failed_retries` to `Lagrange.Loop.Config`. Oracle: a triage that runs before the existing paths retries the platform crash of `coding-loop/FR-325` twice over; a park keyed by change alone opens one item for two classes. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_triage_test.exs test/lagrange/loop/platform_crash_test.exs test/lagrange/loop/loop_health_test.exs` green, S1 and S3 red on the base.

- [ ] 1.2 After 1.1, write `coding-loop/FR-570/S4` first in `packages/lagrange_loop/test/lagrange/loop/failed_triage_test.exs` with an injected clock and loop rows that fail by the paths of `coding-loop/FR-273` and `coding-loop/FR-385`; red on the base, where each path keeps its own count and the change starts again at each lifted hold. Then count the starts of a change whose newest loop failed over a rolling 24 hours in `Lagrange.Loop.Watch`, before any path starts it, and park past the ceiling with the item of 1.1. Oracle: a ceiling counted per path starts `f` 6 times in S4; one that resets on a new loop id never parks. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_triage_test.exs test/lagrange/loop/platform_crash_test.exs` green on the check host, S4 red on the base.

## 2. The wait line and metrics

- [ ] 2.1 After 1.1, write `coding-loop/FR-571/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/failed_wait_line_test.exs`, then change `ran_reason/2` and the dependants' blocker words, and add the counts to `metrics` and the warning to `status`. Oracle: a line that names the class but not the retry time passes S2 and fails S1. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_wait_line_test.exs test/lagrange/loop/status_metrics_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 Before 1.1 lands, count the failed loops of the 7 days before on the RESHER and Lagrange watches by class and by what followed (retry, item, nothing), and record them under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figures and the command are written here. {tokens: 15000} {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-every-failed-loop-a-retry-or-a-question --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
