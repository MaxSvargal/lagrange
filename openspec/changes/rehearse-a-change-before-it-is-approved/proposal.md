## Why

A spec that cannot be done as written is found today by the coder, mid-task, and becomes an SCR while the task
stops. RESHER (orchestrator, 2026-12-06): 760 SCR files in open changes and 143 commits in 7 days about SCRs or change
requests. Lagrange has `mix lagrange.loop run --dry-run` (`Lagrange.Loop.Plan`) and `mix lagrange.loop rehearse`
(`coding-loop/FR-246`), but approval requires neither, and `coding-loop/FR-1972` keeps every gate, land and train
free of real agent turns, so nothing runs a turn on a change before its coders do.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **An approval rehearsal (`coding-loop/FR-2113`).** `mix lagrange.loop rehearse CHANGE --approval` writes the
  change's dry-run plan and runs one turn of the cheapest model on its first startable task, in a scratch worktree of
  the base, asking only whether the task is doable as written and which spec lines are not. It commits nothing in the
  product and writes `approval-rehearsal.txt` keyed by the hash of the change's text. It runs on request, on the loop
  host through `coding-loop/FR-473` when the local CLI is not signed in.
- **Approval reads the record (`coding-loop/FR-2114`).** `approve` refuses a change with no record for its current
  text (`approve.unrehearsed`) or with a `not_doable` record (`approve.not_doable`, each finding named as a spec fix to
  make in the draft). Approval starts no turn, so `coding-loop/FR-1972` holds.

## Non-Goals

- A rehearsal of every task: one turn per change is the cheap probe; the rest is the readiness gate's static checks.
- SCRs after approval: they stay for faults found later; this moves the found-at-start ones before approval.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2113`, `coding-loop/FR-2114` (added).

## Metric

- SCRs filed on a change within 48 hours of its approval for a spec not doable as written. RESHER baseline: 143 SCR
  commits in 7 days (2026-12-06). Target: half within a month of the change landing, counted from `scr/` files'
  dates against approval commits.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex`, `rehearse_on_host.ex`, `plan.ex`;
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` through a record reader the loop's settings name
  (`openspec: [approval_record:]`), so the package names no loop module.
