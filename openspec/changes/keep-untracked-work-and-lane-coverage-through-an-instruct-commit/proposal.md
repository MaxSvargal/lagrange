## Why

Two faults of the person-instruction commit (`mix gatehouse.instruct`, `verification/FR-9135`) found on 2026-12-09 in lane work.

- **It destroyed untracked work.** After `Gatehouse.Instruct.record/4` (`lagrange@ffd5fccc88:packages/gatehouse/lib/gatehouse/instruct.ex:17`) committed the staged index, new untracked files of the worktree were gone; the lane recovered them with `git read-tree -u --reset`. A person's instruction about staged test moves must never touch files the person did not stage.
- **It covers one commit only.** `Gatehouse.Base.instruction/3` (`lagrange@ffd5fccc88:packages/gatehouse/lib/gatehouse/base.ex:501`) finds an instruction for a path between the lane base and HEAD, but `test_integrity` still judges the whole range from the lane base. In a lane holding two changes, the second change's task commit was refused for test moves of the first change that an instruction already covered, and each later commit needed a new `mix gatehouse.instruct`.

## Evidence

- 2026-12-09, a lane: new untracked files vanished after `mix gatehouse.instruct`; recovered with `git read-tree -u --reset`. Code: `packages/gatehouse/lib/gatehouse/instruct.ex:17`.
- 2026-12-09, a lane with two changes: the second task commit was refused for the first change's test moves. Code: `packages/gatehouse/lib/gatehouse/base.ex:501`.

## What Changes

- **`verification/FR-9157`: `mix gatehouse.instruct` leaves every path it did not commit as it was.** Untracked files, unstaged edits and ignored files are byte-identical before and after, whether it commits or refuses.
- **`verification/FR-9158`: an instruction covers its file for the rest of the lane.** `test_integrity` judges a test file an instruction commit covers from that commit's version of the file, not from the lane base; only edits after the instruction produce findings.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9157` and `verification/FR-9158` (added), beside `verification/FR-9135` (the instruction commit) and `verification/FR-9138` (who may instruct).

## Non-Goals

- Widening what `--covers` may name: `verification/FR-9137` stays.
- Letting an instruction cover a file's later removals: those need a new instruction.

## Metric

- Instruct commits per lane that only repeat an earlier covers: several in 2026-12-09 lanes; target 0.

## Impact

- `packages/gatehouse`: `Gatehouse.Instruct`, `Gatehouse.SourceRules.TestIntegrity` and `Gatehouse.Base.instruction/3`.
- Tests: `packages/gatehouse/test/gatehouse/instruct_worktree_test.exs` (new) and `packages/gatehouse/test/gatehouse/test_integrity_instruction_test.exs`.

## Consumers

- The orchestrator's person step and any lane holding more than one change.
  - Cost: `test_integrity` reads one more blob per covered file.
  - Escape hatch: a new instruction, as today.
