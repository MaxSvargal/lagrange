## 1. The archive step writes the row

- [x] 1.1 Write `verification/FR-1291/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_index_archive_test.exs` and `packages/lagrange_loop/test/lagrange/loop/finish_archive_index_test.exs` over fixture repositories; S1 is red on the base, whose commit lacks the row. Then call `ArchiveIndex.write/1` in `Finish.archive/2` before `git add -A`, add the command to step 1 of `lagrange-reviewer/references/landing.md` and to the `openspec-archive-change` skill by design D1 and D3. Verify S1 and S2, `finish_test.exs` and `archive_index_test.exs`. Oracle: a write placed after the commit leaves S1's commit without the row. {tokens: 35000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive.ex -- `Archive.run` no longer writes the index, so the archive commit is made without the row
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_archive_index_test.exs -- "verification/FR-1291/S1 the loop's archive commit holds the row"

## 2. The loop reads the directory

- [x] 2.1 Write `coding-loop/FR-464/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_archive_row_test.exs` over a fixture base with an index missing the row; S1 is red on the base, which reports `names no change`. Then make `ArchiveIndex.changes/1` return the union of the rows and the directories by design D2. Verify S1 and S2, `watch_test.exs` and `roadmap_test.exs`. Oracle: a reader that strips no date prefix fails S1. {tokens: 25000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_index.ex -- `changes/1` strips no date prefix from a directory name
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_archive_row_test.exs -- "coding-loop/FR-464/S1 a directory without a row satisfies the dependency"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate write-the-archive-index-where-a-change-is-archived --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
