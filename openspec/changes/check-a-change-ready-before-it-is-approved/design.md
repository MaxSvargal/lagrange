## Context

`Gatehouse.OpenSpec.Approve.approve/3` refuses on `Validity.change/3` and `Status.reason/2` and collects
`Ready.change/2` findings into its result without refusing. `approve --check` is the dry run a spec lane runs.
`mix openspec.check` is an alias in the root `mix.exs`.

## Decisions

- **D1. One module, existing checks.** `Gatehouse.OpenSpec.Ready` gains `report/3`, which calls `Validity`, the id
  check, the change-scoped `openspec.check` findings, its own readiness read and `Card.lint/2`; it adds only the
  coverage rule. Nothing is re-implemented.
- **D2. What refuses.** Errors refuse: invalid delta, id collision or unreserved id, an `openspec.check` error on the
  change's files, a card fault, a requirement with no scenario, a scenario no task proves. A wait on another change,
  an open dependency and a missing Mix task that a task of the change itself creates are notes: they are scheduling,
  not quality.
- **D3. Autofix is mechanical only.** Ids, the dash in a requirement header, header levels and scenario bullet shape.
  A fix that needs a choice (which task proves a scenario) is a finding, never a guess.
- **D4. A finding on another change is `base:`.** It is printed and never fails the run, so one bad change does not
  block another's approval.
- **D5. No override.** A person fixes the change, or runs `--fix`; there is no flag that approves a change that is
  not ready.

## Risks / Trade-offs

- [Existing approvals of drafts with old-style tasks stall] -> `--fix` and the plan fill of `spec-process/FR-004` add
  most fields; the rest is named per task.

## Evidence

MEASURED 2026-12-06 by the orchestrator (brief of lane lgconveyor-1206): RESHER holds 760 SCR files in open changes
and made 143 commits about SCRs or change requests in the 7 days before.

MEASURED 2026-12-06 by lane lgconveyor-1206 in this repository at `baca39ef6`: 852 open changes (750 approved, 42
in progress, 60 draft); 110 of them hold an `scr/` directory. Read at the same commit:
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex` refuses on validity and status only and returns
`ready:` findings unrefused; `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex` documents that
neither `ready:` nor `unbacked:` lines refuse.

## Forward review

### Related changes

- Builds on `write-each-task-as-a-card` (the card lint). Read by `rehearse-a-change-before-it-is-approved` and
  `draft-from-gaps-when-approved-work-runs-low`. Reuses `verification/FR-1178`, `verification/FR-1008` and
  `verification/FR-1294` unchanged.

### Options

One-way door: approval refuses a change that is not ready, and no flag overrides it; `--fix` clears the mechanical findings in one command.

### Load and time budget

The sum of the checks it calls, run once each; the coverage rule adds one read of the change's files.

### Complexity

O(changes named + their files).

### Resource bounds

One process; the id re-take writes only the change's own files.

### Recursion and re-entry

`--fix` runs once, then checks; a second run finds nothing more to fix.

### Failure and degraded mode

A check that cannot run (no `openspec` CLI) is an `error` naming the cause; approval stays refused, which is the safe
side for a person's spec.

### Security and tenancy

n/a: reads and writes the repository only.

### Public interface

New Mix task `mix openspec.ready [--fix] CHANGE...`; new refusal `approve.not_ready`.

### Observability

Each refusal appends a friction ledger row as the approve task's other refusals do (`verification/FR-1106`).

### Second and third step

The pre-push hook can run it on each pushed draft.
