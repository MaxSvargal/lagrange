## ADDED Requirements

Reason (`testing/FR-931`): a product's gates run on commit only in a
checkout whose deps and hook path are in place, and nothing puts them there.

### Requirement: `testing/FR-1002` — installing the gates points git at their hooks

`mix gatehouse.install` SHALL add `gatehouse.githooks` to the product's
`setup` alias and run it. It SHALL keep a `core.hooksPath` that names a
directory outside any gatehouse's `priv/githooks`.

#### Scenario: a fresh install {#testing/FR-1002/S1}
- **WHEN** `mix gatehouse.install` runs in a checkout with no `core.hooksPath`
- **THEN** `core.hooksPath` names the gatehouse's `priv/githooks` relative to the top level, and the `setup` alias holds `gatehouse.githooks`

#### Scenario: a product's own hooks {#testing/FR-1002/S2}
- **WHEN** `core.hooksPath` names `.githooks` and `mix gatehouse.install` runs
- **THEN** `core.hooksPath` still names `.githooks`

### Requirement: `testing/FR-1003` — a session prepares the checkout it opens in

The `gatehouse-openspec` plugin's `SessionStart` hook SHALL find the
checkout from the hook input's `cwd`. When that checkout lacks the stamp of
its current lock, the hook SHALL run `mix deps.get`, `mix compile` and
`mix gatehouse.githooks` there and write the stamp. When a step fails, or
the hook path names a directory that does not exist, or the steps run
past five minutes, the session SHALL start and the hook's context SHALL name the checkout and what is missing.

#### Scenario: a fresh linked worktree {#testing/FR-1003/S1}
- **WHEN** a session opens in a linked worktree with an empty `deps/` while `$CLAUDE_PROJECT_DIR` names the main checkout
- **THEN** the worktree's `deps/` holds the lock's deps, its `_build/` holds the stamp, and the main checkout is unchanged

#### Scenario: no network {#testing/FR-1003/S2}
- **WHEN** `mix deps.get` fails
- **THEN** the session starts, no stamp is written, and the context names the checkout and `mix deps.get`

#### Scenario: a hook path to nothing {#testing/FR-1003/S3}
- **WHEN** `session: [prepare: false]` is set and the checkout's hook path names a missing directory
- **THEN** the context says git runs no hooks in that checkout

#### Scenario: a slow preparation does not hold the session {#testing/FR-1003/S4}
- **WHEN** the three steps together run past the hook's five-minute limit
- **THEN** the session starts, no stamp is written, and the context names the step that was running
