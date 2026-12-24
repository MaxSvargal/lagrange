## 1. Plan items as records

- [x] 1.1 Write `coding-loop/FR-876/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/plan_items_test.exs`, driving `Mix.Tasks.Lagrange.Loop.run/1` in a temp repository with one approved change; both are red on the base, where `plan add` falls into the plan run of a change named `add`. Then add the `plan add`, `plan done` and `plan list` clauses before `["plan", change]` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, the write-time checks of design D3 and the item state of D1 in `Lagrange.Loop.Orchestrator`, the `plan` options to the task's option table and the three verbs to `Lagrange.Loop.MCP`. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_items_test.exs test/lagrange/loop/orchestrator_test.exs test/lagrange/loop/plan_status_test.exs --max-cases 2` green; S1 and S2 red on the base.
  Fault-injection plan: drop the `--starts` status check so a draft or missing change is accepted; S2 must fail on the second command. Then put the `plan add` clause after `["plan", change]`; S1 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- the --starts status check accepted any status
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_items_test.exs -- "an item that names no start is refused" went red
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the plan CHANGE clause placed before plan add
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_items_test.exs -- "an item names its change" and "done closes an item and list hides it" went red

## 2. The due pass in the watch

- [x] 2.1 After 1.1, write `coding-loop/FR-877/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/plan_due_test.exs`, calling `Lagrange.Loop.Watch.tick/2` with a fixed `:now` and claims read from a bare remote; red on the base, where no tick reads plan entries. Then add the pass of design D4 and D5 to `Lagrange.Loop.Watch`, after `Inbox.withdraw`, opening and closing `plan:` items through `Lagrange.Loop.Inbox`. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_due_test.exs test/lagrange/loop/watch_test.exs --max-cases 2` green.
  Fault-injection plan: key the `plan_missed` event by tick instead of by item; S1 must fail on the second tick with two events. Compare due with `>` instead of `<=` against the tick's time at the due minute; S1 must fail. Skip the claim lookup; S2 must fail with the item still open.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- plan_missed recorded on every tick instead of once per item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_due_test.exs -- "a due lane with no start is raised once" went red
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- the claim lookup skipped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_due_test.exs -- "a claimed change closes its item" went red
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- due compared with < instead of <= against the tick time
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_due_test.exs -- "an item is raised at its due minute" (added: it stayed green before) went red

## 3. Escalation and visibility

- [x] 3.1 After 2.1, write `coding-loop/FR-878/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/plan_escalate_test.exs`, with `on_wait` pointed at a script that appends its input to a file and `LAGRANGE_REACT_ALERT` set and unset through `Lagrange.Env`; red on the base. Then add design D6: the `plan: [escalate_minutes:]` setting in `Lagrange.Loop.Config`, the readdress through `Inbox.revise/3`, the send through `Inbox.alert/3` and the alert command, and the `status` warning for `alert_unrouted`. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_escalate_test.exs --max-cases 2` green.
  Fault-injection plan: send on every tick past the window instead of once per item; S1 must fail with two lines in the script's file. Leave the item addressed to the orchestrator; S1 must fail on the addressee.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- the escalation repeated on every tick past the window
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_escalate_test.exs -- "a late item is sent to the person once" went red
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- the item left addressed to the orchestrator
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_escalate_test.exs -- "a late item is sent to the person once" went red
- [x] 3.2 After 2.1, write `coding-loop/FR-879/S1` first in `packages/lagrange_loop/test/lagrange/loop/plan_visible_test.exs` and `coding-loop/FR-879/S2` in `apps/lagrange_console/test/lagrange_console_web/waiting_plan_test.exs`; both red on the base. Then add the `status` warning line, the overdue-first order of the brief's plan part in `Lagrange.Loop.Orchestrator`, the `loop.plan` subject in `Lagrange.Loop.StateReporter`, and `loop.plan` with its command in `LagrangeConsole.Waits`. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_visible_test.exs test/lagrange/loop/state_reporter_test.exs test/lagrange/loop/status_test.exs --max-cases 2` and `cd apps/lagrange_console && MIX_ENV=test nice -n 10 mix test test/lagrange_console_web/waiting_plan_test.exs test/lagrange_console_web/waiting_test.exs --max-cases 2` green.
  Fault-injection plan: print the warning for every open item, not only overdue ones; S1 must fail on `p2`. Drop `loop.plan` from the console's kinds; S2 must fail with no row.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- the status warning printed for every open item, not only overdue ones
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_visible_test.exs -- "an overdue item is shown by status, the brief and the state reporter" went red; with loop.plan dropped from the console kinds, waiting_plan_test.exs went red; console test passes with MIX_DEPS_PATH=<wt>/deps

## 4. The weekly figure and the bridge

- [ ] 4.1 After 2.1 and 3.1, write `coding-loop/FR-880/S1` first in `packages/lagrange_loop/test/lagrange/loop/plan_metrics_test.exs` from seeded `plan_started`, `plan_missed` and `plan_escalated` events; red on the base. Then add the columns of design D8 to `metrics --weeks` and its `--json`. After it lands, record in `docs/agents/measurements.md` the first week's figures on the Lagrange and RESHER watches as `MEASURED <date>`, and retire the operator's plan-items.tsv bridge in the orchestrator skill's text. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_metrics_test.exs test/lagrange/loop/status_metrics_test.exs --max-cases 2` green.
  Fault-injection plan: count on time against the start's week instead of the due time's week, or with `<` at the due second; S1 must fail. Drop the `!` rule; S1 must fail on the mark.

## 5. Gates

- [x] 5.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-the-orchestrators-plan-in-the-loop --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
  Verify: mix gatehouse.openspec.ids (0 collisions), openspec validate --strict (valid) and mix openspec.check ran green; the commit gate ran precommit green on each of the three commits.
