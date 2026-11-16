## ADDED Requirements

### Requirement: `coding-loop/FR-268` - a local base follows its upstream

When the loop fetches its base and the base is a local branch with an
upstream, the loop SHALL fetch the upstream's remote and SHALL move the
branch to the upstream's commit only by a fast-forward: by a fast-forward
merge when the checkout is on that branch and its tracked tree is clean,
and by a fast-forward of the ref when no checkout is on that branch. The
loop SHALL NOT reset the branch or merge a commit that is not a
fast-forward. When the branch and its upstream have diverged, the loop
SHALL leave the branch where it is and print one line naming the branch's
commit and the upstream's commit. A base written `remote/branch` SHALL
keep being fetched from that remote.

#### Scenario: a base behind its upstream is fast-forwarded {#coding-loop/FR-268/S1}
- **GIVEN** a loop checkout on a clean `main` whose upstream gained a commit on the remote
- **WHEN** the loop fetches its base `main`
- **THEN** `main` and the working tree are at the remote's commit

#### Scenario: a base equal to its upstream is left alone {#coding-loop/FR-268/S2}
- **GIVEN** a loop checkout on `main` at its upstream's commit
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and nothing is printed

#### Scenario: a diverged base is kept and named {#coding-loop/FR-268/S3}
- **GIVEN** a `main` with a local commit its upstream lacks, and an upstream with a commit `main` lacks
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its local commit, and one printed line names both commits

#### Scenario: a dirty checkout is not merged {#coding-loop/FR-268/S4}
- **GIVEN** a loop checkout on `main` behind its upstream with a tracked file changed
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and the changed file keeps its content

#### Scenario: a base not checked out is fast-forwarded as a ref {#coding-loop/FR-268/S5}
- **GIVEN** a checkout with `HEAD` detached and a `main` behind its upstream
- **WHEN** the loop fetches its base `main`
- **THEN** `main` names the upstream's commit and `HEAD` is where it was
