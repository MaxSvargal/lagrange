## ADDED Requirements

### Requirement: `platform/FR-315` - an upgrade applies the upgraders' renames before it compiles the product

Before it runs the upgraders, `mix lagrange.upgrade` SHALL rewrite, as text over the product's sources and config, each module rename the new ref's upgraders declare, so that a product whose compile breaks only on those renames compiles at the new ref. The upgraders SHALL then run as before, and a rename already applied SHALL change nothing.

#### Scenario: a product naming a renamed web kit module upgrades in one run {#platform/FR-315/S1}
- **GIVEN** a product at the old ref whose router imports `LagrangeWeb.Shell.Router`
- **WHEN** `mix lagrange.upgrade` moves it to a ref where that module is `LagrangeWeb.Router`
- **THEN** every upgrader step reports ok and the router imports `LagrangeWeb.Router`

### Requirement: `platform/FR-316` - a remote gate rerun keeps a step's name whole

A precommit step rerun on another seat SHALL receive its step name as one argument, a name with a space included.

#### Scenario: the encapsulated libraries step reruns by its name {#platform/FR-316/S1}
- **GIVEN** the `encapsulated libraries` step failed on the first seat
- **WHEN** it is rerun on a remote seat
- **THEN** the remote seat runs that step and does not report `no step "encapsulated"`
