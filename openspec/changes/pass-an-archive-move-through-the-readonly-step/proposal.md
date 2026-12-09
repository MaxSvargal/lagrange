## Why

The owner (2026-12-08): the RESHER coding loop's archive commit is refused
by the readonly step, so finished changes never archive. Fix it at the root
in the platform; an archive commit may move a change's files into the
archive unchanged and sync the specs as the archive tool writes them; any
other edit of a read-only path stays refused; no new toggles.

Evidence: the RESHER loop runs 0b5cf230 (194), a1edcd72 (197) and
b8ff3888 (230) end `red step readonly` on the archive commit: the archived
`contract/<file>.exs` and the synced `openspec/specs/reference-data/spec.md`.
`Gatehouse.Readonly` reads a rename as a deletion and an addition
(`packages/gatehouse/lib/gatehouse/base.ex:369`, `--no-renames`) and
refuses every read-only one for an agent
(`packages/gatehouse/lib/gatehouse/readonly.ex:61`).

## What Changes

- **`verification/FR-9155`: the `readonly` step passes what an archive wrote.**
  An exact-content move of `<changes>/C/X` to
  `<changes>/archive/<date>-C/X`, and spec files equal to what
  `Gatehouse.OpenSpec.Archive` writes archiving `C` over the base, pass;
  anything else stays a finding.
- `Gatehouse.Config.Section` gains the optional `readonly_written/3`;
  `Gatehouse.OpenSpec` answers it through `Gatehouse.OpenSpec.ArchiveMove`,
  which a product's own readonly step may call too.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9155` (added).

## Non-Goals

- An environment switch or a commit trailer that opens read-only paths.
- RESHER's own `readonly` step (`ResherGates.Readonly`): it adopts
  `Gatehouse.OpenSpec.ArchiveMove.written/3` after its pin raise.

## Metric

- Archive commits of the RESHER loop refused by `readonly`: 3 of the last 3
  (194, 197, 230); target 0.

## Impact

- `packages/gatehouse/lib/gatehouse/readonly.ex`, `packages/gatehouse/lib/gatehouse/config/section.ex`.
- `packages/gatehouse_openspec/lib/gatehouse/open_spec.ex`, `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_move.ex`.
- `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_move_test.exs`.
