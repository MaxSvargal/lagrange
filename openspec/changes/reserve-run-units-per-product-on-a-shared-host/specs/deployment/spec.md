## ADDED Requirements

### Requirement: `deployment/FR-427` - the loop host role writes each repository's reserve

A `lagrange_loop_repos` row MAY carry `reserve_runs`, a non-negative
integer. The `loop_host` role SHALL write the rows that carry one into the
account's host profile as `reserve_runs: %{"<checkout>" => N}`, the
checkout named as `lagrange_loop_checkout_repos` names it, and SHALL write
no `reserve_runs` when no row carries one. A converge whose reserves add up
to more than the `turns` it sets for the account (`deployment/FR-375`)
SHALL stop before writing the profile, naming the sum and the turns. A
second converge with the same rows SHALL change nothing.

#### Scenario: one reserve {#deployment/FR-427/S1}
- **GIVEN** an account whose accounts add up to `turns` 12 and repos rows `lagrange` and `resher`, `resher` with `reserve_runs: 3`
- **WHEN** the role converges
- **THEN** the profile holds `reserve_runs: %{"resher" => 3}`, and a second converge reports no change

#### Scenario: reserves over the turns {#deployment/FR-427/S2}
- **GIVEN** `turns` 4 and two rows with `reserve_runs` 3 and 2
- **WHEN** the role converges
- **THEN** it stops naming reserves 5 over turns 4, and the profile is unchanged

#### Scenario: no reserve {#deployment/FR-427/S3}
- **GIVEN** no row with `reserve_runs`
- **WHEN** the role converges
- **THEN** the profile holds no `reserve_runs` key
