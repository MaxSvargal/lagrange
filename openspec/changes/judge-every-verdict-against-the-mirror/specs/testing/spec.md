## ADDED Requirements

### Requirement: `testing/FR-1234` - a recorded verdict is judged against the mirror's base

A gate whose verdict is recorded or imported (`prepush`, `green`, a landing)
SHALL use as its base the upstream ref of the resolved base branch, after a
fetch of that remote no older than ten minutes, and SHALL say so in its base
line. It SHALL refuse before its first step, naming both commits and the
command that updates the branch, when the local base branch is behind its
upstream ref. When the fetch fails and the last fetch is older than ten
minutes it SHALL refuse naming the age; a base branch with no upstream SHALL
be used as today, and the base line SHALL say "no mirror".

#### Scenario: a stale local main {#testing/FR-1234/S1}
- **GIVEN** a checkout whose local `main` is `340c3fa6f` and whose `origin/main` after the fetch is `223b30960`, a descendant
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step, naming both commits and `git -C ROOT fetch` followed by the fast-forward

#### Scenario: a fresh mirror {#testing/FR-1234/S2}
- **GIVEN** a checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the base line names `origin/main`, its commit and the fetch time, and the steps run

#### Scenario: the remote is unreachable {#testing/FR-1234/S3}
- **GIVEN** a fetch that fails and a last fetch 40 minutes old
- **WHEN** `mix prepush` starts
- **THEN** it refuses naming the 40 minutes and the remote

### Requirement: `testing/FR-1235` - a pass line names its base, scope and count

Every gate's closing line, and the line of each step that judges a set of
items, SHALL name the base commit and its source, the step's scope, and how
many items it judged. A step that judged no item SHALL print "0" and its
reason, not a bare pass.

#### Scenario: the prepush closing line {#testing/FR-1235/S1}
- **GIVEN** a green prepush on base `origin/main` at `223b30960`
- **WHEN** it ends
- **THEN** the closing line names `223b30960`, `origin/main` and the tree, and the `loop.rehearsal` line names scope `all` and 37 changes judged

#### Scenario: nothing judged {#testing/FR-1235/S2}
- **GIVEN** a diff that changes no loop accounting file
- **WHEN** the `loop.rehearsal` step runs
- **THEN** its line says 0 changes judged and that the diff touches no accounting file
