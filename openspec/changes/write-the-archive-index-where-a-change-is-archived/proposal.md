## Why

The loop counts a dependency as satisfied only when its name is a row of `openspec/changes/archive/INDEX.tsv`: `Gatehouse.OpenSpec.ArchiveIndex.changes/1` reads the `change` column when the file exists and reads the archive's directories only when the file is missing. The archive steps that run in a lane do not write that row. `Lagrange.Loop.Finish.archive/2` runs `openspec archive` and rewrites the obligation lock, and `lagrange-reviewer/references/landing.md` step 1 does the same by hand; neither runs `mix gatehouse.openspec.archive_index --write`. Only `ops/scripts/archive-ready.sh` does.

MEASURED 2026-11-15 in a product repository: the archives of changes 09 and 177 had no INDEX row. Every change that depended on either was reported `names no change` by the watch, and the product's loop sat idle with approved, prioritized work waiting. The archive was real and its directory was there; only the row was missing.

`verification/FR-075/S2` already says the process check fails an archive without its row, and `ArchiveIndex.findings/1` reports `CHANGE has no row`. That finding came after the archive, on a later gate, and meanwhile the loop stopped. The platform let a missing bookkeeping row halt a person's work, which the user rule forbids: it can tolerate the row, and it can write it.

The reader that counts a dependency is `changes/1` at `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex:82`.

## What Changes

- **The archive step writes the row (`verification/FR-1291`).** `Lagrange.Loop.Finish.archive/2` and the landing reference's step 1 run `mix gatehouse.openspec.archive_index --write` before the archive commit, so the commit holds the archived directory, the INDEX row and, where set, the lock. The shipped `openspec-archive-change` skill names the command.
- **A missing row does not idle the loop (`coding-loop/FR-464`).** `ArchiveIndex.changes/1` returns the rows' names and the names of the archive's directories (less their date prefix), so a dependency archived without a row is satisfied. The check of `verification/FR-075/S2` still fails, so the row is still written.
- **The check is proven on a product's tree.** One test archives a fixture change with `openspec archive` in a product-shaped fixture, leaves the index alone and asserts the process check is red naming the change and the command. If it is green, the fault is found and fixed in this change, as `verification/FR-075/S2` already requires.

## Non-Goals

- Changing the index's columns or what `render/1` writes.
- Rewriting a product's missing rows. The command's `--write` already does, and the next archive step writes it.
- Making the lane's `openspec.check` less strict about a missing row.

## Metric

- Changes reported `names no change` for a dependency that has an archive directory: at least 2 on 2026-11-15 (changes 09 and 177 of one product); target 0, falsified by one occurrence after this lands (`coding-loop/FR-464/S1`).
- Archive commits without their INDEX row: counted by the check over the archive's history; target 0 after this lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1291`.
- `coding-loop`: adds `coding-loop/FR-464`.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Finish.archive/2`.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.ArchiveIndex.changes/1`, the `lagrange-reviewer` landing reference and the `openspec-archive-change` skill text.
- Products: none to change; they get the row on the next archive.

