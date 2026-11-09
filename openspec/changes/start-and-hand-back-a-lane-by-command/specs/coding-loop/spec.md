## ADDED Requirements

### Requirement: `coding-loop/FR-152` - stopping a lane never removes work the base lacks

`mix gatehouse.lane.stop NAME`, for the lane `mix gatehouse.lane.new
NAME` made, or `mix gatehouse.lane.stop PATH`, SHALL remove the lane's
worktree with `git worktree remove` and then its branch with `git branch -d` when the worktree is clean, by the
test of `testing/FR-1060`, and either the base holds the lane's work by
that requirement's test or the branch has no commit the base lacks. It
SHALL never pass `--force` to `git worktree remove` nor `-D` to `git
branch`. Otherwise it SHALL exit 1, remove nothing, and name each commit
the base lacks (sha and subject) and each unclean path. When neither the
worktree nor the branch exists it SHALL exit 0 printing that the lane is
already stopped.

#### Scenario: a landed lane {#coding-loop/FR-152/S1}
- **GIVEN** a lane whose branch was merged into the base with a merge commit, and whose worktree holds only ignored files besides its tracked ones
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and the worktree directory and the branch are gone

#### Scenario: unmerged commits {#coding-loop/FR-152/S2}
- **GIVEN** a clean lane with one commit `a1b2c3d Add the reader` the base lacks
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 1 naming `a1b2c3d` and `Add the reader`, and the worktree, its files and the branch remain

#### Scenario: uncommitted work {#coding-loop/FR-152/S3}
- **GIVEN** a landed lane whose worktree holds an untracked, not ignored `lib/new.ex`
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 1 naming `lib/new.ex`, and the file remains

#### Scenario: an empty lane {#coding-loop/FR-152/S4}
- **GIVEN** a clean lane started from the base with no commit of its own, and the base moved ahead since
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and the worktree and branch are gone

#### Scenario: never forced {#coding-loop/FR-152/S5}
- **GIVEN** a landed lane that becomes dirty after the command read it, and a `git` that records its argument lists
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** no recorded call holds `--force` or `-D`, the dirty file remains, and the command exits 1 naming the worktree git refused

#### Scenario: already stopped {#coding-loop/FR-152/S6}
- **GIVEN** no worktree and no branch for the lane C
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and prints that the lane is already stopped

### Requirement: `coding-loop/FR-153` - a lane's hand-back is a file its state writes, so a refused call loses nothing

Each lane SHALL have a report file `lagrange/handback.json` under its
worktree's own git directory (`git rev-parse --git-dir`), which no commit
holds and `git status` never lists. `mix gatehouse.lane.report [PATH]
[--json]` SHALL write that file and print it, computed from the lane's
state alone, needing nothing from the agent: the change and lane, the
branch, the head sha, the base ref and its sha, the commits over the base
(sha and subject), each modified and untracked path, each task of the
change ticked between the merge-base and the head with its verify step
and its `Fault-injection:` and `Caught-by:` lines, naming those missing
on a task that changed behaviour, the requirement and scenario ids the
lane's diff adds, the verdicts the verdict record (`testing/FR-1034`)
holds for the head's tree with each gate's status and first finding, or
`none`, and the notes. `mix gatehouse.lane.note KIND TEXT`, KIND one of
`decision`, `question`, `base-finding` or `blocker`, SHALL append a note
with its kind, text and time to the file, at once, from inside the lane
or with `--lane PATH`. `mix gatehouse.handback` SHALL write the report's
git, verdict and note fields on every exit, its own verdict included, and
keep the task and id fields with the head they were computed at.

#### Scenario: a lane that ended without a message {#coding-loop/FR-153/S1}
- **GIVEN** a lane with two commits, task 1.1 ticked with its `Fault-injection:` and `Caught-by:` lines, task 1.2 ticked without them, no hand-back run, and no notes
- **WHEN** `mix gatehouse.lane.report PATH --json` runs from the main checkout
- **THEN** the head equals `git -C PATH rev-parse HEAD`, both commits are listed, 1.1 is complete, 1.2 names both missing lines, the verdicts are `none`, and the notes are empty

#### Scenario: notes survive a refused call {#coding-loop/FR-153/S2}
- **GIVEN** a lane in which `mix gatehouse.lane.note question "Pin the count per machine? Recommended: yes"` and `mix gatehouse.lane.note decision "slots from totals (design D2)"` ran, and no later command ran
- **WHEN** `mix gatehouse.lane.report PATH` runs
- **THEN** it prints both notes with their kinds and times, in that order

#### Scenario: the hand-back writes it {#coding-loop/FR-153/S3}
- **GIVEN** a lane whose trial merge fails one whole-tree check
- **WHEN** `mix gatehouse.handback` runs in it
- **THEN** it exits non-zero and the report file holds the head, the hand-back verdict `failed` and the check's first finding

#### Scenario: outside git {#coding-loop/FR-153/S4}
- **GIVEN** a committed, clean lane with notes and a written report
- **WHEN** `git status --porcelain` runs in it, and then `mix gatehouse.handback`
- **THEN** the status is empty, and the hand-back does not refuse for uncommitted work

#### Scenario: ids and uncommitted work {#coding-loop/FR-153/S5}
- **GIVEN** a lane whose commits add `widgets/FR-7` with scenarios S1 and S2, and a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.lane.report PATH --json` runs
- **THEN** the ids list `widgets/FR-7`, `S1` and `S2`, and the modified paths list `lib/a.ex`

### Requirement: `coding-loop/FR-154` - the orchestrator reads a lane's report and never resumes a lane only to get one

The orchestrator skill's lane reference SHALL direct the orchestrator to
start each lane with `mix gatehouse.lane.new`, to read `mix
gatehouse.lane.report PATH` when a lane's agent ends, whether its final
message holds a hand-back or not, to resume a lane only to send it
findings or a task, never to ask for its report, and to remove a lane
with `mix gatehouse.lane.stop` and never with `git worktree remove`
directly. The lane protocol skill SHALL direct a lane to run `mix
gatehouse.lane.note` for each decision, question, base finding and
blocker at the moment it arises, and SHALL say that the final message's
hand-back is a summary of the report, not its only copy.

#### Scenario: the orchestrator's lane reference {#coding-loop/FR-154/S1}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md` and `lagrange-reviewer/references/landing.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.new`, `mix gatehouse.lane.report` and `mix gatehouse.lane.stop`, say a lane is not resumed to obtain a report, and hold no `git worktree add` or `git worktree remove` line

#### Scenario: the lane protocol {#coding-loop/FR-154/S2}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `references/handback.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.note` with its four kinds, and the file stays under 200 lines with no Cyrillic
