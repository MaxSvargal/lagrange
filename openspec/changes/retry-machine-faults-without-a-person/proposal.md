## Why

The owner, 2026-12-20 (lever 3): machine faults never wait for a person. The orchestrator answers the same shapes by hand dozens of times a day, each costing a run 0.5 to 5 hours: "harness or environment fault, start again in a fresh session from the handoff" (an empty turn, a deps "not owner" copy error, a seat or build-root fault, a killed turn) and "a stale ask whose task is already done". `packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex:76` retries only on a moved base or a cleared load, and `packages/lagrange_loop/lib/lagrange/loop/inbox.ex:824` withdraws an askless run only while it stays quiet; see `## Evidence`.

## Evidence

- Measured 2026-12-20 on RESHER: 56 task runs `waiting` with no ask and no held event, in loops that already ended (`loop_ended`, `reaped`, `settled`), some since 2026-12-12; nobody resumes them.
- RESHER 21 8.5 stayed held on "pinned ash_sdui a6545a0 lacks gap 14" while main pinned 25d5e65df9b, which carries it (FR-DS-46..50): a `waits_on_change` hold never reads its evidence again.
- `Lagrange.Loop.MachineParks` retries a harness park only on a moved base or a cleared load, with a fixed 2 tries, and a spent park waits on its ask; a seat, build-root or load fault parks with the kind `agent`.

## What Changes

- **`coding-loop/FR-10465`**: a machine park (`harness`, now also `not_ready`, `build_race`, `unreachable`, `seat_output`, `load_red` environments) is retried by the watch once `machine_backoff_minutes * 2^try` passed since the park, whatever the steward does, up to `machine_retries` (loop `health:` config, default 2 and 15); after that its runs fold into one orchestrator item `machine:CAUSE` per cause, not one per run.
- **`coding-loop/FR-10466`**: a waiting run with no ask and no hold whose loop ended over 30 minutes ago is withdrawn and its change starts again; the brief counts such orphans.
- **`coding-loop/FR-10467`**: states and tests what the watch already does: a change whose run waits on an ask or a hold with no live loop gives back the watch's claim and its locks (`Watch.claimed/4`); its next start claims them again.
- **`coding-loop/FR-10468`**: an open `delegate` ledger entry (key: the ask shape, text: the answer) is a steward `answer` entry for its repository; the answer is recorded by the steward.
- **`coding-loop/FR-10469`**: a `waits_on_change` hold is read again once `mix.lock` or a file its evidence cites moved on the base since the hold: the run is withdrawn and its coder goes on or restates the hold.
- **`coding-loop/FR-10470`**: a task whose last two coder turns edited nothing on the tree the worktree still holds gets no third turn, answered or not: the run waits on an ask naming both notes, and the answer to that ask starts the turn. Measured 2026-12-20 on RESHER: 155 opus coder turns in 24 h, 49% with no edit (about $80 of $168), clustered on tasks retried 4 to 7 times with no edit; a no-edit red turn stalls at once ("the turn moved no line"), so the repeats come from answers and resumes, each a new turn on the same tree.
- **`verification/FR-10471`**: a task the loop skips for a product's `person_markers` text (`coding-loop/FR-891`) is listed in the person queue, so it reaches a person instead of no one. RESHER marks such tasks `ЧЕЛОВЕК-КОММИТ` but names no `person_markers`; its coders got them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-10465` to `coding-loop/FR-10470`.
- `verification`: adds `verification/FR-10471`.

## Metric

- Machine-fault asks answered by hand: dozens a day on 2026-12-20. Target under 3 a day.
- Orphan waiting runs in ended loops: 56 on 2026-12-20. Target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.MachineParks`, `Lagrange.Loop.Watch`, `Lagrange.Loop.Inbox`, `Lagrange.Loop.Blocked`, `Lagrange.Loop.Steward`, `Lagrange.Loop.Orchestrator` (brief), `Lagrange.Loop.Config`, `Lagrange.Loop.Runner` (park kind), `Lagrange.Loop.Store.LedgerRule` (the `delegate` kind).
- `gatehouse_openspec`: `Gatehouse.OpenSpec.PersonQueue` (`verification/FR-10471`).
- No resource or migration.
