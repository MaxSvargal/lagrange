## ADDED Requirements

### Requirement: `testing/FR-1057` - a run that cannot finish for lack of disk refuses up front

`Gatehouse.Budget` SHALL read the free bytes of the volume that holds the
checkout's `_build` and of the volume that holds the system temp
directory, and take the lower. Before `mix precommit` or `mix prepush`
runs its first step, the gate runner SHALL compare that figure with the
floor of the run's kind. Below the floor the run SHALL start no step,
print one line that begins `environment:` and names the free bytes, the
floor, the volume and `mix gatehouse.lanes.prune --dry-run`, and exit
with status 75; it SHALL write no pass row to a ledger, no catch row and
no verdict. The floor SHALL be `GATEHOUSE_DISK_FLOOR` (MB) when set, else
`budget: [disk_floor_mb: ...]` in `.gatehouse.exs`, else the default of
the run's kind: 1 GiB for `precommit`, 8 GiB for `prepush` and 2 GiB for
`handback`. A gate run that cannot read the free bytes SHALL go on and
print once that it did not check. `Gatehouse.Budget.plan/2` SHALL add a
disk bound, the free bytes above the floor over the bytes one lane's
build takes, so that a run with room for two lanes runs two. `mix
gatehouse.disk [KIND]` SHALL print the same line, or `disk: ok` with the
free bytes and the floor, and exit 75 or 0.

#### Scenario: below the floor {#testing/FR-1057/S1}
- **GIVEN** a prepush floor of 8 GiB, a reading of 121 MiB free, and a gate with a first step that writes a marker file
- **WHEN** `mix prepush` runs
- **THEN** it exits 75, its output holds `environment:`, `121 MiB`, `8 GiB` and `mix gatehouse.lanes.prune --dry-run`, the marker file does not exist, and `_build/prepush.passed` and the catch ledger hold no new row

#### Scenario: above the floor {#testing/FR-1057/S2}
- **GIVEN** the gate of S1 and a reading of 40 GiB free
- **WHEN** `mix prepush` runs
- **THEN** the marker file exists and the exit status is the steps' own

#### Scenario: the floor is set by the person {#testing/FR-1057/S3}
- **GIVEN** a reading of 3 GiB free, `budget: [disk_floor_mb: 12288]` in the gate configuration, and `GATEHOUSE_DISK_FLOOR=1024` in the environment
- **WHEN** `mix prepush` runs
- **THEN** it runs its steps (the environment's 1 GiB wins over the configuration's 12 GiB), and with the variable unset it exits 75 naming 12 GiB

#### Scenario: free space that cannot be read {#testing/FR-1057/S4}
- **GIVEN** a reader of free space that fails
- **WHEN** `mix prepush` runs
- **THEN** it runs its steps and prints once that the disk was not checked

#### Scenario: the disk bounds the lanes {#testing/FR-1057/S5}
- **GIVEN** inputs with 10 GiB free, a floor of 8 GiB, a lane build of 1 GiB, and memory and CPU for eight lanes
- **WHEN** `Gatehouse.Budget.plan/2` runs
- **THEN** `units` is 2 and the reason names the disk bound

#### Scenario: the command for an orchestrator {#testing/FR-1057/S6}
- **GIVEN** a reading of 3 GiB free
- **WHEN** `mix gatehouse.disk handback` runs, and then `mix gatehouse.disk prepush`
- **THEN** the first prints `disk: ok` and exits 0, and the second prints the `environment:` line and exits 75

### Requirement: `testing/FR-1058` - a hand-back that meets the environment records nothing

`mix gatehouse.handback` SHALL check the `handback` floor of
`testing/FR-1057` before it creates the throwaway worktree, and below it
SHALL end with the environment line and status 75 and write nothing under
the tree's hash in the verdict record. A step of its trial merge that
`testing/FR-1059` classifies as an environment failure SHALL end it the
same way. The throwaway worktree SHALL be removed on every exit, the
environment ends included. A later hand-back of the same tree SHALL run
in full and record its own verdict.

