## ADDED Requirements

### Requirement: `deployment/FR-099` — host names carry the framework's or the product's name

Every host role variable, host script variable and host-wide file the
framework ships SHALL be named `lagrange_*`, `LAGRANGE_*` or `lagrange-*`,
and every per-product host resource SHALL derive its name from
`lagrange_product`. Until 2026-12-31 an inventory variable or script
variable under its old `axonn` name SHALL still be read when its new name
is unset, with one deprecation line naming the new key.

#### Scenario: an inventory under the old names still converges {#deployment/FR-099/S1}
- **WHEN** a generated playbook runs over an inventory that sets `axonn_release_name` and no `lagrange_release_name`
- **THEN** the roles read the product from it and the run prints one line naming `lagrange_release_name` and `mix lagrange.upgrade`

#### Scenario: a second product's host names no other product {#deployment/FR-099/S2}
- **WHEN** the role defaults and templates render for `lagrange_product: reelsberry`
- **THEN** no rendered unit, path, account or variable says `axonn`

#### Scenario: a host script reads its old variable for the window {#deployment/FR-099/S3}
- **WHEN** a host script runs with `AXONN_ROOT` set and `LAGRANGE_ROOT` unset
- **THEN** it uses that root and prints one line naming `LAGRANGE_ROOT`
