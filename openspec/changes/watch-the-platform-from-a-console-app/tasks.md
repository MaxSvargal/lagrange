## 1. Loop state on the wire (`observability/FR-022`)

- [x] 1.1 Write `observability/FR-022/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/state_reporter_test.exs`, against a fixture repository, a loop store and a local ingest fed by the agent's forwarder; red with no reporter. Then add `Lagrange.Loop.StateReporter` under the loop's supervisor, writing state rows to the event log with the closed-subject rule (design D2). Verify S1 to S3. Oracle: a reporter that sends every subject each minute, without the closed rule, leaves the lifted hold `open` in S2. {tokens: 50000}
  Verify: `state_reporter_test.exs` S1 to S3 pass; the observe agent forwards a `state` row with `lagrange.kind` and `lagrange.subject`, so the ingest decodes it as a state record (`agent_test.exs`). The reporter starts beside the watch in `mix lagrange.loop watch`. A change subject carries `status_since` (the date its status was set) rather than a day count, so a steady change writes nothing each day.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex -- `gone = for {subject, value} <- last, not Map.has_key?(now, subject), do: {subject, value}` became `gone = []`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/state_reporter_test.exs -- "a lifted hold is reported closed once {#observability/FR-022/S2}"

## 2. App and sign-in (`monitoring-console/FR-007`)

- [x] 2.1 Write `monitoring-console/FR-007/S1` first in `apps/lagrange_console/test/lagrange_console_web/access_test.exs`; red with no app. Then add `apps/lagrange_console` with its `product:` row under `console` in `ops/layers.exs`, the operator `on_mount` and the sign-in page (design D1, D5). Verify S1 and `mix gatehouse.step layers`. Oracle: an `on_mount` that checks only for a signed-in user fails S1. {tokens: 60000}
  Verify: `access_test.exs` S1 passes (a signed-in user who is not an operator gets 403 at `/machines` and no source name); an operator signed in through `/sign-in` with password and code sees the enrolled source; no session is sent to `/sign-in`. `mix gatehouse.step layers`: 0 violations.
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/operator_auth.ex -- `def operator?(actor), do: ActorIsOperator.match?(actor, %{}, [])` became `def operator?(_actor), do: true`
  Caught-by: apps/lagrange_console/test/lagrange_console_web/access_test.exs -- "a person who is not an operator is refused"

## 3. Pages (`monitoring-console/FR-001` to `FR-006`)

- [x] 3.1 After 2.1, write `monitoring-console/FR-006/S1` and `S2` first in `test/lagrange_console_web/chart_test.exs`; red with no hook. Then add the vendored ECharts file and the `Chart` hook with range, resolution label and live append (design D4). Verify S1 and S2. Oracle: a chart that reloads its series on each batch instead of appending passes S1 and doubles its reads in the test's query count. {tokens: 40000}
  Verify: `chart_test.exs` S1 (a batch appends only the points after the last one shown, read once from that point, and the chart still names `raw`) and S2 (30 days reads a 30-day window and names the storage's `hour`) pass, and an empty range says so. The resolution is the one the reader returns, so the tier rule stays in `series/4`. `priv/static/assets/vendor/echarts.min.js` is not in the tree: fetching it needs a person's yes (hand-back).
  Fault-injection: apps/lagrange_console/lib/lagrange_console_web/components/chart.ex -- `from = socket.assigns.last_at || DateTime.add(now, -seconds(socket.assigns.range))` became `from = DateTime.add(now, -seconds(socket.assigns.range))`
  Caught-by: apps/lagrange_console/test/lagrange_console_web/chart_test.exs -- "a new batch reaches an open chart"
- [ ] 3.2 After 3.1 and 1.1, write `monitoring-console/FR-001/S1` to `S5`, `FR-002/S1` to `S3`, `FR-008/S1`, `S2` and `FR-010/S1`, `S2` first in `test/lagrange_console_web/machines_test.exs`, `waiting_test.exs`, `overview_test.exs` and `scope_test.exs`; red with no pages. Then add the project switch, Overview, Machines with a tab per source, and Waiting with the grouping by actor, expected ends, wait ages and the paged list (design D3). Verify the twelve scenarios. Oracle: a Machines page that lists sources from batches instead of `Source` hides `mac-anna` in FR-001/S2; an expected end from the kind's last run instead of the median of 5 gives a wrong minute in FR-008/S1. {tokens: 90000}
- [ ] 3.3 After 3.1 and 1.1, write `monitoring-console/FR-003/S1` to `S4`, `FR-004/S1`, `S2`, `FR-005/S1` and `FR-009/S1` first in `test/lagrange_console_web/changes_test.exs`, `gates_test.exs`, `spend_test.exs` and `metrics_test.exs`; red with no pages. Then add Changes with its schedule, forecast and critical path, Gates with its cost per step, Spend and Metrics with its catalog (design D3). Verify the eight scenarios. Oracle: a forecast from the raw estimate instead of the repository ratio ends `d` 1 day out instead of 1.5 in FR-003/S3; a failure share counted over all steps gives 5 % instead of 25 % for `credo` in FR-004/S1; a missing CPU figure read as 0 instead of `not collected` fails FR-004/S2. {tokens: 85000}

## 4. Deploy

- [ ] 4.1 After 3.3, add the `console` role to `packages/lagrange_host` with `lagrange-console.service`, its proxy site and env-file secrets, and its Molecule assertion that the unit is active and answers 403 without a session (design D6). Verify `mix host.rehearse console`. Oracle: a unit with the secret key in `ExecStart` fails the assertion that argv holds no secret. {tokens: 30000}

## 5. Prove

- [ ] 5.1 {no-behavior: measurement} After 4.1, with the dev server and the developer Mac reporting, record the Machines first paint, a 30-day chart read and the gate verdict to row lag as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}
- [ ] 5.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate watch-the-platform-from-a-console-app --strict`. Verify each exits 0. {tokens: 15000}
