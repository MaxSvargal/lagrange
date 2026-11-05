## ADDED Requirements

### Requirement: `coding-loop/FR-150` - one command starts a lane, and running it again finishes what is missing

`mix gatehouse.lane.start CHANGE [--lane N] [--ids CAPABILITY:COUNT ...]`
SHALL bring lane N (default 1) of CHANGE to ready, in this order, doing
each step only when its result is missing and printing each step with
`done` or `already`: check the `handback` disk floor of
`testing/FR-1057` and on failure exit 75 having changed nothing; create
the branch `loop/CHANGE/lane-N` from the local base ref; add its worktree
at `<root>/CHANGE-lane-N`, where root is `lanes: [root:]` in the gate
configuration or else the main checkout's directory name with `-wt`
beside it; bring the worktree's `deps/` and `_build/` from the main
checkout by the preparation of `testing/FR-1028`, cloning copy-on-write
where the file system allows; link `openspec/schemas` and install the
git hooks; reserve COUNT requirement ids of each named capability for the
branch by `verification/FR-1105`. It SHALL end by printing the worktree's
absolute path, the branch, the base and its sha, the reserved ids and the
command `mix gatehouse.brief --change CHANGE`, and with `--json` the same
as one JSON object. It SHALL refuse, exit 1 and change nothing when
CHANGE is not an open change, when the branch is checked out in another
worktree than the lane's path, or when the lane's path holds a worktree
on another branch, naming the path and the branch. A rerun SHALL print the
ids the branch already holds and reserve no more for a capability that
holds COUNT.

#### Scenario: a fresh lane {#coding-loop/FR-150/S1}
- **GIVEN** a fixture repository with an open change C, a main checkout with `deps/` and `_build/`, and enough free disk
- **WHEN** `mix gatehouse.lane.start C --ids coding-loop:2` runs from the main checkout
- **THEN** it exits 0, the branch `loop/C/lane-1` exists at the base's head, its worktree holds `deps/`, `_build/` and an `openspec/schemas` link, `core.hooksPath` resolves inside it, two ids are reserved for the branch, and the output names the path, branch, base, ids and brief command

#### Scenario: a second run changes nothing {#coding-loop/FR-150/S2}
- **GIVEN** the lane of S1 and a `git` and `cp` on the path that record their calls
- **WHEN** the command of S1 runs again
- **THEN** it exits 0, every step prints `already`, no `git worktree add`, `git branch` or `cp` call was recorded, and the reservation file lists the same two ids once

#### Scenario: a start cut short is finished {#coding-loop/FR-150/S3}
- **GIVEN** a lane whose branch and worktree exist and whose `deps/` is missing
- **WHEN** `mix gatehouse.lane.start C` runs
- **THEN** the branch and worktree steps print `already`, the deps step prints `done`, and the worktree holds `deps/`

#### Scenario: no room {#coding-loop/FR-150/S4}
- **GIVEN** a free-disk reading under the `handback` floor
- **WHEN** `mix gatehouse.lane.start C` runs
- **THEN** it exits 75 with the `environment:` line, and no branch, worktree or reservation exists for the lane

#### Scenario: the branch is elsewhere {#coding-loop/FR-150/S5}
- **GIVEN** the branch `loop/C/lane-1` checked out in a worktree at another path
- **WHEN** `mix gatehouse.lane.start C` runs
- **THEN** it exits 1 naming that path and the branch, and `git worktree list` is unchanged

#### Scenario: a second lane of one change {#coding-loop/FR-150/S6}
- **GIVEN** the lane of S1
- **WHEN** `mix gatehouse.lane.start C --lane 2 --ids coding-loop:1` runs
- **THEN** the branch `loop/C/lane-2` and its worktree exist beside lane 1, and its reserved id differs from both of lane 1's

### Requirement: `coding-loop/FR-151` - stopping a lane never removes work the base lacks

`mix gatehouse.lane.stop CHANGE [--lane N]`, or `mix gatehouse.lane.stop
PATH`, SHALL remove the lane's worktree with `git worktree remove` and
then its branch with `git branch -d` when the worktree is clean, by the
test of `testing/FR-1060`, and either the base holds the lane's work by
that requirement's test or the branch has no commit the base lacks. It
SHALL never pass `--force` to `git worktree remove` nor `-D` to `git
branch`. Otherwise it SHALL exit 1, remove nothing, and name each commit
the base lacks (sha and subject) and each unclean path. When neither the
worktree nor the branch exists it SHALL exit 0 printing that the lane is
already stopped. When `mix gatehouse.admit` is loaded it SHALL release the
lane's lease (`coding-loop/FR-148`) after a removal.

