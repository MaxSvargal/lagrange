## MODIFIED Requirements

### Requirement: `deployment/FR-253` - a clean loop checkout follows its mirror and a failed setup is recorded

For each repository an account's row names, when the account's checkout exists and its `origin` is
the mirror, the play SHALL fetch the mirror as the account and, when `git status --porcelain
--untracked-files=no` prints nothing, put the checkout on the row's `branch` at the mirror's branch
(`git checkout -B <branch> --track origin/<branch>`) as the account before it reads the setup
state, whether its `HEAD` is detached, on another branch or on the row's `branch` behind the
mirror. When a local branch of the row's name holds a commit that `git cherry` of the mirror's
branch against it prints with `+`, the play SHALL leave the checkout as it is and print a
`warning:` naming the account, the checkout and that the branch holds commits the mirror lacks.
A checkout with a changed tracked file SHALL stay where it is, and the play SHALL print a
`warning:` naming the account, the checkout and the dirty worktree. The play SHALL leave every
other local branch as it is, SHALL NOT clean a checkout, and under check mode SHALL NOT fetch or
check out. A `mix lagrange.loop setup`
that exits non-zero SHALL NOT fail the play: the play SHALL print a `warning:` naming the account,
the repository and the last lines of its error, SHALL write no stamp, and SHALL go on with every
other account and repository, so the next converge runs the setup again. `mix host.probe --loop`
SHALL report a clone whose setup stamp is missing, or differs from the digests of the clone's
`mix.lock` and host profile, as a `warn` row.

#### Scenario: a clean checkout behind the mirror fast-forwards {#deployment/FR-253/S1}
- **GIVEN** `dev1`'s clean checkout on `develop`, one commit behind the mirror's `develop`
- **WHEN** the loop play converges
- **THEN** the checkout is on `develop` at the mirror's `develop`, the play prints no `warning:`, and a second converge changes nothing

#### Scenario: any other checkout stays and is named {#deployment/FR-253/S2}
- **GIVEN** a checkout behind the mirror that holds a modified tracked file, on `develop` or on another branch, or whose `develop` is ahead of the mirror
- **WHEN** the loop play converges
- **THEN** its `HEAD`, branch and files are unchanged and the play prints a `warning:` naming `dev1`, the checkout and the reason

#### Scenario: check mode moves nothing {#deployment/FR-253/S3}
- **GIVEN** `dev1`'s clean checkout behind the mirror
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's `HEAD` and its remote-tracking refs are unchanged

#### Scenario: a failed setup is recorded and rerun {#deployment/FR-253/S4}
- **GIVEN** `dev1`'s `mix lagrange.loop setup` exits 1 printing an error
- **WHEN** the loop play converges, and then converges again with a working setup
- **THEN** the first converge exits 0 with a `warning:` naming `dev1`, the repository and the error and leaves no stamp, and the second runs the setup again and writes the stamp

#### Scenario: the probe names a stale setup {#deployment/FR-253/S5}
- **GIVEN** a clone with no stamp, and another whose stamp differs from the digests of its `mix.lock` and host profile
- **WHEN** `mix host.probe --loop` runs
- **THEN** it prints a `warn` row for each clone, and an `ok` row once the stamp equals the digests

#### Scenario: a clean checkout on another branch is switched to the row's branch {#deployment/FR-253/S6}
- **GIVEN** `dev1`'s checkout on a local `topic` with one commit the mirror lacks, and a checkout with no local `develop`
- **WHEN** the loop play converges, and then converges again
- **THEN** each checkout is on `develop` at the mirror's `develop`, tracking it, `topic` still names its commit, the play prints no `warning:`, and the second converge changes nothing

#### Scenario: check mode does not switch {#deployment/FR-253/S7}
- **GIVEN** `dev1`'s clean checkout on `topic`, behind the mirror's `develop`
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's branch and `HEAD` are unchanged

#### Scenario: a diverged checkout whose commits the mirror holds by patch moves onto the mirror's branch {#deployment/FR-253/S8}
- **GIVEN** `dev1`'s clean checkout on `develop` with one local commit, and a mirror whose `develop` holds the same change as a different commit plus one more
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout is on `develop` at the mirror's `develop`, the play prints no `warning:`, the setup runs once, and the second converge changes nothing; a local commit the mirror lacks by patch keeps the checkout and the play names it

#### Scenario: a detached checkout is put on the row's branch {#deployment/FR-253/S9}
- **GIVEN** `dev1`'s clean checkout detached at an old commit, and a local `develop` the watch moved to the mirror's `develop` with `update-ref`
- **WHEN** the loop play converges, and then converges again
- **THEN** `git symbolic-ref HEAD` prints `refs/heads/develop`, `HEAD` and the work tree are the mirror's `develop`, the play prints no `warning:`, and the second converge changes nothing

## ADDED Requirements

### Requirement: `deployment/FR-2767` - a loop checkout off its base or ahead of its mirror is an alert

The health collector SHALL, on each run, write for every `~/loops/NAME` checkout of every loop
account one line `off PATH HEAD BRANCH` when its `HEAD` is detached (`HEAD` printed as
`detached`) or on a branch other than the `BRANCH` its row gives, and one line `ahead PATH COUNT`
when its `HEAD` holds `COUNT` commits that no ref under `refs/remotes/origin` holds. The health
unit SHALL give the collector each row's checkout name and branch. The health pass SHALL raise one
`checkout:` alert per line, naming the checkout and, for an `ahead` line, that the commits belong
in a work checkout pushed to the mirror.

#### Scenario: the collector names a detached checkout and one ahead of its mirror {#deployment/FR-2767/S1}
- **GIVEN** a loop account with a checkout detached at its mirror's `main`, one on `main` with a local commit, and one on `main` at the mirror, each row giving `main`
- **WHEN** the health collector runs
- **THEN** `checkout-ACCOUNT.txt` holds `off PATH detached main` for the first, `ahead PATH 1` for the second, and nothing for the third

#### Scenario: each line is an alert naming the checkout {#deployment/FR-2767/S2}
- **GIVEN** a `checkout-ACCOUNT.txt` with a detached line, an other-branch line and an `ahead` line
- **WHEN** the health pass reads it
- **THEN** it raises a `checkout:` alert for each, the cause naming the checkout and its state and the `ahead` act naming a work checkout pushed to the mirror
