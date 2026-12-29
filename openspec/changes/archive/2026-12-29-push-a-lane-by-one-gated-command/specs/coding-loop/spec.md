## ADDED Requirements

### Requirement: `coding-loop/FR-495` - a lane's push to `server` is one gated command

`mix gatehouse.lane.push [PATH]` SHALL push the lane at PATH (the checkout
it runs in when none is given) only when all of these hold: HEAD is on a
branch named `lane/` followed by a name, never `main`, `master`, another
prefix or a detached head; the worktree has no uncommitted or untracked
file; and the verdict record holds an `ok` `precommit` verdict for HEAD's
tree. Each failed condition SHALL end the command with exit 1, the fix
named and nothing pushed. It SHALL then run one plain `git push server
HEAD:refs/heads/BRANCH`, BRANCH being the lane branch, with no `--force`,
no `--no-verify`, no other remote and no other ref, and it SHALL accept no
argument that changes them. A push the remote rejects as a non-fast-forward
SHALL end with exit 1 naming the remote branch's sha, without a rebase or
a force. On success it SHALL print the lane's hand-back block from its
report (`coding-loop/FR-153`) preceded by the pushed head and branch, and
a second run on a head `server` already holds SHALL push nothing, print
the block and exit 0.

#### Scenario: only a lane branch is pushed {#coding-loop/FR-495/S1}
- **GIVEN** a checkout on `main`, one on `feature/x` and one with a detached head, each clean with a green `precommit` verdict
- **WHEN** `mix gatehouse.lane.push` runs in each
- **THEN** each exits 1 naming `lane/` and `mix gatehouse.lane.new`, and no recorded `git` call is a `push`

#### Scenario: uncommitted work is refused {#coding-loop/FR-495/S2}
- **GIVEN** a lane with a green verdict whose worktree holds a modified tracked file and an untracked `lib/new.ex`
- **WHEN** the command runs
- **THEN** it exits 1 naming both paths, and no recorded `git` call is a `push`

#### Scenario: the gate must be green for this tree {#coding-loop/FR-495/S3}
- **GIVEN** three clean lanes: one with no `precommit` verdict, one whose last verdict is `failed` with a finding, one whose `ok` verdict is for an earlier tree
- **WHEN** the command runs in each
- **THEN** each exits 1 naming `mix precommit`, the second prints its finding, and no recorded `git` call is a `push`

#### Scenario: one fixed push {#coding-loop/FR-495/S4}
- **GIVEN** a clean lane `lane/x` with an `ok` `precommit` verdict for its tree, a `server` remote and an `origin` remote
- **WHEN** the command runs with a `git` that records its argument lists
- **THEN** exactly one recorded call is a `push`, its arguments are `push server HEAD:refs/heads/lane/x`, `server`'s `lane/x` is HEAD, `origin` is untouched, and a run with `--force`, `--remote` or `--branch` exits 1 before any push

#### Scenario: a moved branch is not forced {#coding-loop/FR-495/S5}
- **GIVEN** a lane whose `lane/x` on `server` holds a commit HEAD lacks
- **WHEN** the command runs
- **THEN** it exits 1 naming that sha, `server`'s branch is unchanged, and no recorded call is a `rebase`, `merge` or a push with `--force`

#### Scenario: the hand-back block and a second run {#coding-loop/FR-495/S6}
- **GIVEN** a lane with task 1.1 ticked with its evidence lines, pushed by the command once
- **WHEN** the command runs a second time
- **THEN** it exits 0 after the second run with no `push` call, and both runs print `Head:` with HEAD's full sha and `lane/x`, the task line of 1.1 and a `Pushed:` line naming `server`

### Requirement: `coding-loop/FR-496` - the lane protocol ends a lane with the push command

The lane protocol skill SHALL direct a lane to finish by running `mix
gatehouse.lane.push` after its last commit and its one `mix precommit`,
SHALL say that this command is the push the orchestrator requests, and
SHALL keep every other `git push`, force and remote branch delete
forbidden. The orchestrator's lane reference SHALL say a lane that ran the
command is pushed, SHALL direct the orchestrator to read the pushed head
from `mix gatehouse.lane.report` and SHALL NOT direct it to push a lane
branch by hand.

#### Scenario: the lane protocol {#coding-loop/FR-496/S1}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `references/handback.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.push`, say it is the requested push, still forbid any other push, force and remote delete, stay under 200 lines in `SKILL.md` and hold no Cyrillic

#### Scenario: the orchestrator's lane reference {#coding-loop/FR-496/S2}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** a test reads it
- **THEN** it names `mix gatehouse.lane.push` and `mix gatehouse.lane.report`, and holds no line that tells the orchestrator to run `git push` for a lane branch
