## ADDED Requirements

### Requirement: `testing/FR-12195` - worktrees share one deps/ per lock and one dependency build per lock and env

The cache of a `mix.lock` SHALL be
`<GATEHOUSE_DEPS_CACHE>/<the first 16 hex digits of the sha256 of mix.lock>`
(default root `<_loop>/deps-cache` beside the loop directory the worktree
sits in, its directories set-group-ID and writable by the pool group, never
under a home directory; a worktree outside a loop shares nothing), read-only
and readable by every account, made once per lock
under a `flock(1)` of `<cache>.lock` into a scratch directory renamed into
place, from a `deps/` of the same lock that holds nothing the lock does not
lock. A worktree's `deps/` SHALL be its own directory, a copy of the cache
(copy-on-write where the disk allows) writable by its owner and group in
the group of its parent, never a link, so a path dependency inside `deps/`
resolves inside the worktree; `deps.get` SHALL run only when the cache is
absent. The files of each dependency app of a
worktree's `_build/ENV/lib` SHALL be hard links into the build cache of
(lock, env, account, Elixir, OTP), read-only, with the app's `.mix/`
manifests copied; a path dependency inside a dependency's tree and the
project's own apps SHALL be copied. A `deps/` that is a link SHALL become
the worktree's own copy before anything writes it; the cache SHALL never be
written. `gc` SHALL drop a cache no registered worktree holds a copy of,
with its build caches, and keep a held one.

#### Scenario: worktrees of one lock copy one cache made once {#testing/FR-12195/S1}
- **GIVEN** a checkout holding `deps/` of its lock and six worktrees of the same lock
- **WHEN** the six take it at once
- **THEN** each `deps/` is a writable directory of its own copied from the one cache named by the lock's hash, a write to the cache is refused, no scratch directory is left, and a worktree of another lock gets another cache

#### Scenario: a deps/ the lock does not account for is not shared {#testing/FR-12195/S2}
- **GIVEN** a `deps/` holding a dependency `mix.lock` does not lock
- **WHEN** it is offered to the cache
- **THEN** no cache is made, the `deps/` stays the worktree's directory, and a worktree asking only for an existing cache gets none

#### Scenario: a linked deps/ becomes a copy of its own {#testing/FR-12195/S3}
- **GIVEN** a worktree whose `deps/` is a link to a cache
- **WHEN** it takes its own `deps/`
- **THEN** its `deps/` is a writable directory and a write there leaves the cache as it was

#### Scenario: gc drops only a cache no worktree holds {#testing/FR-12195/S4}
- **GIVEN** two caches, one held by a worktree and one whose worktree is gone
- **WHEN** `gc` runs twice
- **THEN** the first run drops the cache no worktree holds only and the second drops nothing

#### Scenario: a new worktree copies only the project's apps {#testing/FR-12195/S5}
- **GIVEN** a checkout whose `_build/test/lib` holds two dependency apps and one project app
- **WHEN** a worktree of the same lock is cloned from it
- **THEN** its `deps/` is a copy of the cache, the dependency apps' files are the build cache's inodes with their own `.mix/`, and the project app is a copy of its own

#### Scenario: a slot's path dependencies inside deps/ compile {#testing/FR-12195/S6}
- **GIVEN** a seed under a `_loop` directory whose `deps/lagrange/packages/lagrange_resource` names `../../packages/lagrange_test_kit` and a product that names both under `deps/lagrange/packages`, with no `GATEHOUSE_DEPS_CACHE`
- **WHEN** a slot takes the cache of its lock and Mix compiles it
- **THEN** the cache sits in `<_loop>/deps-cache`, set-group-ID and group-writable, its files readable by every account, the slot's `deps/` is a writable directory of its own, and the compile passes with no diverged path dependency
