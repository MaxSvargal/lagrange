## Why

The runner archives a finished change before landing, which moves
`openspec/changes/NAME/` to `openspec/changes/archive/YYYY-MM-DD-NAME/`.
The `loop.rehearsal` step reads only `openspec/changes/NAME/rehearsal.txt`,
so a loop change that touches the loop's accounting fails the land gate
after archive, though the archived `rehearsal.txt` records the right tree
(server loop run cbc58ace).

## What Changes

- `loop.rehearsal` also reads `rehearsal.txt` from
  `openspec/changes/archive/*-NAME/`, the newest match when several, and
  compares its tree hash the same strict way (`coding-loop/FR-246`, new
  scenario S4).

## Non-Goals

- Any other step that reads a change's own directory.
- A looser tree comparison.

## Impact

- `ops/lib/loop_rehearsal.ex` and `ops/test/gates/loop_rehearsal_test.exs`.
- Capability: `coding-loop`.

## Consumers

- The `loop.rehearsal` step in `precommit` and `prepush`. Cost: none; a
  change with no archived directory is read as before.
