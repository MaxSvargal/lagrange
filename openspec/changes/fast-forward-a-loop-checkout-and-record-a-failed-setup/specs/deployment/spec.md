## ADDED Requirements

### Requirement: `deployment/FR-253` - a clean loop checkout follows its mirror and a failed setup is recorded

For each repository an account's row names, when the account's checkout exists, its `origin` is
the mirror, it is on the row's `branch`, `git status --porcelain` prints nothing and the mirror's
branch is strictly ahead of it, the play SHALL fetch and run `git merge --ff-only` as the account
before it reads the setup state. In any other state the play SHALL leave the checkout as it is and
print a `warning:` naming the account, the checkout and the reason: detached `HEAD`, another
branch, a dirty worktree, ahead of the mirror, or diverged. The play SHALL NOT reset, clean or
check out a checkout, and under check mode SHALL NOT fetch or merge. A `mix lagrange.loop setup`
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
- **GIVEN** a checkout behind the mirror that holds an uncommitted file, or is on another branch, or is on a detached `HEAD`, or has a local commit the mirror lacks, or is ahead of the mirror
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
