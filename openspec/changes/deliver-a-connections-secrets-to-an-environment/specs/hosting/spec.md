## ADDED Requirements

### Requirement: `sandbox/FR-1572` - a connection's secrets reach an environment under the provider's names

For each default active connection of a project's organization whose
provider declares environment names, the platform SHALL write those
variables into each of the project's environments. A project secret of
the same name SHALL win over the connection's value.

#### Scenario: a payment connection's key reaches production {#sandbox/FR-1572/S1}
- **GIVEN** an organization with a default active Stripe connection, and its project's production environment
- **WHEN** the environment's file is written
- **THEN** it holds `STRIPE_SECRET_KEY` and `STRIPE_PUBLISHABLE_KEY` from the connection's live set

#### Scenario: a typed secret wins {#sandbox/FR-1572/S2}
- **GIVEN** the connection of S1 and a project secret `STRIPE_PUBLISHABLE_KEY`
- **WHEN** the file is written
- **THEN** `STRIPE_PUBLISHABLE_KEY` holds the typed value, and `STRIPE_SECRET_KEY` the connection's

### Requirement: `sandbox/FR-1573` - a sandbox holds test-mode secrets only

A sandbox environment SHALL receive a connection's test set, and SHALL
NOT receive any value its provider recognises as live, whatever its
source; a dropped value SHALL be logged by variable name only. A
staging or production environment SHALL receive the live set. When the
provider has no test mode or the connection no test set, a sandbox
SHALL receive the fake provider's variables.

#### Scenario: a sandbox gets the test key {#sandbox/FR-1573/S1}
- **GIVEN** the Stripe connection of `sandbox/FR-1572/S1` with a test set
- **WHEN** the project's sandbox file is written
- **THEN** `STRIPE_SECRET_KEY` holds the test key

#### Scenario: staging gets the live key {#sandbox/FR-1573/S2}
- **WHEN** the project's staging file is written
- **THEN** `STRIPE_SECRET_KEY` holds the live key

#### Scenario: a typed live key never reaches a sandbox {#sandbox/FR-1573/S3}
- **GIVEN** a project secret `STRIPE_SECRET_KEY` holding a live key, and a connection with no test set
- **WHEN** the sandbox file is written
- **THEN** it holds the fake provider's variables and not the live key
- **AND** the log names `STRIPE_SECRET_KEY` and no value
