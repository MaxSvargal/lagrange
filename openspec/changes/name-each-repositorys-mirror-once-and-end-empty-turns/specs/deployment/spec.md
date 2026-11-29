## ADDED Requirements

### Requirement: `deployment/FR-557` - the fleet names each product's loop mirror once

A fleet row of `deployment/FR-478` MAY hold `loops:`, the products whose
loop runs on that host; a `loop` row without it SHALL run every product it
holds and a `check` row none. A fleet in which a product held by any row
has no loop row or more than one SHALL be refused, naming the product and
the rows. `LagrangeHost.Fleet.derive/2` SHALL add `mirrors`: for each
product the host holds, `:loop` when the host runs its loop, else the loop
row's `<ssh>:/srv/git/<product>.git`. `mix host.fleet mirrors [--json]`
SHALL print one row per product with its loop host, mirror URL and forward
chain. The loop host role SHALL write the host's `mirrors` to
`/etc/lagrange/mirrors`, one line per product.

#### Scenario: two loop rows for one product are refused {#deployment/FR-557/S1}
- **GIVEN** rows `dev1` (loop, `dev1@130.17.17.61`, lagrange and resher) and `loop217` (loop, `loop@217.194.148.240`, lagrange), neither with `loops:`
- **WHEN** the fleet is read
- **THEN** it is refused naming lagrange, `dev1` and `loop217`

#### Scenario: the registry names the loop's mirror {#deployment/FR-557/S2}
- **GIVEN** the same rows with `loop217` holding `loops: []`
- **WHEN** `mix host.fleet mirrors --json` runs and each host's values are derived
- **THEN** lagrange's row names loop host `dev1` and `dev1@130.17.17.61:/srv/git/lagrange.git`, `dev1`'s mirrors read `:loop` for both products, and `loop217`'s read that URL for lagrange

#### Scenario: the role writes the registry {#deployment/FR-557/S3}
- **GIVEN** the derived values of `loop217` from S2
- **WHEN** the role's mirrors task is rendered
- **THEN** `/etc/lagrange/mirrors` holds the line `lagrange dev1@130.17.17.61:/srv/git/lagrange.git`
