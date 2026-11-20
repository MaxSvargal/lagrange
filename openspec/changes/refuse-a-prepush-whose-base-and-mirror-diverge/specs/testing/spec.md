## ADDED Requirements

### Requirement: `testing/FR-1320` - a prepush refuses a base that is ahead of or diverged from its mirror

After the fetch of `testing/FR-1234` and before its first step, a gate
whose verdict is recorded or imported (`prepush`, `green`, a landing) SHALL
compare the local base commit B with the upstream commit U by ancestry,
using local refs only, and SHALL finish the comparison within 10 s. When
B is a strict descendant of U (ahead), or neither is an ancestor of the
other (diverged), the gate SHALL refuse before any step, exit non-zero and
print: the base ref and the upstream ref, both short shas, the number of
commits in `U..B` and in `B..U`, and the command that fixes it
(`git branch --set-upstream-to=<remote>/<branch> <branch>` when the
upstream is not the remote the landing pushes to, a fetch and fast-forward
when B is behind). When the checked-out branch is the base branch, the
ahead case SHALL NOT be refused, since the commits ahead are the landing.
The behind case stays under `testing/FR-1234` and `testing/FR-1316`.
`GATEHOUSE_MIRROR_AHEAD_OK=1` SHALL let an ahead base run, with a warning
line naming both counts. A base branch with no upstream SHALL be used as
`testing/FR-1234` says.

#### Scenario: a base ahead of its mirror is refused {#testing/FR-1320/S1}
- **GIVEN** a fixture checkout on branch `land`, whose local `main` is 235 commits ahead of `origin/main` after the fetch
- **WHEN** `mix prepush` starts
- **THEN** it refuses within 10 s before any step, exits non-zero, and the output names `main` and `origin/main`, both short shas, `235` and `0`, and `git branch --set-upstream-to=`

#### Scenario: a diverged base is refused {#testing/FR-1320/S2}
- **GIVEN** a fixture checkout whose local `main` has 3 commits that `origin/main` lacks and `origin/main` has 2 that `main` lacks
- **WHEN** `mix prepush` starts
- **THEN** it refuses before any step and the output names `3` and `2` and both refs

#### Scenario: the base checked out is the landing {#testing/FR-1320/S3}
- **GIVEN** a fixture checkout on `main`, 4 commits ahead of `origin/main`
- **WHEN** `mix prepush` starts
- **THEN** the steps run and the base line names `origin/main`

#### Scenario: the owner holds main ahead on purpose {#testing/FR-1320/S4}
- **GIVEN** the checkout of S1 and `GATEHOUSE_MIRROR_AHEAD_OK=1`
- **WHEN** `mix prepush` starts
- **THEN** the steps run and a warning line names `235` and `main`

#### Scenario: equal refs cost nothing {#testing/FR-1320/S5}
- **GIVEN** a fixture checkout whose local `main` equals `origin/main` after a fetch
- **WHEN** `mix prepush` starts
- **THEN** the steps run, the gate ran no git command beyond those of `testing/FR-1234`, and no refusal line prints

#### Scenario: the behind case is unchanged {#testing/FR-1320/S6}
- **GIVEN** the checkout of `testing/FR-1234/S1`, whose local `main` is behind `origin/main`
- **WHEN** `mix prepush` starts
- **THEN** the refusal is that of `testing/FR-1234/S1`, with no ahead count of the new rule
