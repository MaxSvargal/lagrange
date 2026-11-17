## ADDED Requirements

### Requirement: `deployment/FR-425` - the loop host role writes the warm-slot pool into the host profile

The `loop_host` role SHALL write the `slots` key into each account's
`loop_host.exs` beside `lanes`, `weekly_tokens`, `reserve` and
`run_memory`: the account row's `slots` when it names one, else
`lagrange_loop_slots` when set, else the sum of the `turns` of the
account's rows in `lagrange_loop_claude_accounts`, so each checkout of a
converged loop host has the pool of warm slots of `coding-loop/FR-447`.
A row with `slots: 0` SHALL write `slots: 0`. The converge SHALL fail
before it writes the profile when a row's `slots` is not a whole number at
least 0, naming the account and the value.

#### Scenario: the dev1 rows give a pool of 12 {#deployment/FR-425/S1}
- **GIVEN** an account row with no `slots`, no `lagrange_loop_slots`, and accounts `dev1` and `dev2` with `turns: 6` each
- **WHEN** the role renders the account's profile
- **THEN** the file holds `slots: 12`, and `Lagrange.Loop.HostProfile.pool/1` of the loaded profile has `size: 12`

#### Scenario: a row's own value wins, and 0 is kept {#deployment/FR-425/S2}
- **GIVEN** `lagrange_loop_slots: 4`, and two rows with `slots: 8` and `slots: 0`
- **WHEN** the role renders their profiles
- **THEN** the first holds `slots: 8` and the second `slots: 0`

#### Scenario: a bad value fails the converge {#deployment/FR-425/S3}
- **GIVEN** a row with `slots: -1`
- **WHEN** the role runs
- **THEN** it fails naming the account and `-1`, and the existing `loop_host.exs` is unchanged

### Requirement: `deployment/FR-426` - a nightly proof of a repository with no tiers is judged by its prepush

This extends `deployment/FR-295`. `lagrange-prepush --nightly` SHALL run
`mix test.tiers` after the prepush only when the repository's clone
defines that task, read by `mix help test.tiers` exiting 0 in the clone
after the refresh. When it does not, the helper SHALL write the log line
`nightly: <repo> defines no test.tiers; judged by the prepush alone`, SHALL
judge the run by the prepush's exit code alone, and SHALL pass
`tiers=none` to the verdict, so the `green-full` verdict and its row in
`lagrange-green-full` name that no tiers ran. A repository that defines
the task SHALL keep running it as before, and a failing `mix test.tiers`
SHALL still fail the run.

#### Scenario: a repository with no tiers moves green on a green prepush {#deployment/FR-426/S1}

- **GIVEN** a repository marked prepush whose clone defines `prepush` and no `test.tiers`, as RESHER does on 2026-11-18 in design.md, Evidence
- **WHEN** `lagrange-green` proves the main tip with `--nightly` and the prepush passes
- **THEN** `mix test.tiers` is not called, the log holds the no-tiers line, `lagrange-green-full` holds `<sha><TAB>passed`, `green` moves to the tip, `lagrange-green-failed` is not written, and the verdict carries `tiers=none`

#### Scenario: a red prepush still fails with no tiers {#deployment/FR-426/S2}

- **GIVEN** the repository of S1
- **WHEN** the nightly prepush fails
- **THEN** the run fails, `lagrange-green-failed` names the tip, and `green` stays

#### Scenario: a repository with tiers still runs them {#deployment/FR-426/S3}

- **GIVEN** a repository whose clone defines `test.tiers`, and the tiers fail
- **WHEN** the nightly run passes its prepush
- **THEN** `mix test.tiers` runs with `LAGRANGE_TOPOLOGY_CONTAINER=1`, the run fails, and the verdict carries no `tiers=none`
