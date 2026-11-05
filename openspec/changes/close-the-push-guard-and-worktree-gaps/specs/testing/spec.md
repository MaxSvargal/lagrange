## ADDED Requirements

### Requirement: `testing/FR-1063` - a canary result is reused only for the range it measured

The `canary` step's recorded outcome SHALL be reused only when the
pushed range's base commit, its head commit and every canary product's
fetched head are the ones the outcome was recorded for. A change in any
of them SHALL run the step again.

#### Scenario: the base moved {#testing/FR-1063/S1}
- **GIVEN** a recorded `canary` pass for base B1, head H and product heads P
- **WHEN** `origin/main` moves so the range's base is B2, with H and P unchanged, and `mix prepush` runs
- **THEN** the `canary` step runs again and its outcome is recorded for B2

#### Scenario: nothing moved {#testing/FR-1063/S2}
- **GIVEN** the recorded pass of S1
- **WHEN** `mix prepush` runs with base B1, head H and product heads P
- **THEN** the step's recorded pass is reused and no product is fetched

### Requirement: `testing/FR-1064` - the canary reads a product's own Mix projects

The removed-package check SHALL read a product's root `mix.exs` and, when
the root project declares `apps_path`, each `<apps_path>/*/mix.exs`, and
no other `mix.exs` file. It SHALL NOT select or skip files by the names
of the directories that hold them.

#### Scenario: an umbrella app whose name starts with test {#testing/FR-1064/S1}
- **GIVEN** a canary product with `apps_path: "apps"` whose `apps/testkit/mix.exs` lists a package the pushed range removes
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming `apps/testkit/mix.exs` and its line

#### Scenario: a fixture project is not the product {#testing/FR-1064/S2}
- **GIVEN** a canary product whose only mention of a removed package is in `fixtures/old/mix.exs`, outside its root project and its `apps_path`
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

### Requirement: `testing/FR-1065` - one gate run fetches each product once

Within one gate run, the removed-package check and the canary build SHALL
read the same fetched checkout of each canary product, fetched once.

#### Scenario: a push that removes a package {#testing/FR-1065/S1}
- **GIVEN** a pushed range that removes a package no product names, and two canary products
- **WHEN** `mix prepush` runs the `canary` step with the build on
- **THEN** each product's remote is fetched exactly once

### Requirement: `testing/FR-1066` - a package changed when the range touches a file it ships

For the Breaking report of `testing/FR-1044`, a package SHALL count as
changed when the pushed range touches a file it ships: a path its
`mix.exs` lists under `package: [files:]` when it declares one, and
otherwise its `lib/`, `priv/`, `config/` or `mix.exs`. A range touching
only its tests or docs SHALL NOT count.

#### Scenario: a config change {#testing/FR-1066/S1}
- **GIVEN** a pushed range that changes only `packages/p/config/config.exs`, no Breaking line in `packages/p/CHANGELOG.md`, and a failing canary product
- **WHEN** the canary runs
- **THEN** its report names `p` as missing a Breaking entry

#### Scenario: a declared asset {#testing/FR-1066/S2}
- **GIVEN** a package whose `mix.exs` lists `assets` under `package: [files:]`, and a range that changes only `assets/app.css` in it, with a failing canary product
- **WHEN** the canary runs
- **THEN** its report names the package as missing a Breaking entry

#### Scenario: tests only {#testing/FR-1066/S3}
- **GIVEN** a range that changes only `packages/p/test/p_test.exs`, and a failing canary product
- **WHEN** the canary runs
- **THEN** its report names no missing entry for `p`

### Requirement: `testing/FR-1067` - a session's background preparation outlives the hook

The steps the `SessionStart` hook of `testing/FR-1003` leaves running in
the background SHALL run in a new session and process group of their
own, so a hang-up or a termination sent to the hook's process group SHALL
NOT stop them. They SHALL still write the log and, when they pass, the
stamp.

#### Scenario: the hook's group is terminated {#testing/FR-1067/S1}
- **GIVEN** a `mix compile` that outlasts the hook's wait
- **WHEN** the hook returns and `SIGHUP` then `SIGTERM` are sent to the hook's process group
- **THEN** the background steps finish, and the stamp appears

### Requirement: `testing/FR-1068` - a worktree with no deps is prepared by the run that needs it

When a gate run starts in a linked worktree whose `deps/` is missing or
empty, the preparation of `testing/FR-1045` SHALL run before the root
Mix project is loaded, so the run proceeds with no command typed first.
A preparation that fails SHALL end the run naming the worktree and the
failed command.

#### Scenario: a fresh worktree with no deps {#testing/FR-1068/S1}
- **GIVEN** a linked worktree with no `deps/` directory and a main checkout whose `deps/` matches the lock
- **WHEN** `mix precommit` runs in the worktree
- **THEN** `deps/` holds the lock's deps and the run reaches its first gate step, with no `Unchecked dependencies` error

### Requirement: `testing/FR-1069` - the preparation stamp names the steps it covers

The stamp of `testing/FR-1003` SHALL hold, besides the lock's hash and
the env, the names of the preparation steps that passed for that lock. A
reader SHALL skip only the steps the stamp names. The lane preparation of
`testing/FR-1045` SHALL record only `deps.get`.

#### Scenario: a stamp from the lane preparation {#testing/FR-1069/S1}
- **GIVEN** a worktree whose stamp was written by the lane preparation after `mix deps.get` alone
- **WHEN** a session opens there
- **THEN** the hook runs `mix compile` and `mix gatehouse.githooks`, and not `mix deps.get`, and the stamp then names all three steps

#### Scenario: a full stamp {#testing/FR-1069/S2}
- **GIVEN** a stamp naming `deps.get`, `compile` and `gatehouse.githooks` for the current lock and env
- **WHEN** a session opens
- **THEN** `mix gatehouse.githooks` is the only `mix` command the hook runs
