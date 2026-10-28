## ADDED Requirements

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
- **WHEN** a host with today's `axonn-*` host-wide units and scripts converges, and then converges again
- **THEN** after the first run only the `lagrange-*` units are enabled and each old script name links to its new one
- **AND** the second run reports no change
