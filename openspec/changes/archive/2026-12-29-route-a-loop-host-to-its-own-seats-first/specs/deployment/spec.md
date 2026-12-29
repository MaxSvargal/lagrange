## ADDED Requirements

### Requirement: `deployment/FR-2201` - a fleet row may be both a loop host and a check host, and routes to its own seats first

A fleet row's `role` MAY be the list `[:loop, :check]`; a single `:loop` or `:check` SHALL keep its meaning, and a list that is empty or names another role SHALL be refused on read, naming the row. Such a row SHALL count as a loop row (it may be the git primary, `deployment/FR-2042`) and as a check row (its mirror takes every head, `deployment/FR-1529`, and it gets the workstations' keys, `deployment/FR-484`). `LagrangeHost.Fleet.derive/2` SHALL give it `check_hosts` and seats naming itself first, then each other check host holding one of its products in row order, so its `lagrange-mix` sends a run to another host only on the overflow of `coding-loop/FR-1919`; its `peers` and `known_hosts` SHALL include itself. Its `authorized` SHALL hold one line per client key: `restrict` for itself and for each host that routes heavy runs to it, the `git-shell` command for a host that only forwards to it. A loop row MAY name `checks`, a list of row names; its `check_hosts` and seats SHALL then hold only the check hosts it names, in the same order, and a `checks` that is not a list of names SHALL be refused on read, naming the row. A row of one role SHALL derive as before. `mix host.fleet primary NAME` for a row that already holds `:loop` SHALL keep every row's role.

#### Scenario: a row of both roles routes to its own seats first {#deployment/FR-2201/S1}
- **GIVEN** rows `other` (check: lagrange), `self` (loop and check: lagrange, resher) and `far` (loop: lagrange), `primary: "self"`
- **WHEN** each host's values are derived
- **THEN** `self`'s `check_hosts` are `self` with lagrange and resher, then `other` with lagrange, its seats name `self` then `other` for lagrange and `self` for resher, its known hosts hold its own host key, it forwards lagrange to `other` without a hold, `far` routes to `other` then `self` in row order, and `other` admits `self`'s key with `restrict`

#### Scenario: a row of both roles admits its routers with restrict and a forwarder with git-shell {#deployment/FR-2201/S2}
- **GIVEN** the rows of S1 and `primary: "far"`, so `other` forwards lagrange to `self`
- **WHEN** `self`'s values are derived
- **THEN** its `authorized` is `other`'s key with the `git-shell` command, then its own key and `far`'s key with `restrict`, and it is a target of `far`'s lagrange from `other` and `far`

#### Scenario: a role list outside the two roles is refused {#deployment/FR-2201/S3}
- **GIVEN** a row `self` whose role is `[]`, then `[:loop, :serve]`
- **WHEN** the fleet is read
- **THEN** each is refused naming `self` and its role

#### Scenario: the primary moves to a row of both roles {#deployment/FR-2201/S4}
- **GIVEN** a fleet whose `check` row holds both roles and whose primary is the loop row `dev`
- **WHEN** `mix host.fleet primary check` runs with scripted transfers and converges
- **THEN** `check` is the primary and every row keeps its role

#### Scenario: a loop row's checks keep its routes to the hosts it names {#deployment/FR-2201/S5}
- **GIVEN** the rows of S1 with `checks: ["self"]` on `self` and on `far`
- **WHEN** each host's values are derived
- **THEN** `self` and `far` route only to `self`, `self`'s seats name only itself, `other` admits only `self`'s key, the forwarder of its mirror, and a `checks` that is not a list is refused naming the row
