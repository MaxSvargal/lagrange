## Context

Related changes, and what each leaves to this one:

- `mix gatehouse.lane.new` (`testing/FR-1109`) starts a lane: the branch
  `lane/NAME`, its worktree, cloned `deps/` and `_build/`, and the
  once-per-lock preparation. This change adds no start of its own.
- `keep-lanes-from-filling-the-disk` adds `Gatehouse.Disk` with the
  `handback` floor (`testing/FR-1057`) and `mix gatehouse.lanes.prune`
  with its held-and-clean test (`testing/FR-1060`). `mix gatehouse.lane.done` is the one-lane removal and the prune is the bulk form.
- `hand-back-a-lane-after-a-trial-merge` (`testing/FR-1034`) owns `mix
  gatehouse.handback` and the verdict record keyed by tree. The report
  reads that record and the hand-back writes the report.
- `give-each-loop-role-a-versioned-skill` (`coding-loop/FR-145` to
  `FR-147`) owns the lane protocol, the orchestrator's `lanes.md` and
  the hand-back fields in `lagrange-lane-protocol/references/handback.md`.
  This change edits their text and keeps their fields.

### Measurements

- Not measured: how often a lane ended without a hand-back. The
  orchestrator resumed several lanes for that reason on 2026-11-06; task
  3.2 counts it from the next run's lane reports, which name whether a
  final message held one.

## Decisions

### D1. The start is `mix gatehouse.lane.new`

`mix gatehouse.lane.new` (`testing/FR-1109`) already makes the branch
and a worktree ready to commit in, so the skills name it and this change
adds no start. Rejected: a second, idempotent start command (two ways to
start a lane, and the first one is in use).

### D2. The stop is `mix gatehouse.lane.done`, extended

`mix gatehouse.lane.done` (`coding-loop/FR-257`) already removes a lane
whose branch is an ancestor of the local `origin/main`. An empty lane
and a landed lane both pass that test, so the base test stays. This
change adds to `Gatehouse.OpenSpec.LaneDone.remove/3`: a path in place of
the name; the unclean paths of a kept worktree, from `git status
--porcelain`, named in the refusal; and exit 0 with "already removed"
when neither the worktree nor the branch exists. `git worktree remove`
stays without `--force`, so a race between the test and the removal ends
in git's refusal, never a loss (`coding-loop/FR-257/S3`). `git branch
-D` stays, because it runs only after the ancestor test passed (`-d`
checks against HEAD, not the base). Rejected: a separate `lane.stop`
(two commands for one removal).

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
lag the head. `LaneDone` lives in `gatehouse_openspec` too, beside `mix
gatehouse.lane.new`. Rejected: an optional call from
`gatehouse` into `gatehouse_openspec` when loaded (a dependency in the
wrong direction, hidden from `boundary`).

## Reuse record

- `Gatehouse.OpenSpec.LaneDone` and its ancestor test (`coding-loop/FR-257`), extended, for the stop.
- `Gatehouse.OpenSpec.TaskLedger`, `Gatehouse.OpenSpec.Ids`, the verdict
  record and `mix gatehouse.handback` for the report.
- `Gatehouse.Base` for the local base ref.
- Rejected: a shell script in the plugin (two platforms, no tests in the
  gate suite); `git worktree add -b` alone (does none of the other
  steps).

## Enforcement

- `coding-loop/FR-257`: tests in `gatehouse_openspec` over a fixture
  repository with a linked worktree and a `git` shim on `PATH`
  that records its argument lists, as the handback tests do.
- `coding-loop/FR-153`: the same fixture, reading the file under the
  worktree's git directory; S3 and S4 in `gatehouse`, beside the
  hand-back's tests.
- `coding-loop/FR-154`: a plugin text test in `gatehouse_openspec`, and
  the `prompt_names` step, which fails when a named mix task does not
  exist.

## Risks / Trade-offs

- [A lane removed by hand] a person who runs `git worktree remove`
  removes the report with it. The orchestrator reads the report before
  any `lane.done`, and the landing queue copies what it needs.
- [Base moved since start] `lane.done` judges against the current base,
  so a lane landed into an older base and then reset is refused. That is
  the safe direction.

## Migration Plan

The `lane.done` extension, then the report and
notes, then the hand-back's write, then the skill text. Lanes started by
hand keep working: `lane.done` and the report read any worktree on a
lane branch, wherever it is.

## Open Questions

None open. The proposal's Q1 and Q2 were decided by the orchestrator on
2026-11-06 as the proposal records them, and the tasks follow those
answers.
