## ADDED Requirements

### Requirement: `coding-loop/FR-352` - gc removes every worktree whose branch the base holds

`mix lagrange.loop gc` SHALL remove each clean worktree on a `plan/` or
`loop/` branch that the base branch holds and that no live run uses,
whether or not the loop store records it, and SHALL delete that branch.
A worktree with uncommitted changes SHALL be listed and kept.

A worktree is in use when a live run uses it, or when the loop store
holds a task run in state `waiting` or `stalled` whose loop names the
worktree or whose branch is the worktree's branch, whatever that
loop's outcome is. gc SHALL keep a worktree in use and its branch,
whether it is clean, merged or older than `worktree_ttl_days`, and
SHALL list it as `parked` with the run and its ask's first line. A
worktree that is clean and merged is not, by that alone, without work:
the parked diff lives under `refs/loop/<run>/<task>`.

Before it removes a worktree, gc SHALL list the files under it that its
own account cannot remove. It SHALL remove each such file owned by
another loop account by running the removal as that account through
`lagrange-as` (`deployment/FR-076`), and SHALL NOT use `sudo rm` or any
other account switch. When a file is owned by root or by an account
that is not a loop account, or a removal through `lagrange-as` fails,
gc SHALL leave the worktree registered and its tracked files whole,
SHALL report each path it could not remove with its owner, and SHALL
exit non-zero; it SHALL NOT leave a worktree partly deleted.

#### Scenario: an unrecorded merged worktree {#coding-loop/FR-352/S1}
- **GIVEN** a clean worktree on `loop/x` whose head the base holds and no loop row naming it
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch `loop/x` are gone

#### Scenario: a merged worktree with changes {#coding-loop/FR-352/S2}
- **GIVEN** the worktree of S1 with one modified file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree stays and gc names it as unclean

#### Scenario: a file of a second loop account {#coding-loop/FR-352/S3}
- **GIVEN** a merged worktree that holds a file owned by a second loop account
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the file is removed through `lagrange-as` as that account and the worktree is gone

#### Scenario: a root-owned file {#coding-loop/FR-352/S4}
- **GIVEN** a merged worktree that holds a root-owned file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree is still listed by `git worktree list` with its tracked files intact, the output names the file and `root`, and gc exits non-zero

#### Scenario: a clean merged worktree of a parked run {#coding-loop/FR-352/S5}
- **GIVEN** a clean worktree on `plan/c/r1` at a commit the base holds, and a task run of loop r1 in state `waiting` whose loop ended `failed`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch remain and gc lists it as parked

### Requirement: `coding-loop/FR-353` - a stale unmerged worktree is removed with its work kept

A run SHALL count as live when its recorded systemd unit is active, or,
when it records no unit, when its owner process exists. gc SHALL remove
a worktree of no live run whose last change is older than `loop:
[worktree_ttl_days:]` (default 3) after it has written the worktree's
uncommitted changes as a commit on `refs/loop-attic/<branch>`, and SHALL
keep the branch. The removal of the worktree follows the account and
failure rules of `coding-loop/FR-352`.
A worktree in use, as `coding-loop/FR-352` defines it, SHALL be kept
whatever its age.

#### Scenario: a live unit with a dead pid {#coding-loop/FR-353/S1}
- **GIVEN** a loop whose recorded unit is active and whose recorded owner pid does not exist
- **WHEN** gc plans
- **THEN** the loop is live and its worktree is kept

#### Scenario: an old dirty worktree {#coding-loop/FR-353/S2}
- **GIVEN** a worktree of no live run, 4 days old, on an unmerged branch with one uncommitted file
- **WHEN** gc runs
- **THEN** the worktree is gone, its branch remains, and `refs/loop-attic/<branch>` holds the file

#### Scenario: an old worktree of a stalled run {#coding-loop/FR-353/S3}
- **GIVEN** a worktree 5 days old of no live run whose loop has a task run in state `stalled`
- **WHEN** gc runs
- **THEN** the worktree remains and no `refs/loop-attic/` ref is written for it
