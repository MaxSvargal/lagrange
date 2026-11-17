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
