## MODIFIED Requirements

### Requirement: `deployment/FR-253` - a clean loop checkout follows its mirror and a failed setup is recorded

For each repository an account's row names, when the account's checkout exists, its `origin` is
the mirror, it is on the row's `branch`, `git status --porcelain` prints nothing and the mirror's
branch is strictly ahead of it, the play SHALL fetch and run `git merge --ff-only` as the account
before it reads the setup state. When the checkout is on another branch, `git status --porcelain
--untracked-files=no` prints nothing, its `HEAD` is an ancestor of the mirror's row branch and any
local branch of that name is too, the play SHALL fetch, switch the checkout to the row's `branch`
as the account (creating it tracking the mirror when missing) and fast-forward it. In any other
state the play SHALL leave the checkout as it is and print a `warning:` naming the account, the
checkout and the reason: detached `HEAD`, another branch, a dirty worktree, ahead of the mirror,
or diverged. When the checkout is on the row's `branch`, `git status --porcelain` prints nothing
and `git cherry` of the mirror's branch against `HEAD` prints no line starting with `+`, the play
SHALL reset it to the mirror's branch with `git reset --keep` as the account. The play SHALL NOT
reset a checkout in any other state and SHALL NOT clean one, and under check mode SHALL NOT fetch,
switch, merge or reset. A `mix lagrange.loop setup`
that exits non-zero SHALL NOT fail the play: the play SHALL print a `warning:` naming the account,
the repository and the last lines of its error, SHALL write no stamp, and SHALL go on with every
other account and repository, so the next converge runs the setup again. `mix host.probe --loop`
SHALL report a clone whose setup stamp is missing, or differs from the digests of the clone's
`mix.lock` and host profile, as a `warn` row.

#### Scenario: a clean checkout behind the mirror fast-forwards {#deployment/FR-253/S1}
- **GIVEN** `dev1`'s clean checkout on `develop`, one commit behind the mirror's `develop`
- **WHEN** the loop play converges
- **THEN** the checkout's `HEAD` is the mirror's `develop`, the play prints no `warning:`, and a second converge changes nothing

#### Scenario: any other checkout stays and is named {#deployment/FR-253/S2}
- **GIVEN** a checkout behind the mirror that holds an uncommitted file, or is on another branch with a local commit the mirror lacks or a modified tracked file, or is on a detached `HEAD`, or has a local commit the mirror lacks, or is ahead of the mirror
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
- **GIVEN** `dev1`'s checkout on `topic`, whose tracked files are unchanged and whose `HEAD` is an ancestor of the mirror's `develop`, and a row whose branch is `develop`, with and without a local `develop`
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout is on `develop` at the mirror's `develop`, the play prints no `warning:`, and the second converge changes nothing

#### Scenario: check mode does not switch {#deployment/FR-253/S7}
- **GIVEN** `dev1`'s clean checkout on `topic`, behind the mirror's `develop`
- **WHEN** the loop play runs with `--check`
- **THEN** the checkout's branch and `HEAD` are unchanged

#### Scenario: a diverged checkout whose commits the mirror holds by patch moves onto the mirror's branch {#deployment/FR-253/S8}
- **GIVEN** `dev1`'s clean checkout on `develop` with one local commit, and a mirror whose `develop` holds the same change as a different commit plus one more
- **WHEN** the loop play converges, and then converges again
- **THEN** the checkout's `HEAD` is the mirror's `develop`, the play prints no `warning:`, the setup runs once, and the second converge changes nothing; a local commit the mirror lacks by patch keeps the checkout and the play names it as diverged
