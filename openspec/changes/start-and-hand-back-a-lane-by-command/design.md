## Context

Related changes, and what each leaves to this one:

- `prepare-a-worktree-once-per-lock` (`testing/FR-1028`) brings a linked
  worktree's `deps/` and `_build/` up from the lock, cloning from the
  main checkout. The start calls it; it does not copy by itself.
- `keep-lanes-from-filling-the-disk` adds `Gatehouse.Disk` with the
  `handback` floor (`testing/FR-1057`) and `mix gatehouse.lanes.prune`
  with its held-and-clean test (`testing/FR-1060`). The start checks the
  floor; the stop is the one-lane form of the prune and calls the same
  test, so the two cannot disagree on what is safe to remove.
- `reserve-requirement-ids-for-each-lane` (`verification/FR-1105`) makes
  `id_next` reserve ids for the asking branch. The start reserves through
  it.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) owns `mix
  gatehouse.handback` and the verdict record keyed by tree. The report
  reads that record and the hand-back writes the report.
- `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-145` to
  `FR-147`) owns the lane protocol, the orchestrator's `lanes.md` and
  the hand-back fields in `lagrange-lane-protocol/references/handback.md`.
  This change edits their text and keeps their fields.
- `share-the-machine-between-heavy-runs-and-agents` (`coding-loop/FR-149`)
  owns the agent leases; the stop releases one when that code is loaded.

### Measurements

- Not measured: how often a lane ended without a hand-back. The
  orchestrator resumed several lanes for that reason on 2026-11-06; task
  4.2 counts it from the next run's lane reports, which name whether a
  final message held one.

## Decisions

### D1. The start is a list of checked steps

`Gatehouse.OpenSpec.Lane.start/2` runs a fixed list of steps. Each step is a pair
of functions, `done?/1` over the lane's state and `run/1`, and the start
calls `run/1` only when `done?/1` is false, printing `already` or `done`.
A step that fails stops the list and exits non-zero naming it; the steps
before it stay done, so the next run resumes there. The disk check runs
first and changes nothing, so a lane without room never half-exists. The
id step's `done?/1` reads the reservation file for the branch, so a
rerun reserves nothing new. Rejected: a state file recording finished
steps (it goes stale when a person removes a worktree by hand; reading
the real state cannot).

### D2. The stop calls the prune's test and only safe git verbs

`Gatehouse.OpenSpec.Lane.stop/2` resolves the lane's path and branch from the
change and lane number or from the path, runs the held-and-clean test of
`testing/FR-1060` for that one worktree, and on success runs `git
worktree remove PATH` and `git branch -d BRANCH`. Both refuse by
themselves when the tree is dirty or the branch unmerged, so a race
between the test and the removal ends in a refusal, never a loss
(`coding-loop/FR-152/S5`). An empty lane, whose branch head is an
ancestor of the base, passes `-d` by git's own rule.

### D3. The report lives in the worktree's private git directory

`git rev-parse --git-dir` in a linked worktree is
`<common>/worktrees/<name>`, private to that worktree, never listed by
`git status`, and removed by `git worktree remove`. The report is
`lagrange/handback.json` there. Notes are appended by reading the file,
adding one entry and replacing it through a temporary file and `rename`,
so a note written while the hand-back writes is not lost to a torn
write. The derived fields are recomputed on every write, the notes are
kept. Rejected: a tracked file (would need a commit, and a refused call
might be the commit); a file under the lanes root (survives the worktree
and must then be pruned too).

### D4. Two packages, one file

`gatehouse_openspec` depends on `gatehouse`, not the reverse, and `mix
gatehouse.handback` lives in `gatehouse`. So the report is split by what
each package can read. `Gatehouse.LaneReport` in `gatehouse` owns the
file's place, the write by `rename`, the notes, and the fields git and
the verdict record give (head, base, commits, paths, verdicts); the
hand-back and `mix gatehouse.lane.note` write through it.
`Gatehouse.OpenSpec.Lane.report/1` in `gatehouse_openspec` calls it and
adds the task fields from `Gatehouse.OpenSpec.TaskLedger` and the id
fields from `Gatehouse.OpenSpec.Ids` over the diff between the merge-base
and the head, each stamped with the head it was computed at. A hand-back
write keeps those two fields as they are, so a reader can see when they
lag the head. The start and stop live in `gatehouse_openspec` too, since
the start links schemas and reserves ids. Rejected: an optional call from
`gatehouse` into `gatehouse_openspec` when loaded (a dependency in the
wrong direction, hidden from `boundary`).

## Reuse record

- `Gatehouse.Disk.check/2` (`testing/FR-1057`), the worktree preparation
  of `testing/FR-1028`, `Gatehouse.Githooks.install/1`,
  `Gatehouse.OpenSpec.Schemas.link/1` and the reservation behind `mix
  gatehouse.openspec.id_next` (`verification/FR-1105`) for the start.
- The held-and-clean test of `testing/FR-1060` for the stop.
- `Gatehouse.OpenSpec.TaskLedger`, `Gatehouse.OpenSpec.Ids`, the verdict
  record and `mix gatehouse.handback` for the report.
- `Gatehouse.Base` for the local base ref.
- Rejected: a shell script in the plugin (two platforms, no tests in the
  gate suite); `git worktree add -b` alone (does none of the other
  steps).

## Enforcement

- `coding-loop/FR-151` and `FR-152`: tests in `gatehouse_openspec` over a fixture
  repository with a linked worktree and a `git` and `cp` shim on `PATH`
  that record their argument lists, as the handback tests do.
- `coding-loop/FR-153`: the same fixture, reading the file under the
  worktree's git directory; S3 and S4 in `gatehouse`, beside the
  hand-back's tests.
- `coding-loop/FR-154`: a plugin text test in `gatehouse_openspec`, and
  the `prompt_names` step, which fails when a named mix task does not
  exist.

## Risks / Trade-offs

- [A lane removed by hand] a person who runs `git worktree remove`
  removes the report with it. The orchestrator reads the report before
  any stop, and the landing queue copies what it needs.
- [Base moved since start] `lane.stop` judges against the current base,
  so a lane landed into an older base and then reset is refused. That is
  the safe direction.
- [Two orchestrators start the same lane] the second sees the branch
  checked out at the lane's path and prints `already`; if a different
  root was configured, it refuses with the other path (`S5`).

## Migration Plan

The start with the steps that exist, then the stop, then the report and
notes, then the hand-back's write, then the skill text. Lanes started by
hand keep working: the stop and the report read any worktree on a
`loop/CHANGE/lane-N` branch, wherever it is.

## Open Questions

None open. The proposal's Q1 to Q3 were decided by the orchestrator on
2026-11-06 as the proposal records them, and the tasks follow those
answers.