#### Scenario: a landed lane {#coding-loop/FR-151/S1}
- **GIVEN** a lane whose branch was merged into the base with a merge commit, and whose worktree holds only ignored files besides its tracked ones
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and the worktree directory and the branch are gone

#### Scenario: unmerged commits {#coding-loop/FR-151/S2}
- **GIVEN** a clean lane with one commit `a1b2c3d Add the reader` the base lacks
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 1 naming `a1b2c3d` and `Add the reader`, and the worktree, its files and the branch remain

#### Scenario: uncommitted work {#coding-loop/FR-151/S3}
- **GIVEN** a landed lane whose worktree holds an untracked, not ignored `lib/new.ex`
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 1 naming `lib/new.ex`, and the file remains

#### Scenario: an empty lane {#coding-loop/FR-151/S4}
- **GIVEN** a clean lane started from the base with no commit of its own, and the base moved ahead since
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and the worktree and branch are gone

#### Scenario: never forced {#coding-loop/FR-151/S5}
- **GIVEN** a landed lane that becomes dirty after the command read it, and a `git` that records its argument lists
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** no recorded call holds `--force` or `-D`, the dirty file remains, and the command exits 1 naming the worktree git refused

#### Scenario: already stopped {#coding-loop/FR-151/S6}
- **GIVEN** no worktree and no branch for lane 1 of C
- **WHEN** `mix gatehouse.lane.stop C` runs
- **THEN** it exits 0 and prints that the lane is already stopped

### Requirement: `coding-loop/FR-152` - a lane's hand-back is a file its state writes, so a refused call loses nothing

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

#### Scenario: a lane that ended without a message {#coding-loop/FR-152/S1}
- **GIVEN** a lane with two commits, task 1.1 ticked with its `Fault-injection:` and `Caught-by:` lines, task 1.2 ticked without them, no hand-back run, and no notes
- **WHEN** `mix gatehouse.lane.report PATH --json` runs from the main checkout
- **THEN** the head equals `git -C PATH rev-parse HEAD`, both commits are listed, 1.1 is complete, 1.2 names both missing lines, the verdicts are `none`, and the notes are empty

#### Scenario: notes survive a refused call {#coding-loop/FR-152/S2}
- **GIVEN** a lane in which `mix gatehouse.lane.note question "Pin the count per machine? Recommended: yes"` and `mix gatehouse.lane.note decision "slots from totals (design D2)"` ran, and no later command ran
- **WHEN** `mix gatehouse.lane.report PATH` runs
- **THEN** it prints both notes with their kinds and times, in that order

#### Scenario: the hand-back writes it {#coding-loop/FR-152/S3}
- **GIVEN** a lane whose trial merge fails one whole-tree check
- **WHEN** `mix gatehouse.handback` runs in it
- **THEN** it exits non-zero and the report file holds the head, the hand-back verdict `failed` and the check's first finding

#### Scenario: outside git {#coding-loop/FR-152/S4}
- **GIVEN** a committed, clean lane with notes and a written report
- **WHEN** `git status --porcelain` runs in it, and then `mix gatehouse.handback`
- **THEN** the status is empty, and the hand-back does not refuse for uncommitted work

#### Scenario: ids and uncommitted work {#coding-loop/FR-152/S5}
- **GIVEN** a lane whose commits add `coding-loop/FR-900` with scenarios S1 and S2, and a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.lane.report PATH --json` runs
- **THEN** the ids list `coding-loop/FR-900`, `S1` and `S2`, and the modified paths list `lib/a.ex`

### Requirement: `coding-loop/FR-153` - the orchestrator reads a lane's report and never resumes a lane only to get one

The orchestrator skill's lane reference SHALL direct the orchestrator to
start each lane with `mix gatehouse.lane.start`, to read `mix
gatehouse.lane.report PATH` when a lane's agent ends, whether its final
message holds a hand-back or not, to resume a lane only to send it
findings or a task, never to ask for its report, and to remove a lane
with `mix gatehouse.lane.stop` and never with `git worktree remove`
directly. The lane protocol skill SHALL direct a lane to run `mix
gatehouse.lane.note` for each decision, question, base finding and
blocker at the moment it arises, and SHALL say that the final message's
hand-back is a summary of the report, not its only copy.

#### Scenario: the orchestrator's lane reference {#coding-loop/FR-153/S1}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md` and `lagrange-reviewer/references/landing.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.start`, `mix gatehouse.lane.report` and `mix gatehouse.lane.stop`, say a lane is not resumed to obtain a report, and hold no `git worktree add` or `git worktree remove` line

#### Scenario: the lane protocol {#coding-loop/FR-153/S2}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `references/handback.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.note` with its four kinds, and the file stays under 200 lines with no Cyrillic
