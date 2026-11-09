## ADDED Requirements

### Requirement: `deployment/FR-288` — package roles name no product's old units

No package role, scenario or test SHALL name a product's pre-rename unit or link. A product that needs its own old names removed SHALL do so in a product role, once, recorded by a marker it writes.

#### Scenario: the old-name rows are gone {#deployment/FR-288/S1}
- **GIVEN** `ops/baselines/old_names.tsv`
- **WHEN** it is read
- **THEN** no row names a file under `packages/lagrange_host/priv/ansible/roles/` with the reason "the old-name links and units a converge removes"

## MODIFIED Requirements

### Requirement: `deployment/FR-093` — host resources are named per product

Every per-product host resource SHALL derive its name from the product's
name: its database and role, OS user and group, install, config, state and
storage directories, units, slice, env file and Erlang node names. Host-wide
resources SHALL carry the framework's name. A host's existing product SHALL converge with no
change to its derived names.

#### Scenario: the production host is unchanged {#deployment/FR-093/S1}

- **WHEN** the role tests converge an inventory with `lagrange_product: axonn`
- **THEN** the role, database, user, paths, units, slice and env file equal today's `axonn` names

#### Scenario: a second product gets its own names {#deployment/FR-093/S2}

- **WHEN** an inventory adds `lagrange_product: reelsberry` with its own port base
- **THEN** its role is `reelsberry_app`, its env file `/etc/reelsberry/reelsberry.env`, its nodes `reelsberry_<slot>@127.0.0.1`

#### Scenario: a host-wide rename leaves one unit and converges again cleanly {#deployment/FR-093/S3}

- **WHEN** a host with an owner and a guest product converges, and then converges again
- **THEN** only the `lagrange-*` host-wide units and the guest's own units are enabled, and the guest's helper and status reader are files of its own
- **AND** the second run reports no change
