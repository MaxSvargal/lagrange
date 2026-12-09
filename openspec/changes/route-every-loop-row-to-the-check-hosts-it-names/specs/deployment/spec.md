## ADDED Requirements

### Requirement: `deployment/FR-2234` - every loop row names the check hosts it routes to

A fleet row holding `:loop` SHALL carry `checks`, a non-empty list of row
names, each a row holding `:check` that shares at least one product with
it; a dual row MAY name itself. The fleet read SHALL refuse a loop row
without `checks`, with an empty list, or naming a row that is missing, is
not a check row or shares none of its products, naming the row, the bad
entry and the line to add. `LagrangeHost.Fleet.derive/2` SHALL give a loop
row seats and `check_hosts` from its `checks` alone, in their order, and a
check row's `authorized` SHALL hold a router's key only when that router
names it; a shared product alone SHALL create no route.

#### Scenario: a loop row without checks is refused {#deployment/FR-2234/S1}
- **GIVEN** a fleet with rows `gate` (check: lagrange) and `loop` (loop: lagrange) and no `checks` on `loop`, then `checks: []`
- **WHEN** the fleet is read
- **THEN** each read is refused naming `loop` and the `checks:` line to add

#### Scenario: checks naming a row that cannot serve it is refused {#deployment/FR-2234/S2}
- **GIVEN** a loop row `loop` (lagrange) whose `checks` names `missing`, then the loop row `other`, then the check row `far` that holds only resher
- **WHEN** the fleet is read
- **THEN** each read is refused naming `loop` and the entry

#### Scenario: a shared product creates no route {#deployment/FR-2234/S3}
- **GIVEN** rows `gate-217` (check: axonn, lagrange), `dev1` (check: lagrange) and `loop-217` (loop: axonn, lagrange) with `checks: ["gate-217"]`
- **WHEN** each host's values are derived
- **THEN** `loop-217`'s `check_hosts` and seats name only `gate-217`, and `dev1`'s `authorized` holds no key of `loop-217`

### Requirement: `deployment/FR-2235` - the fleet refuses a route or forward to a host a product forbids

A fleet MAY carry `forbidden`, a map from product to a list of entries,
each a row's `name` or `ssh`. The fleet read SHALL refuse an entry that is
not a string and a loop row whose `checks` names a host forbidden for one
of its products, naming the row, the product and the entry.
`LagrangeHost.Fleet.derive/2` for any host, and so `mix host.converge`,
SHALL refuse when a value it derives would join a forbidden host to that
product: a seat or check host for the product, a forward or forward
target of the product's mirror, or an authorized key of a client routing
or forwarding the product. The refusal SHALL name the product, the host,
the derived key and `forbidden` as the rule; nothing is written.

#### Scenario: checks naming a forbidden host is refused on read {#deployment/FR-2235/S1}
- **GIVEN** `forbidden: %{"axonn" => ["dev1"]}` and a loop row `loop-217` (axonn) with `checks: ["dev1"]`
- **WHEN** the fleet is read
- **THEN** it is refused naming `loop-217`, `axonn` and `dev1`

#### Scenario: a forbidden forward target stops the converge {#deployment/FR-2235/S2}
- **GIVEN** `forbidden: %{"lagrange" => ["dev1@130.0.0.1"]}`, a primary `loop-217` and a row `dev1` with `ssh: "dev1@130.0.0.1"`, both holding lagrange, so `dev1` follows `loop-217` in lagrange's chain
- **WHEN** `mix host.converge loop-217` runs with a scripted playbook
- **THEN** it exits non-zero naming `lagrange`, `dev1@130.0.0.1` and `forwards`, and the playbook never runs

#### Scenario: a fleet with no forbidden host derives as before {#deployment/FR-2235/S3}
- **GIVEN** the fleets of the existing derive tests with `checks` added to each loop row and `forbidden: %{}`
- **WHEN** each host's values are derived
- **THEN** every value equals the value derived before this change
