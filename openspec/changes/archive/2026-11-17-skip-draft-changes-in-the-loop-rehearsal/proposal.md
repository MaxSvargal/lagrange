## Why

A batch of four draft changes beside one real loop change went red on
2026-11-15 after 50 minutes: `openspec/changes/<draft>/rehearsal.txt is
missing or rehearsed another tree`. A draft holds a proposal, a design,
specs and tasks, no approval and no implementation, so it cannot change the
loop's behaviour. A rehearsal of it spends a real agent turn and proves
nothing.

The rehearsal that judged the drafts is `stale/1` at `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex:56`.

## What Changes

- `Ops.LoopRehearsal` stops naming a change whose `.openspec.yaml` reads
  `status: draft` when it names the changes a diff touches, in `judge/2`
  and in `pending/2`, read with the `Gatehouse.OpenSpec.Metadata` reader the
  change status gate uses.
- A change a `Change:` trailer of the range names is still named, draft or
  not.
- `coding-loop/FR-246` gains the scenario `S8` for the draft case.

## Non-Goals

- No change to how an approved or in-progress change is judged.
- No change to the base note of `coding-loop/FR-390`.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-246`.

## Impact

`ops/lib/loop_rehearsal.ex` and one test file under `ops/test`.

## Assumptions

- A draft cannot carry loop code, because an agent's diff may add a change
  only as a draft and the approval is a person's act.
