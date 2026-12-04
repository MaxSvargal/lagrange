## Why

The owner, 2026-11-29 (translated): "They must run every check on the CI server; this is a rule and a law." Then,
correcting the first plan the same day (translated): "Do not overcomplicate what can be done simpler. Fill the CI
server first, and give only the remaining load above that to the loops server."
At 05:47Z the loop host 130.17.17.61 sat at load 80 on 16 cores while the check host 178.172.172.255 had idle bursts.
Checks stay on 130 by these rules:

- **A finish-time estimate keeps a run here.** `Gatehouse.HeavyRun.Route.decide/4` picks the seat that would finish
  first (`lagrange@110643c55:packages/gatehouse/lib/gatehouse/heavy_run/route.ex:58`, `testing/FR-1347`,
  `testing/FR-1488`, `testing/FR-1438`, `coding-loop/FR-772`), and with no known duration the local seat wins. The
  loop's route takes that choice and only overrides it over the local ceiling
  (`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/gate/route.ex:59`, `coding-loop/FR-723`).
- **`mix precommit` asks the gate host only under load or after a wait.** `Gatehouse.GateSlot.Offload` moves a run
  when the five-minute load is over the cores or after 60 s without a slot
  (`lagrange@110643c55:packages/gatehouse/priv/mix/gate_slot.exs:974`, `testing/FR-1247`), and the commit hook's gate
  worker runs `mix gatehouse.run precommit --json`, which never offloads
  (`lagrange@110643c55:packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh:80`).
- **A lost seat ends the run, or runs it here at once.** The offload ends with exit 255
  (`lagrange@110643c55:packages/gatehouse/priv/mix/gate_slot.exs:1024`); focus runs here at once
  (`lagrange@110643c55:packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex:80`, `coding-loop/FR-1660`).
- **The edit hook runs `mix test` here** after every edit of a test file
  (`lagrange@110643c55:packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json:47`), the finding that
  `run-no-tests-from-the-edit-hook-on-an-agent-host` (`verification/FR-1577`, approved) answers with a host rule.

## What Changes

- **`testing/FR-1616`: fill the gate host first.** Whenever a remote seat exists, every check kind goes to a remote seat
  with room: under its ceiling and, for a heavy kind, with a free heavy seat; among several, the most free cores. No
  duration estimate decides for local; the route line still shows the estimates. Only when no seat has room, or none
  answers, does the run stay here, and the line ends `-> local (overflow: no seat has room)`. A seat that refuses the
  run at start (busy, below its floor) is an overflow too. A lost connection asks the seat once more, then the run
  runs here. `mix precommit` (and the commit hook's gate worker, now `mix precommit --json`) goes to the gate host
  first, before it takes a local slot; the heavy queue and the host prepush take the same decision. The edit hook
  runs no test per edit: its entry leaves `hooks.json`, and tests run in the task gate. `GATEHOUSE_LOCAL_ONLY=1` or no
  seat runs here, as today.
- **`coding-loop/FR-1891`: the loop's checks follow it.** The task gate (precommit, the routed prepush) and
  `mix lagrange.focus` take the same decision, retry a lost seat once, then run here. The coder prompt's `<long_jobs>`
  says focus goes to the gate host first and runs here only on an overflow.

This change replaces the finish-time choice of `testing/FR-1347`, `testing/FR-1488/S2`, `coding-loop/FR-723/S5`
and `gates/FR-069/S2`, the load and wait triggers of `testing/FR-1247/S1` and the waiter that leaves the line in `testing/FR-1317/S5`, the lost-host end of `testing/FR-1405/S2`, the immediate local run of a lost seat in
`coding-loop/FR-1660/S3`, and the host rule of `verification/FR-1577` (per edit, nothing runs anywhere). Their tests
are rewritten to this rule (`Test-Rewrite:`); their other scenarios stand.

## Non-Goals

- Changing the lane gate's floor, seats or wait on 178.
- Routing a step that is not a check (format, compile of a mix task, `mix openspec.check`).
- A host setting: the rule holds on every host with a seat.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1616`.
- `coding-loop`: adds `coding-loop/FR-1891`.

## Metric

- Check runs on 130 while 178 has a seat with room: 0 (MEASURED 2026-11-29 05:47Z: 130 at load 80 on 16 cores, checks
  running there, 178 with idle bursts).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/route.ex`, `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex`,
  `packages/gatehouse/priv/mix/gate_slot.exs`.
- `packages/lagrange_loop/lib/lagrange/loop/gate.ex`, `packages/lagrange_loop/lib/lagrange/loop/gate/route.ex`,
  `packages/lagrange_loop/lib/lagrange/loop/focused_tests.ex`, `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`.
- `packages/gatehouse_openspec/priv/claude_plugin/hooks/hooks.json`,
  `packages/gatehouse_openspec/priv/claude_plugin/scripts/gate-worker.sh`.
- Packages `gatehouse`, `lagrange_loop`, `gatehouse_openspec`. No app, resource or contract change.
