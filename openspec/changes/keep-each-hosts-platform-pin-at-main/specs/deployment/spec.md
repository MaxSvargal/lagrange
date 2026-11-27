## ADDED Requirements

### Requirement: `deployment/FR-1601` - the converge names how far its pin lags main

`mix host.converge`, in check and in real runs, SHALL read the `main` sha of the remote the `lagrange` entry of
`mix.lock` names with `git ls-remote`, fetching nothing into `deps/`, and SHALL print one `PIN-LAG` row naming the pin,
that `main` sha, the commits the pin is behind it and the commits since the pin that touch
`packages/lagrange_host/priv/ansible`, the roles and the gate scripts. A pin at `main` SHALL give an `ok` row; a lag or a
failed read SHALL give a `warn` row and SHALL NOT fail or stop the converge.

#### Scenario: a lagging pin is named and the converge goes on {#deployment/FR-1601/S1}
- **GIVEN** a host repository whose `mix.lock` pins commit A of a fixture remote whose `main` is three commits ahead, one of them touching `packages/lagrange_host/priv/ansible`
- **WHEN** `mix host.converge --check` runs
- **THEN** it prints `warn PIN-LAG` naming A, the remote's `main`, `3 commits behind` and `1 touch`, the converge runs, and `deps/` holds no new object

#### Scenario: a pin at main is ok {#deployment/FR-1601/S2}
- **GIVEN** the repository of S1 pinned at the remote's `main`
- **WHEN** `mix host.converge` runs
- **THEN** it prints `ok PIN-LAG` naming the pin as `main`

#### Scenario: an unreadable remote never blocks a converge {#deployment/FR-1601/S3}
- **GIVEN** a repository whose pin names a remote that cannot be read
- **WHEN** `mix host.converge` runs
- **THEN** it prints a `warn PIN-LAG` row naming the error and the converge runs and exits 0

### Requirement: `deployment/FR-1602` - `--follow-main` moves the pin to main before the converge

`mix host.converge --follow-main` SHALL, before any playbook runs, move the `lagrange` pin to the `main` sha of
`deployment/FR-1601`, by the pin's ref in the root `mix.exs` and `mix deps.update lagrange` only, SHALL print the old and
the new pin and that the commit is the caller's, and SHALL then converge from the moved pin. It SHALL commit nothing. A
failed read or update SHALL restore `mix.exs` and `mix.lock` and fail naming the step; `--follow-main` with `--lagrange
REF` or `LAGRANGE_PATH` set SHALL be refused.

#### Scenario: the pin follows main {#deployment/FR-1602/S1}
- **GIVEN** the repository of `deployment/FR-1601/S1`
- **WHEN** `mix host.converge --check --follow-main` runs
- **THEN** `mix.exs` names the remote's `main`, `mix deps.update lagrange` ran once in the repository, the output names A and `main`, the converge ran without the flag, and the repository has no new commit

#### Scenario: a failed update restores the pin {#deployment/FR-1602/S2}
- **GIVEN** the repository of S1 where `mix deps.update lagrange` exits 1
- **WHEN** `mix host.converge --follow-main` runs
- **THEN** it fails naming `deps.update`, `mix.exs` and `mix.lock` are byte for byte what they were, and no converge ran

### Requirement: `deployment/FR-1603` - the deployed gate scripts carry the commit that wrote them

The `loop_host` role SHALL write the converged Lagrange commit into `lagrange-gate.stamp` in the directory of the
deployed `lagrange-lane-gate`, in the converge that copies the gate scripts. `lagrange-lane-gate` SHALL print that commit
and the stamp's path in its usage and in its `heavy seat` report, and SHALL say `no stamp` when the file is missing.

#### Scenario: the role writes the stamp beside the scripts {#deployment/FR-1603/S1}
- **GIVEN** the `loop_host` role's checkouts tasks
- **WHEN** they are read
- **THEN** the task after the lane-gate copy writes `commit {{ lagrange_source.commit }}` to `lagrange_loop_gate_stamp`, which defaults beside `lagrange_loop_lane_gate`, only when `lagrange_source` is defined and with no `always` tag

#### Scenario: the usage and the seat report name the commit {#deployment/FR-1603/S2}
- **GIVEN** a stamp holding `commit c0ffee1`
- **WHEN** `lagrange-lane-gate` runs with no argument, and `lagrange-lane-gate REPO heavy seat` runs
- **THEN** both outputs name `scripts of lagrange c0ffee1`

#### Scenario: a missing stamp is named {#deployment/FR-1603/S3}
- **GIVEN** no stamp file
- **WHEN** `lagrange-lane-gate` runs with no argument
- **THEN** its usage names `no stamp at` and the path

### Requirement: `deployment/FR-1604` - the host canary reports a host whose gate scripts drift from main

Each `lagrange-canary` run of a landing whose tree holds `packages/lagrange_host/priv/ansible` SHALL read the stamp of
`deployment/FR-1603` of its own host and of each check host it gates on, and SHALL report `DRIFT` for each host whose
stamp is behind the landed commit by a commit touching `packages/lagrange_host/priv/ansible` that was committed over 2 h
before, or that has no stamp, in its output, its log and the `note` of its `canary` row, without changing the row's
status. A host it cannot read SHALL be named as unknown and not counted.

#### Scenario: a touching commit older than 2 h is drift {#deployment/FR-1604/S1}
- **GIVEN** a mirror whose landed commit is two commits past a host's stamp, one touching `packages/lagrange_host/priv/ansible` and committed 3 h ago
- **WHEN** the canary runs for that landing
- **THEN** its output names `DRIFT` with the host, the stamp and the landed commit, and its row's `note` names `drift:` and the host, with the status the products give

#### Scenario: no touching commit, or a recent one, is no drift {#deployment/FR-1604/S2}
- **GIVEN** a stamp behind the landed commit only by commits outside that path, or by a touching commit of 30 minutes ago
- **WHEN** the canary runs
- **THEN** it reports no `DRIFT`

#### Scenario: a check host is read through its usage {#deployment/FR-1604/S3}
- **GIVEN** a check host whose `lagrange-lane-gate` usage names a stamp behind by a touching commit of 3 h ago, and one that cannot be reached
- **WHEN** the canary runs
- **THEN** it reports `DRIFT` for the first and names the second as unknown
