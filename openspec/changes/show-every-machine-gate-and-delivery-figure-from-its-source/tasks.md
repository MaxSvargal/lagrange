## 1. Writers

- [ ] 1.1 Write `observability/FR-043/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/agent/sampler_test.exs` with the `/proc/net/dev` text and the `:cpu_sup` and `:memsup` answers behind the sampler's seams; red with no such metric. Then sample `system.network.io`, CPU busy per `system.cpu.state`, memory `cached` and `buffered`, `system.uptime`, and put `service.version` in the resource. Verify S1 and S2. Oracle: a counter that went backwards (a reboot) sends no negative rate. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_observability && mix test test/lagrange/observability/agent/sampler_test.exs`.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex -- network bytes sent as the counter total, not the bytes per second since the last sample
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent/sampler_test.exs -- "network is bytes per second per direction"
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/agent/sampler.ex -- a reset counter sends a negative rate
  Caught-by: packages/lagrange_observability/test/lagrange/observability/agent/sampler_test.exs -- "a reset counter sends no network figure"
- [ ] 1.2 Write `observability/FR-044/S1` first in `packages/gatehouse/test/gatehouse/step_rows_test.exs`; red with no `peak_mb`. Then write the step's measured peak as `peak_mb` on its `gate_step` event. Verify S1. Oracle: a cached step carries no peak. {tokens: 15000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/step_rows_test.exs`.
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- the peak written in bytes
  Caught-by: packages/gatehouse/test/gatehouse/step_rows_test.exs -- "a step's peak is in megabytes"
- [ ] 1.3 Write `observability/FR-045/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_usage_test.exs` over a recorded session file; red with no `agent_usage`. Then make the runner import the ended session through `Gatehouse.OpenSpec.Sessions`. Verify S1. Oracle: importing the same session twice adds no second event. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_usage_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the import run on every turn, not on the session's end
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_usage_test.exs -- "one session's usage is recorded once"
- [ ] 1.4 Write `observability/FR-046/S1` first in `packages/lagrange_loop/test/lagrange/loop/state_reporter_test.exs`; red with no `scrs`. Then add `scrs` and `rewritten` to the `openspec.change` value. Verify S1. Oracle: a ticked task line is not a rewrite. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/state_reporter_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex -- `scrs` counted from the open SCRs only
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_reporter_test.exs -- "a change carries every SCR it holds"

## 2. Console

- [ ] 2.1 After 1.1, write `monitoring-console/FR-024/S1` to `S3` first in `apps/lagrange_console/test/lagrange_console_web/machines_test.exs`; red with the fixed marks. Then show OS, RAM, uptime and agent version, the CPU by mode and page cache charts, and busy hours from the CPU hour rollups of 28 days. Verify S1 to S3. Oracle: RAM is used plus free at one time, not the sum over the hour. {tokens: 40000} {tier: standard}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/machines_test.exs`.
  Fault-injection: apps/lagrange_console/lib/lagrange_console/figures.ex -- RAM summed over every point of the hour
  Caught-by: apps/lagrange_console/test/lagrange_console_web/machines_test.exs -- "RAM is used plus free at the last sample"
  Fault-injection: apps/lagrange_console/lib/lagrange_console/figures.ex -- busy hours keyed by hour only, weekdays merged
  Caught-by: apps/lagrange_console/test/lagrange_console_web/machines_test.exs -- "busy hours are per weekday and hour"
- [ ] 2.2 After 1.2, write `monitoring-console/FR-025/S1` first in `apps/lagrange_console/test/lagrange_console_web/gates_test.exs`; red with the slot wait not collected. Then read the slot wait from `queued_ms` in `Lagrange.Observability.Records` in seconds, and peak memory from `peak_mb`. Verify S1. Oracle: 2500 `queued_ms` reads 2.5 s. {tokens: 20000} {tier: standard}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/gates_test.exs`; `cd packages/lagrange_observability && mix test test/lagrange/observability/records_test.exs`.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/records.ex -- `queued_ms` read as seconds
  Caught-by: apps/lagrange_console/test/lagrange_console_web/gates_test.exs -- "slot wait reads the steps' queue time"
- [ ] 2.3 After 1.4, write `monitoring-console/FR-026/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/delivery_test.exs`; red with the constants. Then compute questions per change with their median answer time from the `loop.ask` history, SCRs and rewritten tasks from the change states, and add the per-change columns `monitoring-console/FR-011` names. Verify S1 and S2. Oracle: an ask still open counts as a question with no answer time. {tokens: 35000} {tier: standard}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/delivery_test.exs`.
  Fault-injection: apps/lagrange_console/lib/lagrange_console/delivery.ex -- questions counted per ask subject change, so a reopened ask counts twice
  Caught-by: apps/lagrange_console/test/lagrange_console_web/delivery_test.exs -- "an ask is one question however often it changes"
- [ ] 2.4 Write `monitoring-console/FR-027/S1` and `S2` first in `apps/lagrange_console/test/lagrange_console_web/spend_test.exs` and `apps/lagrange_console/test/lagrange_console_web/machines_test.exs`, and a check over every page test module that no bare mark is rendered; red with the one text. Then give `Parts.miss` a reason and set it on every use, add the empty states of Spend's per-change and per-day lists, and make Machines' BEAM processes name the Node page or say no node reports here. Verify S1 and S2. Oracle: a source that never sent network reads "this machine's agent sends none", not "none in this range". {tokens: 30000} {tier: standard}
  Verify: `cd apps/lagrange_console && mix test`.
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/components/parts.ex -- the reason ignored, one text for all
  Caught-by: apps/lagrange_console/test/lagrange_console_web/machines_test.exs -- "an empty figure names why"
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/live/spend_live.ex -- the per-day list empty with no words
  Caught-by: apps/lagrange_console/test/lagrange_console_web/spend_test.exs -- "an empty list says no turn in the range"

## 3. Proof

- [ ] 3.1 Run `mix precommit` and `openspec validate show-every-machine-gate-and-delivery-figure-from-its-source --strict`, and on the loop host read the Network chart, a Gates slot wait and Delivery's tokens by model after a loop session. Verify: both exit 0; the three readings are in design.md `## Evidence` as MEASURED. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
