## Why

The owner, 2026-12-06 (translated): "quality and a guaranteed pass of all spec checks?" Today a change is approved
when `openspec validate --strict` and the status check pass (`Gatehouse.OpenSpec.Approve`, `verification/FR-1008`).
Everything else is found later, by a lane or by the loop:

- The readiness read of `verification/FR-1178` (`Gatehouse.OpenSpec.Ready`) prints `ready:` lines at approval and
  refuses nothing; the depends_on check of `verification/FR-1294` prints `unbacked:` and refuses nothing.
- No check asks whether each requirement has a scenario a task proves, whether the paths a task writes exist, or
  whether the tasks' edges form a cycle.
- The checks are five commands (`openspec validate`, `mix gatehouse.openspec.ids`, `mix openspec.check`,
  `approve --check`, the plan check), each with its own output. A spec author runs some of them.

RESHER (orchestrator, 2026-12-06): 760 SCR files in open changes, 143 commits in 7 days about SCRs or change requests.

The figures and where they were read are in design.md, Evidence.

## What Changes

- **One command (`verification/FR-9123`).** `mix openspec.ready CHANGE...` runs validate --strict, the ids check, the
  change's `openspec.check` findings, the readiness read, the card lint of `spec-process/FR-003` and coverage (each
  requirement has a scenario, each scenario a task that proves it), and prints one list. `--fix` first applies the
  mechanical fixes: ids re-taken through `id_next`, requirement header dashes, delta formatting.
- **Approval refuses a change that is not ready (`verification/FR-9124`).** `approve` and `approve --check` refuse
  with `approve.not_ready`, naming each finding. Waits on other changes stay notes, not refusals.

## Non-Goals

- The rehearsal at approval: `rehearse-a-change-before-it-is-approved`.
- New rules inside `openspec.check`: the command reuses the checks that exist.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9123`, `verification/FR-9124` (added).

## Metric

- Approved changes that fail a spec check after approval (a lane's `openspec.check` red on its own change, an SCR
  filed on a doable-as-written fault): RESHER 143 SCR commits in 7 days (2026-12-06). Target: none caused by a fault
  `openspec.ready` names.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`, `approve.ex`,
  `packages/gatehouse_openspec/lib/mix/tasks/openspec.ready.ex` (new), the root `mix.exs` alias list.
