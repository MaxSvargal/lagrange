## Why

The `readonly` step replays every archive a tree holds to prove that the
archive, and nobody else, wrote the living specs (`verification/FR-9155`,
`FR-9202`). A batch of 55 archives took 243 s on the Mac at load 40, and
two precommits at load 68 were stopped by the step's silence limit of 900 s.

Two costs grow with the batch: two to three git processes for each moved
file, and an archive index and an obligation lock written after each
replayed archive although only the last ones are compared.

## What Changes

- The blobs of the moved files are read by one `git ls-tree` and one
  `git hash-object` for each 500 paths.
- The index and the lock are written once, after the last replayed archive.

`MEASURED 2026-12-29`: the same 55 archives (759 paths) take 128 s at load
52, and the same 759 paths pass.

## Non-Goals

- A change to what the step accepts: `verification/FR-9155` and `FR-9202`
  keep their text and tests.
- A higher silence limit.

## Impact

- `packages/gatehouse_openspec`: `ArchiveMove` and `Archive.run/3`, with a
  new public `Archive.records/1`.
