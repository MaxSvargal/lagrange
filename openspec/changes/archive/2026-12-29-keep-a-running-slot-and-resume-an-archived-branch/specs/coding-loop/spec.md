## ADDED Requirements

### Requirement: `coding-loop/FR-12299` - a change its branch archived resumes at its landing

When a change starts from its own loop branch and that branch holds the change
only in the OpenSpec archive, the start checks SHALL NOT validate it, and the
run SHALL resume at the step that is left, its landing on the current base. A
change its branch neither holds nor archived SHALL be refused as before.

#### Scenario: an archived branch lands on the moved base {#coding-loop/FR-12299/S1}
- **GIVEN** a change whose branch finished and archived it, never landed, and a base that moved since
- **WHEN** the change starts again from that branch
- **THEN** the start is not refused, no coder turn runs, and the base holds the archived change and its own later commit

#### Scenario: a change its branch lost is refused {#coding-loop/FR-12299/S2}
- **GIVEN** a branch that holds the change neither open nor archived
- **WHEN** the change starts from that branch
- **THEN** the start is refused with the validation's reason

### Requirement: `coding-loop/FR-12300` - only its holder takes a slot's tree away

No sweep, rehearsal or placement SHALL remove the working tree of a slot that a
live run holds. A git call that fails SHALL NOT be read as "not placed": a slot
that is there and that git cannot read SHALL be held as broken with its files,
and the run SHALL take another slot. A rehearsal SHALL take no slot of its
caller's pool. The worktree prune SHALL keep every slot of a loop's pool.

#### Scenario: a failed git removes no slot {#coding-loop/FR-12300/S1}
- **GIVEN** a free, placed slot at which git fails
- **WHEN** a run takes it
- **THEN** its files stay, it is held as broken, and the run gets the next slot

#### Scenario: a rehearsal keeps out of the pool {#coding-loop/FR-12300/S2}
- **GIVEN** a host profile with a warm slot pool
- **WHEN** a change is rehearsed under that profile
- **THEN** the rehearsal converges and the pool holds no slot of it

#### Scenario: the prune keeps a landed clean slot {#coding-loop/FR-12300/S3}
- **GIVEN** a clean worktree on a landed branch in a directory with the pool's `POOL` marker
- **WHEN** finished worktrees are pruned
- **THEN** it is kept and named as a slot of a loop's pool

### Requirement: `coding-loop/FR-12301` - a run whose tree is gone goes on in a new one

When the working tree of a live run is gone before a task, the run SHALL get a
new one on the branch of its change, record a `worktree_replaced` event with
the lost and the new path, and go on. A crash of a git call in a tree that is
gone SHALL be the platform's, so it counts as no merits failure of a change.

#### Scenario: a slot removed between two tasks {#coding-loop/FR-12301/S1}
- **GIVEN** a run in a warm slot with one of two tasks done
- **WHEN** the slot's tree or its git directory is removed
- **THEN** the second task runs in a new tree, the branch holds the work of both, and the run converges

#### Scenario: a crash in a tree that is gone {#coding-loop/FR-12301/S2}
- **GIVEN** a git call whose working tree is gone or is no repository
- **WHEN** it crashes the run
- **THEN** the class of the crash is `platform`
