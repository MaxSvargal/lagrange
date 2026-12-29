## 1. One archive

- [x] 1.1 Write `verification/FR-1301/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_test.exs` on a fixture project with `lock:` set; red on the base, which has no task. Then move the archive and lock write of `Lagrange.Loop.Finish.archive/3` into `Gatehouse.OpenSpec.Archive.run/2` and add `mix gatehouse.openspec.archive` (design D2). Verify S1, S2 and the existing `finish_archive_steps_test.exs`. Oracle: a routine that skips the lock write leaves S1's row missing.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive.ex -- the lock write is skipped
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_test.exs -- "verification/FR-1301/S1 the lock follows the archive"
- [x] 1.2 After 1.1, make `Finish.archive/3`, `ops/scripts/archive-ready.sh` and the reviewer skill's `references/landing.md` call the shared archive. Verify the loop's finish tests and a skill test that the landing reference names `mix gatehouse.openspec.archive` and no separate lock write. Oracle: the old two-step text left in `landing.md` fails the skill test.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/references/landing.md -- a separate lock write is left after the archive
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/landing_archive_skill_test.exs -- "the landing archives with mix gatehouse.openspec.archive and no separate lock write"

## 2. Check the archived tree

- [x] 2.1 After 1.1, write `verification/FR-1073/S4` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/archive_ready_test.exs`; S4 red on the base, which exits 0. Then add the throwaway archive and the two checks of design D1 to `Gatehouse.OpenSpec.ArchiveReady.reasons/3`. Verify S1 to S5 and that `git status` of the fixture is unchanged after each. Oracle: comparing against an empty finding set instead of the current tree's fails S5; skipping the scenario-link check passes S4's change. Record the added time of one run on this repository in `docs/measurements/2026.md`.
  Verify: `archive_ready_test.exs` 11 passed (S1 to S5); the fixture tree is unchanged after each run.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex -- `reasons/3` never calls `after_archive/3` (`if false and reasons == []`)
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/archive_ready_test.exs -- "verification/FR-1073/S4 a scenario named only in a test title holds the archive"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `openspec validate check-the-archived-tree-before-an-archive --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
