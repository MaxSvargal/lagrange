## Why

On 2026-11-11 an approved change (`stabilize-the-loop-and-main-gate`, task
6.1) loosened `test_integrity`, and the orchestrator's approval did not see
it. The owner had to decide after the fact. `approve --by orchestrator`
escalates the principles, the OpenSpec settings, `critical` changes and
contracts that name unlisted apps, but not a delta that weakens a guard.

Metric: guard-loosening changes approved without a person, found by
comparing `guards:` in each approved change with its `Approved-By:`
trailer. The change worked when this is 0; today it is 1.

## What Changes

- A list of guard requirements, `openspec/guards.txt`, one id per line,
  holds the requirements of the read-only, test_integrity, task-ledger and
  push-guard steps and of the hooks.
- `mix gatehouse.openspec.approve` prints, and records in the change as
  `guards:`, every listed requirement the spec delta modifies or removes.
- Such a change needs `--by person`; the orchestrator actor is refused with
  the requirement ids and the reason.
- No new gate step: an existing command gains an escalation case, next to
  the ones it has.

## Non-Goals

- Judging whether the edit loosens or tightens; the person decides.
- Standing permission 3 (a patch that tightens a guard) is outside this
  command and unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1188` is added (a change that modifies a
  guard needs a person). `verification/FR-1008` is the command's requirement;
  it lives in approved open changes and not yet in the living spec, so a
  new id takes this rule.

## Impact

- `Gatehouse.OpenSpec.Approve` (its `escalation/4` step), the new
  `openspec/guards.txt`, and the `.openspec.yaml` field `guards:`.
- Apps: gatehouse_openspec.
