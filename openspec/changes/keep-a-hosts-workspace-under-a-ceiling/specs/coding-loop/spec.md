## ADDED Requirements

### Requirement: `coding-loop/FR-352` - gc removes every worktree whose branch the base holds

`mix lagrange.loop gc` SHALL remove each clean worktree on a `plan/` or
`loop/` branch that the base branch holds and that no live run uses,
whether or not the loop store records it, and SHALL delete that branch.
A worktree with uncommitted changes SHALL be listed and kept.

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

### Requirement: `coding-loop/FR-353` - a stale unmerged worktree is removed with its work kept

A run SHALL count as live when its recorded systemd unit is active, or,
when it records no unit, when its owner process exists. gc SHALL remove
a worktree of no live run whose last change is older than `loop:
[worktree_ttl_days:]` (default 3) after it has written the worktree's
uncommitted changes as a commit on `refs/loop-attic/<branch>`, and SHALL
keep the branch. The removal of the worktree follows the account and
failure rules of `coding-loop/FR-352`.

#### Scenario: a live unit with a dead pid {#coding-loop/FR-353/S1}
- **GIVEN** a loop whose recorded unit is active and whose recorded owner pid does not exist
- **WHEN** gc plans
- **THEN** the loop is live and its worktree is kept

#### Scenario: an old dirty worktree {#coding-loop/FR-353/S2}
- **GIVEN** a worktree of no live run, 4 days old, on an unmerged branch with one uncommitted file
- **WHEN** gc runs
- **THEN** the worktree is gone, its branch remains, and `refs/loop-attic/<branch>` holds the file
