## Why

On 2026-11-11 a change was approved without `proposed/contract.yaml`. Its
first ticked task then failed `mix openspec.check` with "ticked without a
contract", and the orchestrator had to write the contract and approve
again. The approval is the one point where the gap is cheap to refuse; the
later check (`approve-a-change-at-work-by-amendment`, `verification/FR-1142`)
only reports it after work has begun, and does not stop the approval.

Metric: approvals followed by a "ticked without a contract" finding or a
second approval of the same change. Today 1 per incident week; the change
worked when it is 0, read from `decisions.tsv` and the friction ledger.

## What Changes

- `mix gatehouse.openspec.approve` refuses a change that has tasks and no
  `proposed/contract.yaml` or approved `contract.yaml`, and names the fix.
- The `openspec-propose` skill always writes `proposed/contract.yaml` for a
  change with tasks, with its status, level, version, requires, resources
  and scenario list.
- No new gate step.

## Non-Goals

- Judging the contract's content; the existing proposed-contract refusal
  does that.
- The `mix openspec.check` finding of FR-1142.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1187` is added (an approval needs a
  contract to move). `verification/FR-1008` is the command's requirement;
  it lives in approved open changes and not yet in the living spec, so a
  new id takes this rule.

## Impact

- `Gatehouse.OpenSpec.Approve` and the plugin's `openspec-propose` skill.
- Apps: gatehouse_openspec.
