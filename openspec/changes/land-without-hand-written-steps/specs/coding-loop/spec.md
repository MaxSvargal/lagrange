## ADDED Requirements

### Requirement: `coding-loop/FR-12417` - a loop base that diverged heals, or one item says what stops it

Every commit a landing makes for derived or formatted files SHALL carry a `Loop-Run:` trailer. The heal of `coding-loop/FR-881` SHALL count a local-only commit of the runner's identity with that trailer as the runner's, with or without a `Change:` trailer. At most one open item SHALL name a diverged base: `diverged:BASE` or `heal_unpushed:BASE`, else `unfollowed:BASE` where the base has no upstream set, and it SHALL close when the base no longer diverges.

#### Scenario: a landing's own commit heals {#coding-loop/FR-12417/S1}
- **GIVEN** a local `main` ahead of a moved mirror by a task commit and a regenerated snapshot, both with `Loop-Run:`
- **WHEN** the watch ticks with `push: true`
- **THEN** local `main` equals the mirror's, both commits are queued to land, and no item is open

#### Scenario: one item for a base the heal keeps {#coding-loop/FR-12417/S2}
- **GIVEN** a local `main` ahead of a moved mirror by a person's commit
- **WHEN** the watch ticks twice, and again after the mirror's `main` was merged
- **THEN** the one item is `diverged:main`, and it is closed after the merge

#### Scenario: a base with no upstream set {#coding-loop/FR-12417/S3}
- **GIVEN** the base of S2 with no upstream set
- **WHEN** the watch ticks, the base gains a commit, and the watch ticks again
- **THEN** the one item is `unfollowed:main`, names the current commit, and closes after the merge

### Requirement: `coding-loop/FR-12416` - a run whose session still writes is not silent

The watch SHALL open no `silent` item (`coding-loop/FR-886`) for a live loop while a session record of the loop's directory, a subagent's included, in the loop's session store was written within `silent_after` seconds.

#### Scenario: a long turn that writes {#coding-loop/FR-12416/S1}
- **GIVEN** a live loop whose last event is 62 min old and whose session or subagent wrote 4 min ago
- **WHEN** the watch ticks
- **THEN** no `silent` item is open

#### Scenario: a session that stopped writing {#coding-loop/FR-12416/S2}
- **GIVEN** a live loop whose last event and session record are both older than `silent_after`
- **WHEN** the watch ticks
- **THEN** its `silent` item is open
