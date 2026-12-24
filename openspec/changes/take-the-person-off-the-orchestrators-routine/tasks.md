## 1. The vitals entry (`coding-loop/FR-2039`)

- [x] 1.1 Write `coding-loop/FR-2039/S2` first in `packages/lagrange_loop/test/lagrange/loop/vitals_test.exs`, calling `Lagrange.Loop.Watch.tick/2` with a fixed `:now` and an injected load and seat report over the test store; red on the base, where the ledger has no `vitals` kind. Then add the `vitals` and `vitals_acted` kinds to `Lagrange.Loop.Store.LedgerRule`, the `loop: [vitals: [minutes:]]` setting to `Lagrange.Loop.Config`, and `Lagrange.Loop.Vitals` with the clock entry of design D2 and D3, called from the tick after the plan due pass. Oracle: one entry per window with the load, seats, lane cap, repeats and runnable items in its data, and no agent or MCP call (an agent stub that fails on any call). {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/vitals_test.exs test/lagrange/loop/watch_test.exs --max-cases 2` green; S2 red on the base.
  Fault-injection plan: key the clock entry by tick instead of by window start; S2 must fail with two entries in one window. Drop the free-lane cut of the runnable items; S2 must fail on the item count.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the clock entry keyed by the tick time instead of the window start
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vitals_test.exs -- S2 went red with two vitals entries in one window
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the runnable items not cut to the free lanes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vitals_test.exs -- S2 went red with three runnable items for one free lane
- [x] 1.2 After 1.1, write `coding-loop/FR-2039/S1` first in `packages/lagrange_loop/test/lagrange/loop/vitals_wait_test.exs` with a seeded seat history (7-day median 50 minutes, a slowest `step:` row), a fixture `gate:RUN` record open for 3 hours and an injected load of 0.4 per core; red on the base. Then add the long-wait trigger of design D4, the `vitals acted KEY --started --drafted` verb of D5 in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and `Lagrange.Loop.Commands`, and the unacted entry first in `Lagrange.Loop.Orchestrator.brief/2`. Oracle: the entry names the run, its slowest step and the idle capacity; the brief lists it first until `vitals acted` names it. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/vitals_wait_test.exs test/lagrange/loop/vitals_test.exs test/lagrange/loop/orchestrator_test.exs --max-cases 2` green.
  Fault-injection plan: compare the elapsed time with the mean instead of the median; S1 must fail (the seeded history has one long outlier). Write a wait entry on every tick past the median; S1 must fail with two entries. Keep the acted entry in the brief; S1 must fail on the brief's first part.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the gate median computed as the mean
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vitals_wait_test.exs -- S1 went red with no wait entry (the 1000-minute outlier lifts the mean over 3 h)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the wait entry keyed by the tick, so every tick past the median writes one
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vitals_wait_test.exs -- S1 went red with two wait entries
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- acted entries kept in the unacted read
  Caught-by: packages/lagrange_loop/test/lagrange/loop/vitals_wait_test.exs -- S1 went red on the brief's first part after vitals acted
- [ ] 1.3 {after: `coding-loop/FR-887` is built} After 1.1, extend the oracle of `coding-loop/FR-2039/S2` in `packages/lagrange_loop/test/lagrange/loop/vitals_test.exs` with the `autonomy` figures of a seeded day; red until the entry carries them. Then read them from the function behind `metrics --autonomy` in `Vitals`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/vitals_test.exs --max-cases 2` green.
  Fault-injection plan: read the figures over 1 day instead of the command's default; S2 must fail on the seeded figure.
  Blocked: `coding-loop/FR-887` is not in openspec/specs on int/strat-1205 (checked 2026-12-06), so no `metrics --autonomy` function exists to read.

## 2. The rolling plan (`coding-loop/FR-2040`)

- [x] 2.1 After 1.1, write `coding-loop/FR-2040/S1` first in `packages/lagrange_loop/test/lagrange/loop/plan_horizon_test.exs`: plan items due over the next 4 hours, no person act for 60 minutes, then a tick; then `plan add` items to 12 hours and a second tick; red on the base. Then add `Lagrange.Loop.Attended.state/2` (design D6), the `plan_horizon` item opened and closed by the clock entry's pass, and the `attended:` line in the brief and its `--json`. Oracle: the item opens on the first tick and closes on the second; the brief says `attended: false`; a person act after the first tick turns it to `true` at once. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/plan_horizon_test.exs test/lagrange/loop/plan_due_test.exs --max-cases 2` green.
  Fault-injection plan: count the horizon from the earliest due time instead of the latest; S1 must fail with the item still open. Read the last act of any author instead of the person's; S1 must fail on `attended`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex -- the horizon counted from the earliest open due time
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_horizon_test.exs -- S1 went red: the item said 2.0 h covered instead of 4.0 h
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/attended.ex -- the last act of any author read instead of the person's
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_horizon_test.exs -- S1 went red: attended after the orchestrator's act 10 minutes before

## 3. The digest and the push (`coding-loop/FR-2041`)

- [x] 3.1 After 1.2, write `coding-loop/FR-2041/S1` first in `packages/lagrange_loop/test/lagrange/loop/digest_test.exs` with a fixture running base gate (elapsed and a seeded median), two approved changes, a `vitals` entry from 20 minutes ago and a stored check-in cursor; red on the base, where `digest` is no verb. Then add `Lagrange.Loop.Digest` and the `digest [--json]` verb (design D7). Oracle: the sections and their `source`, the estimate naming its run, and the check-in cursor file unchanged after the run. {tokens: 55000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/digest_test.exs test/lagrange/loop/checkin_test.exs --max-cases 2` green.
  Fault-injection plan: call the check-in with its cursor stored; S1 must fail on the cursor file. Order the queue by name instead of `Watch.rank/1`; S1 must fail.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/digest.ex -- the check-in called with its cursor stored (store: true).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/digest_test.exs -- S1 went red: the cursor file read 2026-12-05T10:05:00Z instead of the stored 09:00:00Z.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/digest.ex -- the queue sorted by name instead of the watch's start order.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/digest_test.exs -- S1 went red: a-change led b-change, which has priority 1.
  Note: the staging estimate is to green plus a staging deploy of unmeasured length; staging_deployed events carry no duration to take a median of.
- [x] 3.2 Write `coding-loop/FR-2041/S2` first in `packages/lagrange_loop/test/lagrange/loop/push_test.exs` with `on_wait` pointed at a script that appends its input to a file: a `push` with no question and no block, then one with a question while a person-addressed item is open; red on the base. Then add the `push` verb of design D8. Oracle: the script's file after each call, and the `push_skipped` event. {tokens: 25000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/push_test.exs --max-cases 2` green.
  Fault-injection plan: send when only person items are open and no question was given; S2 must fail with a line in the file. Leave the open person item out of the batch; S2 must fail on the second call's input.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- push sends when only person items are open and no question or block was given.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/push_test.exs -- S2 went red on the first push: it printed push sent: 0 questions and wrote the input to the on_wait file instead of skipping.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- the open person item left out of the batch.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/push_test.exs -- S2 went red on the second call's input: person was [] instead of the ask:c2 item.

## 4. Directives (`coding-loop/FR-2042`)

- [x] 4.1 Write `coding-loop/FR-2042/S1` first in `packages/lagrange_loop/test/lagrange/loop/directive_test.exs` in a temp repository holding an in-progress change with 3 of 7 tasks ticked: `directive add` once, then the same text again; red on the base, where the ledger has no `directive` kind. Then add the kind, the `directive add|done|list` verbs and the repeat rule of design D9. Oracle: one `directive` entry with `repeats: 2`, one item `directive:KEY` naming the count, the owner and `in-progress 3/7`, and a refused `add` whose owner names no change. {tokens: 45000}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/directive_test.exs test/lagrange/loop/orchestrator_test.exs --max-cases 2` green.
  Fault-injection plan: write a second entry on a repeat; S1 must fail on the entry count. Count all tasks as done; S1 must fail on `3/7`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/directive.ex -- a repeat writes a second directive entry under its own key.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/directive_test.exs -- S1 went red on the entry count: two directive entries instead of one.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/directive.ex -- every task of the owner change counted as done.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/directive_test.exs -- S1 went red: the item read in-progress 7/7 instead of 3/7.

## 5. The orchestrator skill

- [x] 5.1 After 1.2, 2.1, 3.2 and 4.1, edit `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` ("The cycle": read the unacted `vitals` entry first, start what it lists, draft the rest, `vitals acted`; keep 12 hours of plan items; unattended turns write no report; "Proactive pass": also on each `vitals` entry; "Asking the operator": push only through `push`, record each steering instruction with `directive add`) and `references/pacing.md`. {no-behavior: skill text} {tokens: 15000}
  Verify: `mix test ops/test/skill_names_test.exs` and `mix gatehouse.step prompt_names` green.
  Verified: ops/test/skill_names_test.exs 6 passed; prompt_names reports only references/lane-brief.md:9 (mix gatehouse.lane.start), a line this change does not touch and the base holds as is.

## 6. Gates

- [x] 6.1 {no-behavior: gate runs; no logic} Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate take-the-person-off-the-orchestrators-routine --strict`. Verify each exits 0. {tokens: 10000}
  Verified: precommit green on base int/strat-1205; gatehouse.openspec.ids 0 collisions; openspec.check exit 0 with GATEHOUSE_BASE=int/strat-1205 (against main it reports the approved status the int base set); openspec validate --strict valid.
