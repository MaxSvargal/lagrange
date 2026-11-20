## MODIFIED Requirements

### Requirement: `testing/FR-1043` - a push to main that removes a package a product still names is refused

Before a push to main, when the pushed range deletes or renames a
directory under `packages/`, the gate SHALL read the `mix.exs` files of
each product in the canary file and SHALL refuse the push when one of
them names the removed package as a dependency. The refusal SHALL name
the product, the file and line, the package and the commit that removed
it. The check SHALL read the products' dependency lists without
building them: it SHALL fetch each product's sources, parse its `mix.exs`
files, and run no `mix` command, compile and test in a product. A product
that cannot be fetched SHALL be reported as unchecked and SHALL NOT refuse
the push. A range that removes no package SHALL skip the check.

#### Scenario: a removed package a product still names {#testing/FR-1043/S1}
- **GIVEN** a pushed range whose commit deletes `packages/lagrange_platform`, and a canary product whose `apps/app/mix.exs` lists `{:lagrange_platform, ...}`
- **WHEN** the pre-push to main runs
- **THEN** the push is refused naming the product, `apps/app/mix.exs` and its line, `lagrange_platform` and the commit

#### Scenario: no product names it {#testing/FR-1043/S2}
- **GIVEN** a pushed range that deletes a package no canary product lists
- **WHEN** the pre-push to main runs
- **THEN** the check passes and names the package as unused by every product

#### Scenario: a product out of reach {#testing/FR-1043/S3}
- **GIVEN** the range of S1 and a canary product that cannot be fetched
- **WHEN** the pre-push to main runs
- **THEN** that product is reported as unchecked, and the push is refused only for the products the check could read

#### Scenario: the refusal runs no product build {#testing/FR-1043/S4}
- **GIVEN** the range of S1 and a recording `mix` and `git` on the path
- **WHEN** the pre-push to main runs
- **THEN** the push is refused as in S1, and the record holds no `mix` call at all and no `git` call beyond fetching each product's sources
