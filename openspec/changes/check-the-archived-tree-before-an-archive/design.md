## Context

An archive moves a change's deltas into the living specs. Two checks of
`openspec.check` read only living specs: the scenario-link check
(`Gatehouse.OpenSpec.ScenarioLinks`, "has no test keyed by it") and the
obligation lock (`Gatehouse.OpenSpec.ObligationLock`, "a requirement with
no row"). Before an archive neither sees the change's scenarios; after it,
both judge them. `archive_ready` decides on the tree before the archive
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:25`).

## Evidence

- Commit 5691c4b1b (2026-11-17 03:14) archived
  admit-gate-waiters-in-arrival-order, admit-loop-turns-by-measured-load,
  archive-a-finished-change-from-the-loop and
  hold-the-steward-by-repository-name after `archive_ready` found no
  reason.
- The prepush of 966c698cd was red in `openspec.check`. Commit 7ae68a9fe
  (03:48) added `@tag scenario:` to the coding-loop/FR-269 and FR-270
  tests in `finish_archive_steps_test.exs`, `finish_arrived_test.exs` and
  `watch_finished_test.exs`, and the missing lock rows for coding-loop/FR-269,
  FR-270, FR-412, FR-413, FR-516, FR-517 and testing/FR-1277.
- Three archivers each carry the lock write as a second step:
  `packages/lagrange_loop/lib/lagrange/loop/finish.ex:74`,
  `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-reviewer/references/landing.md:21`
  and `ops/scripts/archive-ready.sh:373`.

## Goals / Non-Goals

**Goals:** `archive_ready` exits 0 only for a change whose archive leaves
both checks as clean as they are now; every archiver writes the lock.

**Non-Goals:** fixing the findings for the archiver, or the other checks
of `openspec.check`.

## Decisions

### D1. Simulate in a throwaway worktree

`archive_ready` adds a detached worktree of `HEAD` under the system's
temporary directory (as `mix gatehouse.handback` does), copies over it the
working tree's changed and untracked files under the OpenSpec root, runs
the shared archive there (D2), and runs `ScenarioLinks.findings/1` and
`ObligationLock.findings/1` on it and on the current tree. A finding of
the simulated tree whose rule, file and message the current tree lacks is
a reason: `after archive: <message>`. The worktree is removed in an
`after` block. Test files are read from the throwaway tree, which holds
them at `HEAD` plus the overlay, so an uncommitted test fix counts only
when it is under the OpenSpec root; a lane commits before it asks.

*Alternative:* model the archive in memory (merge deltas into specs).
Rejected: it re-implements `openspec archive`, and the defect class is
"what the real archive leaves".

### D2. One archive routine

`Gatehouse.OpenSpec.Archive.run(root, change)` runs `openspec archive
CHANGE --yes` and, when `lock:` is set, `ObligationLock.write/1`, and
returns `:ok` or `{:error, output}`. The mix task wraps it; `Finish.archive/3`
calls it in place of its two steps; the landing reference and the script
call the task. With the lock write inside the routine, a lock finding of
D1 means the archive itself left the lock inconsistent, which the write
cannot cause today; the check stays because it costs one read and covers
a later change to the write.

## Reuse

- `Lagrange.Loop.Finish.archive/3`
  (`packages/lagrange_loop/lib/lagrange/loop/finish.ex:63`): the archive
  plus lock write already exists here, inside the loop. Adopted as the
  body of D2, moved down to gatehouse_openspec so the lane tools and the
  script reach it; lagrange_loop already depends on gatehouse_openspec.
- `mix gatehouse.handback`'s throwaway worktree
  (`packages/gatehouse/lib/gatehouse/handback.ex:5`): adopted as the
  pattern for D1. Its slot logic is not reused: archive_ready needs no
  `_build`, only the two checks, which do not compile.
- `ops/scripts/archive-ready.sh`: a batch archiver with spec splicing for
  known cases; kept, and its lock line becomes the task call.

## Enforcement

`verification/FR-1073/S4` and `S5` are fixture changes whose archive would
leave an unlinked scenario or a lock gap; both are red on the base, which
exits 0. `verification/FR-1301/S1` asserts the lock rows appear after the
task. The reviewer landing reference is covered by its skill test naming
the one command.

## Risks / Trade-offs

- `archive_ready` gets slower by one worktree add and two checks (a few
  seconds on this repository; to be measured in task 1.2).
- A change whose archive needs a hand splice (the cases in
  `archive-ready.sh`) fails the simulation; the reason names the
  `openspec archive` refusal, which is the truth for that change.

## Open Questions

- Share the archive routine between all archivers (D2), or only add the
  checks to `archive_ready`. Pick: share it; the lock gap came from an
  archiver that skipped the second step.
