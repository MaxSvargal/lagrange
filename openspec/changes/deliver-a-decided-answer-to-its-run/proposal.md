## Why

On the 217 loop host (2026-11-28 and 2026-11-29) a decided ask never reached its run, and
three loops waited behind the loop's own bookkeeping:

- `recover-stopped-builds` (Axonn) task 2.5 asked a design question; the orchestrator's answer
  was recorded on 2026-11-28 19:35 (`decide` later refused with "already decided"). Three
  `run recover-stopped-builds --from ...` (loops c2fe765b, 452aa6c9) each ended `waiting` at once
  with `held ... reason=waits on 3f1ebf15` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:539`):
  `run` holds a change on any run in `Inbox.waiting/1`, answered or not, and only a `watch` tick
  calls `Runner.answer/4`. No watch runs on the host, so an answer waits for good.
- `run CHANGE --from LOOP` waited for a slot held by `LOOP` itself (32d539c4, 0de3cd03, both
  ended): the owner file of the loop it continues counts as a live holder. The orchestrator
  removed the owner files by hand. `coding-loop/FR-1505` of keep-the-loop-host-moving (an ended
  holder does not block a take) covers it; this change depends on it and adds nothing for it.
- A memory hold reads as a hygiene failure: `Gatehouse.Gates.held/2` prints the step's report-only
  findings first (`hygiene_ceiling ... 1 > 0`) and the ask quotes them, while the cause is the line
  "source_rules peaked at 191 MB against its baseline of 36 MB"
  (`packages/gatehouse/lib/gatehouse/memory.ex:101`). Two runs (26584a23, 1cd583d4) parked as
  person items on it.
- A loop's landing prepush waits up to 60 minutes for the heavy seat
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:28`) and exits 75 `capped` when an Axonn
  ci-gate prepush holds it for longer (2.5 h on 2026-11-28); the loop then needs a manual rerun.

- A finish that parks leaves its work unlanded: a `run --from` of a `finish_parked` loop
  (FR-1504's 34e843d5) ended `converged` with no task and no landing, and the archived work
  waited on its branch until the orchestrator landed it from the Mac.
- keep-the-loop-host-moving's finish parked on conflicts in `openspec/changes/archive/INDEX.tsv`
  and `openspec/specs/obligations.lock`, files the gates write; once merged, the landing prepush
  refused a stale `loop.rehearsal` record, which only a new rehearsal fixes.
- host-tiers' second finish repair (8056ffdb) committed nothing and still counted as a repair.

## What Changes

- `run` delivers each (`coding-loop/FR-1509`) recorded answer of a run it would hold a change on (the same call a watch
  tick makes) before it holds, and holds only on runs with no recorded answer.
- (`gatehouse` side, `coding-loop/FR-1510`) A memory hold's ask and finding lead with the peak line and name `mix gatehouse.memory --write`;
  report-only findings of the held step follow under their own heading and never become the ask.
- (`coding-loop/FR-1511`) A heavy-seat wait that runs out while another product's run holds the seat parks the loop as
  `waiting` on the seat (an orchestrator item), and the next `watch` tick or `run --from` resumes it;
  it does not end the loop with exit 75.

- (`coding-loop/FR-1541`) A rerun of a parked finish lands its branch before it ends `converged`.
- (`coding-loop/FR-1542`) A finish conflict only in generated files is resolved by regenerating them.
- (`coding-loop/FR-1543`) The finish rehearses again when the merged base changed the loop's code.
- (`coding-loop/FR-1544`) An empty repair commit is a failed repair round.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/runner.ex` (holding, answers, slot take),
`packages/lagrange_loop/lib/lagrange/loop/gate.ex`, `packages/gatehouse/lib/gatehouse/gates.ex`
(`held/2`), with tests in `packages/lagrange_loop/test/lagrange/loop/` and
`packages/gatehouse/test/`.

Operator 2026-11-29: «Черновик одобряю» and «Применяй все предложения»; FR-1541..1544 were added from the orchestrator's report of the same day.
