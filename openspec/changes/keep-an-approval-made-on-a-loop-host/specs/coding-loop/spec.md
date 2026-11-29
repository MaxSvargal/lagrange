## ADDED Requirements

### Requirement: `coding-loop/FR-730` - an approval on a detached HEAD lands on a named, pushed branch

When `mix lagrange.loop approve` runs in a checkout whose `HEAD` is
detached and whose base names a remote, it SHALL put the approval commit on
a new local branch `approve/<sha8>`, where `<sha8>` is the first 8 hex
digits of that commit, push that branch to the base's remote without
force, and then check out detached the commit `HEAD` held before the
approve. Its output SHALL name the approved changes, the commit, the
branch, the remote and the command that lands the branch
(`mix gatehouse.land enqueue approve/<sha8> --change NAME`). When the push
fails, approve SHALL keep the local branch and the recorded decisions,
check out the earlier commit all the same, print the push command to
retry, and exit 1. Approve SHALL NOT leave an approval commit that only a
detached `HEAD` holds. In a checkout on a named branch, approve SHALL
commit on that branch and push nothing, as before.

#### Scenario: a detached approval is pushed and the checkout goes back {#coding-loop/FR-730/S1}
- **GIVEN** a fixture checkout detached at `origin/main` with the draft `c1` awaiting approval, and a bare `origin`
- **WHEN** `mix lagrange.loop approve c1` runs
- **THEN** `origin` holds `approve/<sha8>` whose commit approves `c1`, the checkout's `HEAD` is detached at the earlier `origin/main` with a clean worktree, and the output names `c1`, the commit, `approve/<sha8>`, `origin` and `mix gatehouse.land enqueue approve/<sha8> --change c1`

#### Scenario: a failed push keeps the commit on a local branch {#coding-loop/FR-730/S2}
- **GIVEN** the checkout of S1 whose `origin` refuses every push
- **WHEN** `mix lagrange.loop approve c1` runs
- **THEN** it exits 1, the local branch `approve/<sha8>` holds the approval commit, `HEAD` is detached at the earlier `origin/main`, the decision on `c1` is recorded, and the output holds `git push origin approve/<sha8>:refs/heads/approve/<sha8>`

#### Scenario: a checkout on a branch commits as before {#coding-loop/FR-730/S3}
- **GIVEN** a fixture checkout on the local branch `topic` with the draft `c1` awaiting approval
- **WHEN** `mix lagrange.loop approve c1` runs
- **THEN** `topic` holds the approval commit, no `approve/*` branch exists, and `origin` is unchanged

### Requirement: `coding-loop/FR-731` - the approved lists show what the base holds approved

`mix lagrange.loop status` and the orchestrator's digest SHALL list as
approved only the changes the base's commit holds approved, read from the
local base ref without a fetch and in a view that is not the watch's own.
A change the checkout's tree holds approved and the base does not SHALL be
listed after them as `NAME: approved here at SHA8, not on BASE`, and SHALL
NOT be counted in the start order. The watch SHALL start a loop only for a
change the base's commit holds approved.

#### Scenario: status lists an unlanded approval apart {#coding-loop/FR-731/S1}
- **GIVEN** a fixture checkout detached at `main` plus one local commit that approves `c1`, and `main` holding `c2` approved
- **WHEN** `mix lagrange.loop status` runs
- **THEN** the `Approved:` rows name `c2` and not `c1`, and a later line reads `c1: approved here at <sha8>, not on main`

#### Scenario: the digest lists the same {#coding-loop/FR-731/S2}
- **GIVEN** the checkout of S1
- **WHEN** the orchestrator's digest is rendered
- **THEN** its approved section names `c2` only, and the `c1` line of S1 follows it

#### Scenario: the watch does not start an unlanded approval {#coding-loop/FR-731/S3}
- **GIVEN** the checkout of S1 with room for two loops
- **WHEN** the watch ticks
- **THEN** it starts a loop for `c2` and none for `c1`

### Requirement: `coding-loop/FR-732` - approve refuses on a detached HEAD it cannot push from

When `mix lagrange.loop approve` runs in a checkout whose `HEAD` is
detached and whose base names no remote, either directly or through the
base branch's upstream, it SHALL exit 1 before it decides any draft or
writes any file, and SHALL print the reason and the command to run in a
checkout on a branch that can push: `mix lagrange.loop approve NAME...`.

#### Scenario: no remote, nothing written {#coding-loop/FR-732/S1}
- **GIVEN** a fixture checkout detached at a local `main` with no upstream and no remote, with the draft `c1` awaiting approval
- **WHEN** `mix lagrange.loop approve c1` runs
- **THEN** it exits 1, `HEAD` and the worktree are unchanged, no decision on `c1` is recorded, and the output names the detached `HEAD`, the missing remote and `mix lagrange.loop approve c1`

#### Scenario: a base branch with an upstream pushes to its remote {#coding-loop/FR-732/S2}
- **GIVEN** a fixture checkout detached at a local `main` whose upstream is `server/main`, and a bare `server`
- **WHEN** `mix lagrange.loop approve c1` runs
- **THEN** `server` holds `approve/<sha8>` and the output names `server`
