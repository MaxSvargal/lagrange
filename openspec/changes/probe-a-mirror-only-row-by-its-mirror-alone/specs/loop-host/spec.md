## ADDED Requirements

### Requirement: `deployment/FR-566` - a mirror-only repository row is probed by its mirror alone

The loop probe (`mix host.probe --loop`, and the probe that ends `mix host.converge` on a loop host) SHALL read a `lagrange_loop_repos` row with `checkout: false` by its `mirror` item alone. It SHALL print no `clone`, `skill` or `unit` item for that row, so no `fail` or `warn` row names a checkout, a skill or a loop unit that `deployment/FR-305` says the row never has. A row with no `checkout` key or with `checkout: true` SHALL be probed with all four items as before.

#### Scenario: a mirror-only row has its mirror row and no other {#deployment/FR-566/S1}
- **GIVEN** rows `lagrange` and `ash_sdui`, the second with `checkout: false` and no directory under the account's loops
- **WHEN** `mix host.probe --loop` runs
- **THEN** the output holds `mirror:ash_sdui` and none of `clone:ash_sdui`, `skill:ash_sdui` or `unit:ash_sdui`, the rows of `lagrange` are unchanged, and the command ends with status 0

#### Scenario: a checked-out row is still probed in full {#deployment/FR-566/S2}
- **GIVEN** rows `lagrange` with no `checkout` key and a second row with `checkout: true`, the second with no directory
- **WHEN** `mix host.probe --loop` runs
- **THEN** the output holds `fail dev1:clone:` for the second row and its `unit` row, as before
