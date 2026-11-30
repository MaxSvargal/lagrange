## ADDED Requirements

### Requirement: `coding-loop/FR-881` - the watch rebuilds the loop's own local-only commits on the mirror

When `Git.fetch_base/2` finds the local base diverged from its upstream and
every local-only commit was written by the loop runner's identity, the
watch SHALL, within the same tick: keep the local tip under
`refs/loop/diverged/<UTC time>`, move the local base to the upstream
commit, and put the local-only commits, cherry-picked in order onto the
upstream, on a land branch that lands through the loop's land path. It
SHALL record a `base_healed` event naming the old tip, the upstream
commit and the land branch.

#### Scenario: runner commits are rebuilt and the base follows the mirror {#coding-loop/FR-881/S1}
- **GIVEN** a scratch repository whose local `main` holds 2 runner commits the upstream lacks and whose upstream holds 3 commits the local lacks
- **WHEN** the watch ticks
- **THEN** local `main` equals the upstream commit, `refs/loop/diverged/*` names the old tip, a land branch holds the 2 commits on the upstream, and a `base_healed` event is recorded

#### Scenario: the old tip is never lost {#coding-loop/FR-881/S2}
- **GIVEN** the repository of S1
- **WHEN** the watch heals it and the land branch is then deleted
- **THEN** `git cat-file -e` of the old tip still succeeds through the kept ref

### Requirement: `coding-loop/FR-882` - no run starts on a stale diverged base

While the local base is diverged and not yet healed, a run the watch
starts SHALL take the upstream commit as its base, and its `loop_started`
event SHALL name both the local and the upstream commit.

#### Scenario: a run started during a divergence takes the upstream {#coding-loop/FR-882/S1}
- **GIVEN** a diverged base the watch cannot heal (a local commit by another author)
- **WHEN** the watch starts a run
- **THEN** the run's worktree is based on the upstream commit and its `loop_started` event holds `local` and `upstream`

### Requirement: `coding-loop/FR-883` - a divergence the watch cannot heal goes to a person with its age

A divergence with a local-only commit the runner did not write, or whose
land branch conflicts, SHALL open one `diverged` item for the person, not
the orchestrator, naming each local-only commit with its author and the
divergence's age in hours; the watch SHALL revise its reason each hour
with the age and SHALL close it once the base no longer diverges.

#### Scenario: a person's commit keeps the base and asks the person {#coding-loop/FR-883/S1}
- **GIVEN** a diverged base with one local commit by a person
- **WHEN** the watch ticks twice, an hour apart
- **THEN** one open `diverged` item is addressed to the person, names the commit and its author, and its reason says `1 h` after the second tick

#### Scenario: the item closes when the base is healed {#coding-loop/FR-883/S2}
- **GIVEN** the item of S1
- **WHEN** the local commit reaches the upstream and the watch ticks
- **THEN** the item is closed
