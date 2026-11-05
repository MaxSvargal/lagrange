## ADDED Requirements

### Requirement: `hosting/FR-007` - the sandboxes behaviour ships its test double

`lagrange_hosting` SHALL ship `Lagrange.Hosting.Sandboxes.Fake` under
`dev/fakes`, compiled in `:dev` and `:test` only. It SHALL implement every
callback of `Lagrange.Hosting.Sandboxes`. `fail_next_releases/3` SHALL make
that many following `release/1` calls for the ref return
`{:error, reason}`, then succeed; `:infinity` SHALL never succeed.
`running?/1` SHALL answer `false` only after a release succeeded. It SHALL
keep the `Lagrange.Fake` contract: its state belongs to the test process
that set it and to the processes whose `$callers` lead back to it.

#### Scenario: releases fail then succeed {#hosting/FR-007/S1}
- **GIVEN** the double configured and `fail_next_releases("sbx-1", 2, :boom)`
- **WHEN** `release("sbx-1")` is called three times
- **THEN** the first two return `{:error, :boom}` and the third `:ok`

#### Scenario: another test does not see the failure {#hosting/FR-007/S2}
- **GIVEN** one async test set `fail_next_releases("sbx-1", :infinity, :boom)`
- **WHEN** a second async test calls `release("sbx-1")`
- **THEN** it returns `:ok`
