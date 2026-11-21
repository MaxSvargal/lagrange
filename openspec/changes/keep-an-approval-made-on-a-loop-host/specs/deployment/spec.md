## ADDED Requirements

### Requirement: `deployment/FR-523` - a converge keeps a commit only a detached HEAD holds

Before the loop play checks out the mirror's row branch in a clean loop
checkout (`deployment/FR-253`), when the checkout's `HEAD` is detached and
no ref under `refs/heads`, `refs/remotes` or `refs/tags` contains its
commit, the play SHALL write `refs/kept/<sha12>` at that commit as the
account, where `<sha12>` is its first 12 hex digits, and SHALL print a
`warning:` naming the account, the checkout, the commit, its subject and
the ref. The play SHALL then move the checkout as `deployment/FR-253`
says. It SHALL NOT create a local branch for the commit, and under check
mode SHALL write no ref.

#### Scenario: a detached-only commit is kept and named {#deployment/FR-523/S1}
- **GIVEN** `dev1`'s clean checkout detached at a local commit `approve c1` on top of the mirror's `green`, which no ref contains
- **WHEN** the loop play converges, and then converges again
- **THEN** `refs/kept/<sha12>` holds that commit, the checkout's `HEAD` is detached at the mirror's `green`, the first converge prints a `warning:` naming `dev1`, the checkout, the commit, `approve c1` and the ref, and the second prints no `warning:` and writes no ref

#### Scenario: a commit a ref holds writes nothing {#deployment/FR-523/S2}
- **GIVEN** `dev1`'s clean checkout detached at a commit the local branch `approve/1a2b3c4d` holds
- **WHEN** the loop play converges
- **THEN** no `refs/kept/*` ref exists, the branch still names its commit, and the play prints no `warning:`

#### Scenario: check mode keeps nothing {#deployment/FR-523/S3}
- **GIVEN** the checkout of S1
- **WHEN** the loop play runs with `--check`
- **THEN** no `refs/kept/*` ref exists and `HEAD` is unchanged
