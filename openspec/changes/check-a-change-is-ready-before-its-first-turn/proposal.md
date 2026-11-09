## Why

A loop run of `fix-three-load-and-selection-holes-found-on-1109` paid for
turns that parked at once: task 1.1's Verify named
`mix gatehouse.flake ... --load 2`, a Mix task that existed only in a
change that had not landed, and task 3.1 did the same. In
`converge-a-loop-host-in-one-command` tasks 6.1 and 7.1 were withdrawn
as "waits for a change to land, and it is not archived", and tasks 6.2,
8.1 and 10.1 had no `{tokens: N}` estimate. Each cause was readable from
the base before the first turn. `Lagrange.Loop.Tasks.skip_reason/2`
already skips a task whose text says it waits for a change that is
still open (`coding-loop/FR-235`), but only the loop's start reads it,
and nothing reads a Verify line against the Mix tasks the base defines.

## What Changes

- A static readiness check reads an approved change's open tasks
  against a tree: a `mix` task named in a task's Verify text that the
  tree does not define, a task text that waits for a change still under
  `openspec/changes/`, a `depends_on` change not archived, and a task
  without a `{tokens: N}` estimate.
- `mix gatehouse.openspec.approve` prints the findings of each change it
  approves (or would approve with `--check`); a finding never refuses
  an approval.
- The loop parks a task with an unknown Mix task, or one that waits for
  an open change, before it starts a model turn: a `skipped` event with
  the reason, as `coding-loop/FR-235` does.

## Non-Goals

- Compiling any tree, reading the network, or running the Verify
  command.
- Skipping a task for a missing estimate: it stays a warning.
- A loop pre-turn skip for `depends_on`: the watch already starts a
  change only when its open dependencies are in the run or archived.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1178`.

## Impact

- `gatehouse_openspec`: `Gatehouse.OpenSpec.Ready`, called by
  `Gatehouse.OpenSpec.Approve` and `mix gatehouse.openspec.approve`.
- `lagrange_loop`: `Lagrange.Loop.Tasks.pick/2` reads `Ready`.

## Consumers

- Axonn, Reelsberry, RESHER: the report appears in their approval
  output, and the loop parks their tasks the same way through their pin.
  Cost: one `git grep` per check, no compile.
  Escape hatch: a Verify that names a task created by the change's own
  tasks is not a finding.
