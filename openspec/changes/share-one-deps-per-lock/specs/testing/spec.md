## ADDED Requirements

### Requirement: `testing/FR-12195` - worktrees share one deps/ per lock and one dependency build per lock and env

A worktree's `deps/` SHALL be a link to the cache of its `mix.lock`,
`<GATEHOUSE_DEPS_CACHE>/<the first 16 hex digits of the sha256 of mix.lock>`
(default root `~/.cache/lagrange/deps`), read-only, made once per lock
under a `flock(1)` of `<cache>.lock` into a scratch directory renamed into
place, from a `deps/` of the same lock that holds nothing the lock does not
lock; no `deps/` SHALL be copied when the cache exists, and `deps.get`
SHALL run only when it is absent. The files of each dependency app of a
worktree's `_build/ENV/lib` SHALL be hard links into the build cache of
(lock, env, account, Elixir, OTP), read-only, with the app's `.mix/`
manifests copied; only the project's own apps SHALL be copied. Before
anything writes a worktree's `deps/` it SHALL become the worktree's own
writable copy; the cache SHALL never be written. `gc` SHALL drop a cache
no registered worktree links to, with its build caches, and keep a linked
one.

#### Scenario: worktrees of one lock link one cache made once {#testing/FR-12195/S1}
- **GIVEN** a checkout holding `deps/` of its lock and six worktrees of the same lock
- **WHEN** the six link at once
- **THEN** each `deps/` links the one cache named by the lock's hash, whose files are the same inodes, a write to the cache is refused, no scratch directory is left, and a worktree of another lock gets another cache

#### Scenario: a deps/ the lock does not account for is not shared {#testing/FR-12195/S2}
- **GIVEN** a `deps/` holding a dependency `mix.lock` does not lock
- **WHEN** it is linked
- **THEN** no cache is made, the `deps/` stays the worktree's directory, and a worktree asking only for an existing cache gets none

#### Scenario: a worktree that writes owns a copy {#testing/FR-12195/S3}
- **GIVEN** a worktree linked to the cache whose `mix.lock` then changes
- **WHEN** it takes its own `deps/`
- **THEN** its `deps/` is a writable directory and a write there leaves the cache as it was

#### Scenario: gc drops only an unlinked cache {#testing/FR-12195/S4}
- **GIVEN** two caches, one linked by a worktree and one whose worktree is gone
- **WHEN** `gc` runs twice
- **THEN** the first run drops the unlinked cache only and the second drops nothing

#### Scenario: a new worktree copies only the project's apps {#testing/FR-12195/S5}
- **GIVEN** a checkout whose `_build/test/lib` holds two dependency apps and one project app
- **WHEN** a worktree of the same lock is cloned from it
- **THEN** its `deps/` is linked, the dependency apps' files are the build cache's inodes with their own `.mix/`, and the project app is a copy of its own
