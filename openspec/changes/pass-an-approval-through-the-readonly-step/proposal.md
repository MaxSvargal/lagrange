## Why

RESHER change 183 (D9.2, task 3.1) moves RESHER's own readonly check onto
`Gatehouse.Steps.step(:readonly)`. RESHER's step passes the commits that
`mix gatehouse.openspec.approve` writes (`Approved-By: orchestrator` or
`person`, files only in open change folders); the platform step passes only
a person commit whose `Person:` authored it and `persons:` lists
(`verification/FR-9121`, `packages/gatehouse/lib/gatehouse/ceilings.ex:72-99`). Moving over today would refuse RESHER's approval
commits, for example cb92ee21e (run 238), 8c74c047c "Approve 8 changes" and
0979731ca "Approve 14 changes".

## What Changes

- **`verification/FR-9139`: the `readonly` step passes what an approval wrote.**
  For each commit in the range that changes a read-only path of an open
  change, `Gatehouse.OpenSpec.Approve` is replayed over a copy of the
  commit's parent for the open changes the commit touches; the path passes
  when every such commit leaves exactly the replay's content. Anything else
  stays a finding. No trailer is trusted.
- `Gatehouse.OpenSpec.readonly_written/3` answers with
  `Gatehouse.OpenSpec.ApproveReplay.written/3` beside
  `Gatehouse.OpenSpec.ArchiveMove.written/3`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9139` (added).

## Non-Goals

- A trailer, author or environment switch that opens read-only paths.
- A narrowing (`--narrow`): it stays a person's commit under
  `verification/FR-9121`.
- RESHER's own step: RESHER moves onto `Gatehouse.Steps.step(:readonly)`
  after its pin raise.

## Metric

- RESHER approval commits the platform `readonly` step refuses: 3 of the 3
  named above; target 0.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`,
  `packages/gatehouse_openspec/lib/gatehouse/open_spec/approve_replay.ex`.
- `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_replay_test.exs`.