#### Scenario: no room to start {#testing/FR-1058/S1}
- **GIVEN** a lane worktree with committed work and a reading below the `handback` floor
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 75, `git worktree list` is as before, and the verdict record holds nothing for the merged tree

#### Scenario: the disk fills mid-run {#testing/FR-1058/S2}
- **GIVEN** a lane whose trial merge reads enough room at the start, a whole-tree check that prints `no space left on device`, and a reading below the floor afterwards
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 75, names the check and the kind `disk`, the throwaway worktree is gone, and the verdict record holds nothing for the merged tree

#### Scenario: a rerun after space is freed {#testing/FR-1058/S3}
- **GIVEN** the lane of S2 and a reading above the floor
- **WHEN** `mix gatehouse.handback` runs again
- **THEN** it runs every check and records `ok` under the merged tree's hash

### Requirement: `testing/FR-1059` - a gate step's environment failure is not a code failure

A step whose output holds a signature of a full disk (`no space left on
device`, `ENOSPC`, `:enospc`, `EDQUOT`), a read-only file system
(`Read-only file system`, `:erofs`) or an unreachable Docker daemon
(`Cannot connect to the Docker daemon`, `error during connect`,
`docker: command not found`) SHALL end `environment`, not `failed`, only
when a probe confirms the cause when the step ends: free bytes under the
floor of the run's kind or a failed write probe in `_build` and the temp
directory for the first two, a failing `docker info` for the third. The
gate's table SHALL print the step as `ENVIRONMENT` with its kind and the
fix for that kind, the run SHALL print the findings of the steps that
failed on code as well, and a run with any `environment` step SHALL exit
75, write no verdict, and add no catch row and no `Gatehouse.Memory` row
for that step. A signature the probe does not confirm SHALL leave the
step `failed`. `--json` SHALL print `"status":"environment"` and `"kind"`
for the step. A caller that reads the gate's status or `--json` SHALL
treat 75 or an `environment` step as not a finding of the code:
`Lagrange.Loop.Gate.check/4` SHALL return it with no findings, the
runner SHALL NOT send it to the coder, count it as a repair or a
restart, and SHALL end the task's run `waiting` with an event naming the
kind.

#### Scenario: a full disk {#testing/FR-1059/S1}
- **GIVEN** a step whose output ends `** (File.Error) could not write ...: no space left on device`, and a reading of 90 MiB free
- **WHEN** `mix gatehouse.run prepush` runs
- **THEN** the table row reads `ENVIRONMENT` and `disk` with the fix `mix gatehouse.lanes.prune`, the exit status is 75, and no pass row, catch row or memory row exists for the step

#### Scenario: a read-only file system {#testing/FR-1059/S2}
- **GIVEN** a step whose output holds `Read-only file system`, and a `_build` directory the write probe cannot write
- **WHEN** the gate runs
- **THEN** the row reads `ENVIRONMENT` and `read-only`, and the exit status is 75

#### Scenario: Docker down {#testing/FR-1059/S3}
- **GIVEN** a step whose output holds `Cannot connect to the Docker daemon`, and a `docker` on the path whose `info` fails
- **WHEN** the gate runs
- **THEN** the row reads `ENVIRONMENT` and `docker` with the fix to start Docker, and the exit status is 75

#### Scenario: a test that only mentions the signature {#testing/FR-1059/S4}
- **GIVEN** a failing test whose assertion message holds `no space left on device`, and a reading of 40 GiB free with a writable `_build`
- **WHEN** the gate runs
- **THEN** the step is `FAILED`, the exit status is 1, and the catch ledger holds its row

