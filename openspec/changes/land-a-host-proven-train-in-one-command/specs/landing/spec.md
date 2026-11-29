## ADDED Requirements

### Requirement: `coding-loop/FR-649` - one command lands a train the host proved

`mix lagrange.land --prepush SHORT` and `mix lagrange.land --train BRANCH` SHALL land the commit a host prepush proved, in one command, with the host, path and remote of `handback:`. The command SHALL wait on the run over ssh with `lagrange-prepush --wait SHORT` or `lagrange-prepush --attach BRANCH`, and SHALL refuse with the run's exit and push nothing when the run is not green. The proved commit SHALL be the `refreshed S to R` merge R when the wait prints one, else the run's commit, read after a fetch of the handback remote. When the handback remote's `main` is not an ancestor of the proved commit, the command SHALL refuse naming both commits and push nothing. Otherwise it SHALL, in a detached throwaway worktree at the proved commit and never in the caller's checkout, fetch the records patch beside the log the wait names, import the host's pass with `mix gatehouse.passed.import` semantics (`coding-loop/FR-389`), record the pass of the commit it lands in the caller's `_build/prepush.passed`, and remove the worktree. With `--push` it SHALL push that commit to each ref that `land: [publish:]` declares for each remote, every push compare-and-swap leased on the ref's value read with `git ls-remote` and run through the repository's hooks, and SHALL push to no remote and no ref that `publish:` does not declare; without `--push` it SHALL print those pushes and move no ref. A rerun for a proved commit the handback remote's `main` already contains SHALL import nothing and SHALL push the handback remote's `main` only to the declared refs that do not yet contain the proved commit, and SHALL report `already landed` when none lags.

#### Scenario: a green train lands {#coding-loop/FR-649/S1}
- **GIVEN** `land: [publish: [{"server", ["main", "green"]}, {"origin", ["main"]}]]`, a train commit T one commit ahead of the server's `main`, and a host whose wait on T prints `prepush T passed` and whose ledger holds T's tree
- **WHEN** `mix lagrange.land --prepush T --push` runs
- **THEN** the server's `main` and `green` and the origin's `main` are T, the caller's `_build/prepush.passed` holds a row for T, the caller's branch and status are unchanged, and no worktree of the landing remains

#### Scenario: a red run pushes nothing {#coding-loop/FR-649/S2}
- **GIVEN** a host whose wait on T exits 1 with `prepush T failed with 1`
- **WHEN** `mix lagrange.land --prepush T --push` runs
- **THEN** it exits non-zero naming the failed run, and no remote ref moved

#### Scenario: a rerun is idempotent {#coding-loop/FR-649/S3}
- **GIVEN** the landing of S1 done on the server, and the origin's `main` still at its old value
- **WHEN** `mix lagrange.land --prepush T --push` runs again
- **THEN** it pushes the origin's `main` only, leaves the server's refs as they are, and a third run reports `already landed` and pushes nothing

#### Scenario: main moved under the train {#coding-loop/FR-649/S4}
- **GIVEN** a green run of T and a server `main` that moved to a commit T does not contain
- **WHEN** `mix lagrange.land --prepush T --push` runs
- **THEN** it exits non-zero naming the server's `main` and T, and no remote ref moved

#### Scenario: an undeclared remote gets nothing {#coding-loop/FR-649/S5}
- **GIVEN** the setup of S1 and a third remote `backup` the repository has but `publish:` does not name
- **WHEN** `mix lagrange.land --prepush T --push` runs
- **THEN** `backup` holds none of T, and the landing prints only pushes to `server` and `origin`

### Requirement: `coding-loop/FR-650` - a train is built at least every N hours

With `land: [cadence_hours: N]`, the land queue SHALL be overdue when its oldest entry has waited N hours or more. `mix gatehouse.land status` SHALL print an `overdue:` line naming the oldest entry, its wait in hours and what holds the queue: the live lander, a live owner, or nothing. The watch SHALL start the lander for an overdue queue that nothing holds, however few entries it has, and SHALL open one inbox item for an overdue queue that a lander or owner has held for N hours or more. With no `cadence_hours`, the queue is never overdue.

#### Scenario: a small queue is overdue {#coding-loop/FR-650/S1}
- **GIVEN** `land: [cadence_hours: 6]` and one queue entry queued 7 hours ago, with no lander
- **WHEN** `mix gatehouse.land status` runs
- **THEN** it prints `overdue:` naming that entry, `7h` and `nothing holds it`

#### Scenario: a fresh queue is not overdue {#coding-loop/FR-650/S2}
- **GIVEN** `land: [cadence_hours: 6]` and entries queued 1 and 5 hours ago
- **WHEN** `mix gatehouse.land status` runs
- **THEN** it prints no `overdue:` line

#### Scenario: the watch starts the lander for an overdue queue {#coding-loop/FR-650/S3}
- **GIVEN** `land: [cadence_hours: 6]`, one entry queued 7 hours ago and no lander
- **WHEN** the watch ticks
- **THEN** it starts the lander once, and a tick while that lander lives starts no second one
