## ADDED Requirements

### Requirement: `coding-loop/FR-799` - a steer's effect runs outside any database transaction

`Lagrange.Loop.Steer` SHALL read a subject's `rev`, run the steer's effect
with no database connection checked out and no transaction open, and then
record the steer in one conditional update applied only while the row still
has the `rev` read (`coding-loop/FR-207`). An effect that runs longer than
the repo's checkout timeout SHALL NOT fail the steer. Of two steers that read
the same `rev`, exactly one SHALL be recorded and its effect kept; the other
SHALL be refused as `stale`, and its effect SHALL leave nothing on the base.

#### Scenario: an effect longer than the checkout timeout is recorded {#coding-loop/FR-799/S1}
- **GIVEN** the repo started with a 200 ms checkout timeout and a priority steer whose commit hook sleeps 1 s
- **WHEN** `Steer.priority/4` runs with the subject's current `rev`
- **THEN** it returns `{:ok, :applied, row}` with `rev` one higher, and the base carries the commit

#### Scenario: no connection is held while the effect runs {#coding-loop/FR-799/S2}
- **GIVEN** a repo pool of size 1 and a priority steer whose commit hook blocks until released
- **WHEN** another process reads the subject row while the hook blocks
- **THEN** that read returns within 1 s

#### Scenario: of two racing steers one is kept {#coding-loop/FR-799/S3}
- **GIVEN** two priority steers on different changes that both carry the same `rev`
- **WHEN** they run at once, 20 rounds
- **THEN** in each round exactly one returns `applied`, the other is refused as `stale`, and the base holds exactly one new commit

### Requirement: `coding-loop/FR-800` - the base's file is the truth for a priority steer

A priority steer whose record update fails or is refused after its commit
SHALL leave no commit on the base or on any ref, and SHALL name the failure.
Before it compares a command's `rev`, a priority steer SHALL compute the
order from the base's metadata and, when it differs from the row's value,
SHALL record the base's order at `rev + 1` with one `steer_reconciled` event
naming the old value, the new value and the base commit.

#### Scenario: a failed record leaves no commit {#coding-loop/FR-800/S1}
- **GIVEN** a priority steer whose record update raises a connection error
- **WHEN** it runs
- **THEN** it returns an error naming the database, the base's tip is unchanged, and no ref and no worktree holds the commit

#### Scenario: a row that disagrees with the base is reconciled {#coding-loop/FR-800/S2}
- **GIVEN** a row at `rev` 31 whose value lists `a 1`, and a base whose metadata gives `b 1` only
- **WHEN** a person runs `priority c 2` without `--rev`
- **THEN** one `steer_reconciled` event names `a 1` and `b 1`, the row ends at `rev` 33 with `b 1, c 2`, and the base carries `priority: 2` for `c`

#### Scenario: a reconciled subject refuses a command at the old rev {#coding-loop/FR-800/S3}
- **GIVEN** the row and base of S2
- **WHEN** the orchestrator runs `priority c 2 --rev 31`
- **THEN** it is refused as `stale` at `rev` 32, and the base is unchanged

### Requirement: `coding-loop/FR-801` - setting the value already on the base is already applied

When the base's metadata of a change already carries the priority a command
sets (or, for `none`, carries no `priority:` line), the command SHALL make no
commit and run no hook, SHALL answer `already applied` with the subject's
`rev`, and SHALL exit 0.

#### Scenario: a repeat of an applied priority runs no hook {#coding-loop/FR-801/S1}
- **GIVEN** a base whose change C has `priority: 1`, a row that agrees, and a commit hook that writes a marker file
- **WHEN** the orchestrator runs `priority C 1 --by orchestrator --rev R` with the current `rev`
- **THEN** it prints `C: priority 1 already applied, priority at rev R`, exits 0, the marker file does not exist, and the base's tip is unchanged

#### Scenario: none on a change without a priority is already applied {#coding-loop/FR-801/S2}
- **GIVEN** a base whose change C has no `priority:` line
- **WHEN** a person runs `priority C none`
- **THEN** it answers `already applied` and no commit is made

### Requirement: `coding-loop/FR-802` - a priority commit lands on the base the watch reads

`Lagrange.Loop.Priority.set/4` SHALL make its commit on the base that
`Gatehouse.Base.ref/1` names, in a temporary worktree of the base's tip,
whatever the checkout's `HEAD` is. After the steer is recorded, it SHALL
publish the commit to `origin` with a lease on the base's old tip, then move
the local base to it. A refused publish SHALL leave the local base where it
was and fail the command, naming the refusal. The temporary worktree SHALL
be removed in every case.

#### Scenario: a detached checkout does not strand a priority {#coding-loop/FR-802/S1}
- **GIVEN** a loop checkout whose `HEAD` is detached at an older commit, with a bare `origin`
- **WHEN** `priority C 1` is applied
- **THEN** `origin`'s base and the local base both carry `priority: 1` for C, the checkout's `HEAD` is unchanged, and the next `Watch.read/2` view lists C at priority 1

#### Scenario: a moved origin refuses the publish {#coding-loop/FR-802/S2}
- **GIVEN** an `origin` whose base moved after the local base was fetched
- **WHEN** `priority C 1` is applied
- **THEN** the command fails naming the refused push, the local base is unchanged, no temporary worktree remains, and the next steer reconciles the row (`coding-loop/FR-800`)
