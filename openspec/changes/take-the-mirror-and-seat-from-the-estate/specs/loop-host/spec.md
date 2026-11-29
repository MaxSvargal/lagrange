## ADDED Requirements

### Requirement: `deployment/FR-466` - `lagrange-loop REPO` runs the loop CLI as the loop does

The `loop_host` role SHALL write, for each loop repository on the host,
`/etc/lagrange/loop/<REPO>.env` holding `MIX_ENV`, `PATH` and
`LAGRANGE_LOOP_HOST` as `KEY=VALUE` lines, owner root, mode 0644, and the
repository's loop unit SHALL read it through `EnvironmentFile=` in place of
its `Environment=` lines for those keys. The role SHALL install
`/usr/local/bin/lagrange-loop`, which for `lagrange-loop REPO [ARGS...]`
SHALL read the host copy `/etc/lagrange/platform.exs` for the loop owner
and the loop directory, load `/etc/lagrange/loop/REPO.env`, change into
`LOOPS/REPO`, and run `mix lagrange.loop ARGS...` as the loop owner through
`lagrange-as`, passing its exit code; with no ARGS it SHALL run `status`.
An undeclared REPO, or one with no environment file, SHALL exit 2 naming
the declared loop repositories and write nothing. A second converge SHALL
change nothing. `mix lagrange.platform check` SHALL print `cli:HOST`:
`fail` naming what is missing when the host lacks the wrapper or an
environment file of a declared loop repository, with `mix host.converge`
as the next step; `warn` naming the key when a unit's `Environment=` sets
a key the file also sets; else `ok`.

#### Scenario: the wrapper runs with the unit's environment {#deployment/FR-466/S1}
- **GIVEN** a temporary root holding a host copy declaring loop repository `shop` with loop owner `op` and loops `TMP/loops`, `TMP/etc/lagrange/loop/shop.env` with `MIX_ENV=dev`, a stub `lagrange-as` that runs its command as the caller, and a stub `mix` that prints its arguments, its directory and `MIX_ENV`
- **WHEN** `lagrange-loop shop` runs, then `lagrange-loop shop inbox --json`
- **THEN** the first prints `lagrange.loop status`, `TMP/loops/shop` and `dev`; the second prints `lagrange.loop inbox --json`; both exit with the stub's code

#### Scenario: an undeclared repository {#deployment/FR-466/S2}
- **GIVEN** the root of S1
- **WHEN** `lagrange-loop nope` runs
- **THEN** it exits 2 naming `shop`, and the stub `mix` was not called

#### Scenario: the unit and the wrapper share one file {#deployment/FR-466/S3}
- **GIVEN** the role's variables for loop repository `shop`
- **WHEN** the unit template and the role's tasks are rendered twice
- **THEN** the unit holds `EnvironmentFile=/etc/lagrange/loop/shop.env` and no `Environment=` line for `MIX_ENV`, `PATH` or `LAGRANGE_LOOP_HOST`, one task writes the file with mode `0644`, and the second render changes nothing

#### Scenario: the check finds a missing wrapper {#deployment/FR-466/S4}
- **GIVEN** a host report with the environment file of `shop` and no `/usr/local/bin/lagrange-loop`
- **WHEN** `mix lagrange.platform check` runs
- **THEN** it prints `fail cli:dev` naming `lagrange-loop` with `mix host.converge` as its next step