#### Scenario: code and environment together {#testing/FR-1059/S5}
- **GIVEN** one step that fails `format` on `lib/a.ex` and one that ends `environment` for `disk`
- **WHEN** the gate runs with `--json`
- **THEN** the exit status is 75, the lines name `lib/a.ex` under `failed` and the other step under `environment` with its kind, and no verdict is recorded

#### Scenario: the loop is not told to repair the disk {#testing/FR-1059/S6}
- **GIVEN** a run's check script that prints an `environment` step and exits 75
- **WHEN** the loop runs the check
- **THEN** the check carries the kind and no finding, the coder gets no repair prompt, the repair and restart counts stay 0, and the task's run ends `waiting` with an event naming `disk`

### Requirement: `testing/FR-1060` - `mix gatehouse.lanes.prune` removes only finished lane worktrees

`mix gatehouse.lanes.prune` SHALL list the linked worktrees of the
repository and remove, with `git worktree remove` and never `--force`,
each whose work the base holds and that is clean. A worktree's work is
held when its head is an ancestor of the base ref (the remote-tracking
ref of the base branch when one exists, else the local branch) and not a commit on the
base's own first-parent line, or when every commit it adds over the base
is patch-equivalent to one the base holds (`git cherry`). A worktree is
clean when it has no modified or untracked file git does not ignore; its
ignored `_build` and `deps` do not make it unclean. The command SHALL
keep, and print the reason for, a worktree that is the main checkout, the
current directory's, locked, on a branch the base does not hold, at the
base's own line with no work of its own, or unclean, except as the next sentences say. A worktree whose lane ended is also finished: it is clean, its head is on a branch of a remote (the base's or another), no process has it as its working directory and no `claude -p` process names its lane; the end of a lane is read from the process table, never from a report line. The command SHALL keep every other worktree and print the reason (`dirty`, `unpushed`, `in use`, `lane live`). After removing a
worktree it SHALL delete the lane's branch with `git branch -d` only.
`--dry-run` SHALL print what would go and remove nothing. The command
SHALL print the free bytes before and after, and SHALL exit 0 when git
refuses a removal, naming the worktree.

#### Scenario: a landed, clean lane {#testing/FR-1060/S1}
- **GIVEN** a lane branch merged into the base with a merge commit, whose worktree has an ignored `_build` and no other file
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the worktree directory and its branch are gone, and the output names the path and the bytes freed

#### Scenario: uncommitted work {#testing/FR-1060/S2}
- **GIVEN** a landed lane whose worktree holds a modified tracked file and another whose worktree holds an untracked file that is not ignored
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** both worktrees and their files remain, and the output names each with `unclean` and its paths

#### Scenario: work the base does not hold {#testing/FR-1060/S3}
- **GIVEN** a lane with one commit the base lacks, clean
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the worktree remains, with the reason `not on the base`

#### Scenario: a lane just cut {#testing/FR-1060/S4}
- **GIVEN** a lane branch cut from the base's current head, with no commit of its own, and the base then moved ahead
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the worktree remains, with the reason `no work of its own yet`

#### Scenario: a dry run {#testing/FR-1060/S5}
- **GIVEN** the landed lane of S1
- **WHEN** `mix gatehouse.lanes.prune --dry-run` runs
- **THEN** it prints the path it would remove and the bytes it would free, and the worktree, its branch and its files remain

#### Scenario: never the person's own checkouts {#testing/FR-1060/S6}
- **GIVEN** a landed clean lane that is the current directory, another that is locked, and the main checkout
- **WHEN** `mix gatehouse.lanes.prune` runs from the first
- **THEN** all three remain, each with its reason

#### Scenario: local base is stale {#testing/FR-1060/S8}
- **GIVEN** a lane merged into `origin/main` but not into local `main`, a lane with an untracked file, and a lane with a commit neither holds
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the merged lane is removed, the other two remain with `unclean` and `not on the base`

