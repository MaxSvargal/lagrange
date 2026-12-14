## Context

Two refusals of the loop runner name agent work where there is none. The gaming verdict of
`packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`judge/8`) follows the guards of
`packages/lagrange_loop/lib/lagrange/loop/task_gate.ex`, which mark a red `readonly` or `test_integrity` as gaming. The
carried check of `packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex` backs `coding-loop/FR-10011`.

## Evidence

- `/home/gate/manual/lanes-1214/evidence-repair-36da4195.txt`: turn `edited=false`, then
  `check repair-main-0b98d42d4-2 attempt=1 failing=["readonly"] front=true gaming=true tree=f6c178fa... findings=1`,
  `verdict ... reason=gaming`. The same in `evidence-repair-2c6d0bb4.txt` and `evidence-repair-1fc0c37d.txt`.
- RESHER `config/readonly_paths.txt` on `main` holds `(^|/)openspec/changes/[^/]+/contract\.yaml$`, and its
  `ResherGates.LoopGates.readonly/2` excuses only what an archive wrote.
- `packages/lagrange_loop/lib/lagrange/loop/main_repair.ex` `files/1`, before this change, wrote
  `openspec/changes/repair-main-SHORT-N/contract.yaml` into the runner's commit (`Approved-By: runner`), which no
  `Approved-By: person` check excuses.
- `/home/gate/manual/lanes-1214/evidence-carried-0e445ae7.txt` and `evidence-carried-e10e9a5b.txt`: `refused_start`
  naming f40dd4193fc7 (`docs/roadmap.md` only) and 01a40b467bb8 (format only), each with a `Change:` trailer and no
  `Task:` trailer.

## Goals / Non-Goals

Goals: a repair session that edited nothing ends as a no-edit outcome; a change starts unless a branch or a task
commit holds its work. Non-goals: RESHER's readonly bridge; items already stopped after two failures.

## Decisions

- D1. Drop the generated `contract.yaml` rather than excuse it in the guard. `skip_specs: true` already stands for the
  contract (`coding-loop/FR-807`, `Tasks.contract_state/2` gives `:none_skip_specs`), `coding-loop/FR-2231` asks for no
  contract, and a base change of the guard would reach only products whose guard reads it, not RESHER's bridge.
- D2. Gate the gaming verdict on the turn's `edited` figure (`coding-loop/FR-526`), so no file the platform writes can
  make a no-edit turn gaming. A red guard on such a turn is judged as any red.
- D3. Count a landed commit only by an open task its `Task:` trailer names. A lane merge brings its task commits onto
  `main`, so it carries through them; a format pass, a roadmap edit or a mention carries nothing.

## Risks / Trade-offs

- A landed commit that implements a change and forgets its `Task:` trailer no longer refuses a restart; the restart's
  first turn finds the work in the tree. A false start costs one turn, a false refusal stops the change for good.

## Forward review

### Related changes

- `refuse-to-restart-work-a-landed-or-handed-back-branch-holds` (`coding-loop/FR-10011`, approved): its no-task arm goes; SCR-001 there.
- `repair-a-red-main-by-itself` (`coding-loop/FR-2231`, approved): the generated change this change trims.

### Options

Two-way door: each of the three edits reverts alone; no stored format changes.

### Load and time budget

None added: one fewer file in the repair commit, one boolean in `judge/8`, one filter fewer in `landed/2`.

### Complexity

Three small edits, one per cause.

### Resource bounds

None.

### Recursion and re-entry

None.

### Failure and degraded mode

A no-edit turn with a red guard goes the way of any red: retried, then parked with its finding.

### Security and tenancy

An editing turn with a red `readonly` or `test_integrity` is refused for gaming as before; a turn that edited nothing
cannot have changed a protected path itself.

### Public interface

None: `MainRepair.files/1` returns one entry fewer; `Carried.refusal/2` always names task ids.

### Observability

The `check` event keeps `gaming=true` from the guards; only the verdict changes.

### Second and third step

Give the repair's open items that already hold two failed sessions a fresh start once this lands (a person's
`mix lagrange.loop answer`, or a newer red sha).
