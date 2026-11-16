## Context

See proposal.md, Why. `ArchiveIndex.render/1` builds the index from the archive's directories, `write/1` writes it, and `findings/1` compares the file with what `render/1` would write (`verification/FR-075`). `changes/1` is the reader the roadmap (`Roadmap.graph/2`) and `Status` use for archived names. `Finish.archive/2` is the loop's archive step, and `landing.md` is the orchestrator's, both commit the archive on the lane's branch.

## Goals / Non-Goals

Goals: no archive commit without its row; no idle loop for a row that is missing anyway. Non-Goals: see proposal.md.

## Decisions

### D1. Write the row inside the archive commit

`Finish.archive/2` calls `Gatehouse.OpenSpec.ArchiveIndex.write/1` after `openspec archive` succeeds and before `git add -A`, beside the lock write it already makes. The landing reference runs the mix task at the same point. *Alternative:* a post-merge hook that writes the index on the base. Rejected: the base would then change by a commit nobody reviewed, and a lane that rebases would conflict on a generated file.

### D2. The reader takes the union

`changes/1` returns the names in the file plus the names of the archive's directories. A directory in the archive is an archived change whether or not its row is written; the roadmap and the loop need the fact, and the row is a derived index of it. The check keeps reading the file against `render/1`, so a missing row is still a finding. *Alternative:* fail the tick loudly instead of reading the directory. Rejected by the user rule: the loop would stop work for a defect the platform can tolerate and repair.

### D3. Prove the product path first

Task 1.1 writes the scenario `verification/FR-1291/S2` first: a fixture tree shaped like a product (an index file with rows, a settings section for `openspec`, the check list a product runs) with one change archived by `openspec archive` and no index write. It asserts the process check exits non-zero with `CHANGE has no row` and the command. It is red on the base only if the product's gate misses the row; when it is already green, the scenario guards the claim of `verification/FR-075/S2` on a product-shaped tree and the product's miss is traced to when its check ran, which the hand-back names.

## Edge cases

- **A directory that is not a change** (no `.openspec.yaml`, no `proposal.md`): `render/1` writes a row for each directory today and `changes/1` takes the same set, so the two agree.
- **A dated name:** the date prefix is the first 11 characters `YYYY-MM-DD-`; the reader strips what `render/1` strips.
- **Concurrent archives on two lanes:** both write the full index; the later merge conflicts on `INDEX.tsv` as `land-a-batch-in-one-command`'s regenerate driver (`coding-loop/FR-358`) resolves, by rerunning the writer.

## Reuse record

- `ArchiveIndex.write/1`, `findings/1` and `render/1` unchanged; `mix gatehouse.openspec.archive_index --write` as the one writer; `archive-ready.sh` already calls it.

## Risks / Trade-offs

- [The union hides a missing row from the loop] -> the process check is blocking and names it; the hiding is of the idle, not of the finding.
