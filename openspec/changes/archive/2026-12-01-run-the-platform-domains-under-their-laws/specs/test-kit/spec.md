## ADDED Requirements

### Requirement: `testing/FR-1636` - every platform domain runs under its laws

`LagrangeTestKit.start_platform/1` SHALL mount the derived suites after `start/1` as `start/0` does (`testing/FR-1621`), reading `derived:`, `reason:` and `app:` from `config :lagrange_test_kit, LagrangeTestKit`.

Each of `lagrange_kernel`, `lagrange_engine`, `lagrange_hosting`, `lagrange_billing`, `lagrange_observability`, `lagrange_storage` and `lagrange_model_access` SHALL start ExUnit through `LagrangeTestKit.start/0` (`testing/FR-1620`) or, for a package with a platform product, `LagrangeTestKit.start_platform/1`, with the options that are data in its `config/test.exs`, SHALL mount the derived suites and laws of every domain its `ash_domains` names (`testing/FR-1621`), and its precommit step SHALL run `mix lagrange_test_kit.inventory` in gate mode over those domains (`testing/FR-1268`). A package SHALL NOT delete a hand-written test under this requirement.

#### Scenario: a platform package runs its domains' laws {#testing/FR-1636/S1}
- **GIVEN** `lagrange_billing` with its test helper reduced to one `LagrangeTestKit.start_platform/1` call holding only the options that need code, its other options in `config/test.exs`, and its `derived_examples_test.exs` of `verification/FR-1233/S2` kept
- **WHEN** `mix test` runs in the package
- **THEN** the run reports derived examples for each resource of `Lagrange.Billing`, each subject key once (`testing/FR-1621/S2`), and `mix lagrange_test_kit.inventory` in gate mode exits 0

#### Scenario: a fault in a platform resource is caught by a derived example {#testing/FR-1636/S2}
- **GIVEN** the package of S1 with the policy of one `Lagrange.Billing` resource removed
- **WHEN** `mix test` runs in the package
- **THEN** a derived access example fails naming that resource

#### Scenario: a new domain is covered with no test edit {#testing/FR-1636/S3}
- **GIVEN** a fixture package on the same config whose `ash_domains` gains a second domain with one resource
- **WHEN** `mix test` runs
- **THEN** derived examples of the new domain's resource run, and no test file of the fixture was changed

### Requirement: `testing/FR-1637` - a source rule keeps the platform's domains under their laws

`Ops.Gates.SourceRules.PlatformLaws` SHALL report a finding for a package under `packages/*` whose config names `ash_domains` when its `config :lagrange_test_kit, LagrangeTestKit` says `derived: false` without a `reason:`, or drops a domain from the mounted suites without a `reason:`, naming the package, the domain and the config line. A `reason:` SHALL turn the finding into an advisory line that names it. The rule SHALL run with the other source rules on every diff.

#### Scenario: suites turned off with no reason {#testing/FR-1637/S1}
- **GIVEN** a fixture package with `ash_domains: [Fixture.Domain]` and `derived: false` in its test config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports a finding naming the package, `Fixture.Domain` and the config line

#### Scenario: a reason makes it advisory {#testing/FR-1637/S2}
- **GIVEN** the fixture of S1 with `derived: false, reason: "generator fixtures only"`
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports no failing finding and one advisory line quoting the reason

#### Scenario: a package with no domains is not checked {#testing/FR-1637/S3}
- **GIVEN** a fixture package with no `ash_domains` and no kit config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports nothing for it

#### Scenario: a domain dropped with no reason {#testing/FR-1637/S4}
- **GIVEN** a fixture package with `ash_domains: [Fixture.Domain, Fixture.Other]` and `domains: [except: [Fixture.Other]]` with no `reason:` in its test config
- **WHEN** the source rules run
- **THEN** `PlatformLaws` reports a finding naming the package, `Fixture.Other` and the config line, and none for `Fixture.Domain`
