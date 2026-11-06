## ADDED Requirements

### Requirement: `deployment/FR-245` - the host's converge sets up the capacity ledger from the host repo

The host's converge SHALL create the capacity database on the host's
platform cluster, one login role per tenant whose row has a `loop:`
block with its password in that tenant's environment file, the provider
rows with their grants, and each tenant's priority and bounds, from the
host repo. It SHALL write, for each provider with an account, a sudo
rule that lets each granted tenant's loop account run the turn script as
that account, checked with `visudo -cf`, and SHALL write each tenant's
profile values `tenant`, `ledger` and no provider credential. It SHALL
count the ledger roles' connections in the cluster's connection budget
(`deployment/FR-205`). It SHALL refuse, before any change, a grant
naming an undeclared tenant or a provider account absent on the
machine, naming it.

#### Scenario: two tenants, one provider {#deployment/FR-245/S1}
- **GIVEN** tenants `shop` and `blog` with `loop:` blocks, and a provider `claude-a` with account `claude-a` granted to both
- **WHEN** the host's converge renders it
- **THEN** the capacity database holds `claude-a` granted to both, each tenant has its own role and `ledger` value, the sudo drop-in lets `shop-loop` and `blog-loop` run the turn script as `claude-a` and passes `visudo -cf`, and no rendered file holds a CLI credential

#### Scenario: an undeclared tenant {#deployment/FR-245/S2}
- **GIVEN** a provider granted to `wiki`, which has no tenant row
- **WHEN** the host's converge runs
- **THEN** it refuses naming `wiki` before any change

#### Scenario: an absent account {#deployment/FR-245/S3}
- **GIVEN** a provider with account `codex-a`, absent on the machine
- **WHEN** the host's converge runs
- **THEN** it refuses naming `codex-a` before any change

#### Scenario: the connection budget {#deployment/FR-245/S4}
- **GIVEN** a cluster whose `max_connections` fits the tenants' pools but not the pools plus 2 ledger connections per tenant
- **WHEN** the host's converge runs
- **THEN** it refuses naming the budget, with the ledger roles in its sum
