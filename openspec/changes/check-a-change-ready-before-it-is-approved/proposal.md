## Why

The owner, 2026-12-06 (translated): "quality and a guaranteed pass of all spec checks?" Today a change is approved
when `openspec validate --strict` and the status check pass (`Gatehouse.OpenSpec.Approve`, `verification/FR-1008`).
Everything else is found later, by a lane or by the loop:

- The readiness read of `verification/FR-1178` (`Gatehouse.OpenSpec.Ready`) prints `ready:` lines at approval and
  refuses nothing; the unbacked-edge check of `verification/FR-1294` prints `unbacked:` and refuses nothing.
- No check asks whether a task's card is complete or whether its Verify names a Mix task the tree defines before the
  change is approved.
- The checks are five commands (`openspec validate`, `mix gatehouse.openspec.ids`, `mix openspec.check`,
  `approve --check`, the plan check), each with its own output. A spec author runs some of them.

The owner, 2026-12-06 (translated), on a first draft that added a `mix openspec.ready` command: "Why not one
openspec.check?" The readiness rules are therefore rules of the existing `mix openspec.check`
(`verification/FR-068`, `gates/FR-028`), scoped to a change when one is named, with its fixes run by `--fix`
(`verification/FR-045`). No second command exists.

RESHER (orchestrator, 2026-12-06): 760 SCR files in open changes, 143 commits in 7 days about SCRs or change requests.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **The readiness rules are rules of `mix openspec.check` (`verification/FR-9125`).** One step of
  `Ops.Gates.steps(:openspec_check)` runs, per change: `openspec validate CHANGE --strict`, the colliding and
  unreserved id checks, the task card of `spec-process/FR-003` (`writes`, `reads`, `after`, `proves`), a Verify
  that names a defined Mix task and an estimate on each open task (`verification/FR-1178`), and a cited reason for
  each `depends_on` edge (`verification/FR-1294`). `mix openspec.check CHANGE...` fails only on the named changes'
  findings and prints the rest as `base:`; a run with no change named prints a draft's readiness findings as
  warnings. `mix openspec.check --fix CHANGE...` first runs each mechanical fix: colliding ids re-taken
  (`verification/FR-1382`), unreserved ids claimed (`verification/FR-1158`), unbacked edges dropped.
- **Approval refuses a change that is not ready (`verification/FR-9126`).** `approve` and `approve --check` call the
  same rule module and refuse with `approve.not_ready`, naming each finding and the `mix openspec.check --fix CHANGE`
  that clears the mechanical ones. A wait on another change stays a note.
- `verification/FR-1178` and `verification/FR-1294` change their approval sentence from "prints and does not refuse"
  to "refuses with `approve.not_ready`".

## Non-Goals

- A new command or alias: there is no `mix openspec.ready`.
- The rehearsal at approval: `rehearse-a-change-before-it-is-approved`.
- A coverage rule beyond `proves`: a requirement without a scenario already fails `openspec validate --strict`, and a
  scenario a task names already reaches the proposed contract check.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9125`, `verification/FR-9126` (added); `verification/FR-1178`,
  `verification/FR-1294` (modified).

## Metric

- Approved changes that fail a spec check after approval (a lane's `openspec.check` red on its own change, an SCR
  filed on a doable-as-written fault): RESHER 143 SCR commits in 7 days (2026-12-06). Target: none caused by a fault
  `mix openspec.check CHANGE` names.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex` (the rule module), `approve.ex`,
  `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex`.
- `ops/lib/gates.ex` (one step), `ops/lib/mix/tasks/openspec.check.ex` (`CHANGE...` and `--fix`).
