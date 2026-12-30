## Why

`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:356` checked a draft's metric, contract, proposed contract and forward review one after the other and refused at the first gap. A draft with three gaps cost its author three approval runs, each after a repair and a commit.

## What Changes

- **`verification/FR-12275`: one refusal names every gap.** The four checks all run; the refusal joins their findings and carries the `fix:` line of each.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-12275` (added), beside `verification/FR-1102` and `verification/FR-1380`.

## Non-Goals

- The checks after these four (a late amendment, the plan of the contract, the escalation list): they judge a draft that is complete.

## Metric

`approval_runs_per_draft`, baseline one per gap, target one for all gaps. Falsified if a draft refused once is refused again for a gap it already had.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Approve`.