#### Scenario: a worktree git will not remove {#testing/FR-1060/S7}
- **GIVEN** a landed lane whose worktree becomes dirty after the command listed it, and a `git` that records its argument lists
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** no `git` call holds `--force` or `-D`, the dirty worktree and its file remain, the command exits 0 and names the worktree git refused

#### Scenario: a clean lane pushed to a branch the base does not hold {#testing/FR-1060/S9}
- **GIVEN** a clean worktree whose head is on `origin/salvage/x`, with no process cwd and no live lane process
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** the worktree is removed

#### Scenario: a live lane and an unclean worktree stay {#testing/FR-1060/S10}
- **GIVEN** a worktree with a live `claude -p` for its lane and another with an untracked file
- **WHEN** `mix gatehouse.lanes.prune` runs
- **THEN** both stay and each line names its reason

### Requirement: `testing/FR-1061` - the orchestrator frees space after each merge and checks it before a lane

The orchestrator skill SHALL tell the orchestrator to run `mix
gatehouse.lanes.prune` after each merged hand-back, and to run `mix
gatehouse.disk prepush` before it starts a lane or a trial merge and to
wait, not start, on status 75. The landing reference's clean-up step
SHALL name the same command. Every mix task a shipped prompt names
already has to exist (`prompt_names`), so the check holds.

#### Scenario: after a merge {#testing/FR-1061/S1}
- **GIVEN** the shipped orchestrator skill and the reviewer's landing reference
- **WHEN** a test reads their text
- **THEN** the lane reference's landing paragraph and the landing reference's clean-up step both name `mix gatehouse.lanes.prune`

#### Scenario: before a lane {#testing/FR-1061/S2}
- **GIVEN** the shipped orchestrator skill
- **WHEN** a test reads its lane-start steps
- **THEN** they name `mix gatehouse.disk` before the worktree is created, and say a status of 75 means wait

### Requirement: `testing/FR-2074` - the seat's daily prune removes aborted-fetch garbage

`mix gatehouse.seat.prune` SHALL, in each registered repository and
before its lane prune, remove every file of the repository's git
directory named `objects/pack/tmp_pack_*`, `objects/pack/tmp_idx_*` or
`objects/tmp_obj_*` whose modification time is older than the garbage
bound, then run `git gc --auto` there, and print one line
`garbage: removed N files, B bytes in PATH`. A file younger than the
bound SHALL stay, so a live fetch is never touched. The bound SHALL be
`GATEHOUSE_SEAT_GARBAGE_HOURS` when set, else 6 hours; a value that is
not a positive integer SHALL remove nothing and print a line naming the
value. The lane prune SHALL run only in a repository that has linked
worktrees, so a lane-gate seat clone gets the sweep and no `mix` call.
The registry the `loop_host` role writes SHALL hold every lane-gate seat
clone of the account besides its loop checkouts, and the role SHALL set
the bound of the prune's service from the one role setting that also
bounds the seat fetch (`deployment/FR-2301`).

#### Scenario: old garbage goes, young garbage and packs stay {#testing/FR-2074/S1}
- **GIVEN** a registered repository holding a `tmp_pack_*` and a `tmp_obj_*` file aged 7 hours, a `tmp_pack_*` file aged 1 hour, and two packs with `gc.autoPackLimit` 1
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** the two old files are gone, the young one stays, the output names 2 files and their summed bytes, and the repository holds one pack after `git gc --auto`

#### Scenario: a bound that does not parse removes nothing {#testing/FR-2074/S2}
- **GIVEN** the repository of S1 and `GATEHOUSE_SEAT_GARBAGE_HOURS=soon`
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** all three garbage files stay and the output names the value `soon`

#### Scenario: a seat clone gets the sweep and no lane prune {#testing/FR-2074/S3}
- **GIVEN** a registered clone with no linked worktree and an old `tmp_pack_*` file
- **WHEN** `mix gatehouse.seat.prune` runs
- **THEN** the file is gone and the lane prune was not run in it
