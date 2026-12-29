## 1. The health pass (coding-loop/FR-1616)

- [x] 1.1 Test first: `coding-loop/FR-1616/S1` to `S5` in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`, from a fixture decision log, fixture units files in the real `systemctl` format of design Evidence 2 and 4, a recorded tick and two parked runs; every scenario is red on the base, which has no `Lagrange.Loop.HealthPass`. Then add `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` and `health_pass/units.ex` (`findings/1`, `ticked/3`, design D2, D3, D5, D7), the `health` verb of the mix task and the tick record in its watch loop.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/health_pass_test.exs --max-cases 2` (10 tests), on 178 through `precommit-step:affected`.
  Built: 377b78f581 and 6220abd6be on main (`HealthPass.findings/1`, `ticked/4`, `HealthPass.Units`, the `health` verb, the tick record at `lagrange.loop.ex:862`); this lane ticks it and points the lines at the test file as it stands, which later changes extended. Not re-run in this lane (operator mode); the orchestrator's end gate runs it.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the streak counts every failed result of the log, not the trailing ones
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:52 -- "a steward whose last results all failed is a streak and a drought" (a log ending in `ok` gives a finding)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- `family/1` keeps the run suffix, one finding per transient unit
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:80 -- "failed units are one finding per scope and unit family"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the tick check compares against one period instead of three
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:149 -- "a watch tick older than three periods is a finding" (09:02 finds it)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- the timer period read from `OnBootUSec` (the first span of `TimersMonotonic`)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:183 -- "a timer that missed two periods is a finding, by its interval or its calendar"
- [x] 1.2 Test first: `coding-loop/FR-1616/S6` in the same file (SCR-001), red while a timer whose pass still runs is asked to be restarted; the collector prints the timer's `SubState`. {after: 1.1} {tokens: 15000}
  Verify: `mix test test/lagrange/loop/health_pass_test.exs` in `packages/lagrange_loop` and `mix test test/loop_host_health_test.exs` in `packages/lagrange_host`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- `lateness/4` ignores the substate
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- "a timer whose pass still runs past two periods says so and asks for no restart"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the collector does not ask for `SubState`
  Caught-by: packages/lagrange_host/test/loop_host_health_test.exs -- "the collector writes each scope's failed units and timers, in UTC"

## 2. Alert items (coding-loop/FR-1617)

- [x] 2.1 Test first: `coding-loop/FR-1617/S1` to `S4` in the same file; S1 to S4 are red on the base (no `alert` items, no `Inbox.wait/3`, no `HealthPass.alerts/1`). Then `HealthPass.run/2` (design D4), `Inbox.items/1` listing `alert` items of the repository name, `Inbox.wait/3` and `inbox --wait SECONDS`, and `HealthPass.alerts/1` first in the output of `mix lagrange.loop status`.
  Verify: the command of 1.1 (S1 to S4 of `coding-loop/FR-1617` green).
  Built: 377b78f581 and 6220abd6be on main (`HealthPass.run/2`, `Inbox.items/1`, `Inbox.wait/3`, `inbox --wait` at `lagrange.loop.ex:270`, `HealthPass.alerts/1` at `lagrange.loop.ex:1851`). Not re-run in this lane (operator mode).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- `run/2` runs `on_wait` for every finding of every pass, not only for a new key
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:213 -- "each finding is one alert for the orchestrator, sent once, seen from every checkout" (two inputs in the file)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- a passing check closes the item without the `resolved` event
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:241 -- "a finding gone at the next pass closes its item with a resolved event"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `items/1` keeps listing only `steward` items of the repository name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:266 -- "status prints the open alerts first" (and :213, no item listed)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- `wait/3` returns every open item, the ones open at the call included
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs:280 -- "Inbox.wait returns the item that opens while it waits, and nothing at its end"

## 3. The role and the timer (deployment/FR-1616)

- [x] 3.1 Test first: `deployment/FR-1616/S1` and `S2` in `packages/lagrange_host/test/loop_host_health_test.exs` (S1 with a stub `systemctl`, S2 `:local_play`); both red on the base, which has no collector and no `health.yml`. Then `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units`, `templates/lagrange-health.service.j2`, `templates/lagrange-health.timer.j2`, `tasks/health.yml`, its include in `tasks/main.yml` and the `lagrange_health_*` defaults.
  Verify: `cd packages/lagrange_host && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test --include local_play test/loop_host_health_test.exs --max-cases 2` (S2 in a container: local plays refuse on a converged host).
  Built: 377b78f581 on main (the collector, the service and timer templates, `tasks/health.yml`, the defaults). Not re-run in this lane (operator mode).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- a failing scope stops the collector before the later accounts
  Caught-by: packages/lagrange_host/test/loop_host_health_test.exs:137 -- "a scope whose systemctl fails is named, and the others are still written"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the collector leaves the host's time zone, so times are local
  Caught-by: packages/lagrange_host/test/loop_host_health_test.exs:92 -- "the collector writes each scope's failed units and timers, in UTC"
- [ ] 3.2 After the lane lands, the orchestrator converges the `loop_host` role on 130 and records under this task the first `alert:steward:failing` item and its `resolved` event once the steward is fixed. {no-behavior: host converge and one observed alert} {tier: standard}

## 4. The check host (deployment/FR-1617, reserved)

- [ ] 4.1 After the orchestrator decides design D6, write `deployment/FR-1617` (a read-only `units` verb of `lagrange-lane-gate` printing the collector's output for the gate account) and its scenarios, then `--check-host` of the pass. {no-behavior: decision first} {tier: standard}

## 5. Gates

- [ ] 5.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate alert-the-orchestrator-when-an-automaton-fails --strict`, one 178 `precommit` per task group and `precommit-step:affected` before the last push. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
