## ADDED Requirements

### Requirement: `platform/FR-154` - development tools stay out of the runtime packages

The product upgrader and the host playbook writer SHALL live in a
package a product lists for development only. No runtime package SHALL
depend on that package or on the deploy package. A product's release
SHALL hold no upgrader or playbook module.

#### Scenario: a release without tools {#platform/FR-154/S1}
- **GIVEN** a fixture product listing `lagrange_kernel` and `lagrange_devtools` with `only: :dev`
- **WHEN** `MIX_ENV=prod mix release` builds it
- **THEN** the release holds no module under `Lagrange.Product.Upgrade`, `LagrangeDevtools` or `LagrangeHost`, and no Igniter or Sourceror application

#### Scenario: the tools still run {#platform/FR-154/S2}
- **GIVEN** the fixture product of S1 pinned to the previous framework ref
- **WHEN** `mix lagrange.upgrade <new ref>` and `mix lagrange.host.playbook --check` run in dev
- **THEN** both exit 0, and the upgrade rewrites the pin

### Requirement: `platform/FR-155` - package edges point down the layers

Every dependency of a package on another framework package, whatever
its `optional`, `runtime` or `only` options, SHALL point to the same or
a lower layer, test-only edges excepted. The layers check SHALL fail an
edge to a higher layer, naming the `mix.exs` file, the line and both
layers.

#### Scenario: an optional edge up {#platform/FR-155/S1}
- **GIVEN** a fixture library-layer package whose `mix.exs` lists `{:lagrange_gen, path: "../lagrange_gen", optional: true, runtime: false}`
- **WHEN** the layers check runs
- **THEN** it fails, naming the file, the line, `library` and `tenant_runtime`

#### Scenario: a test-only edge up {#platform/FR-155/S2}
- **GIVEN** `lagrange_engine` in the `platform` layer listing `lagrange_kernel` with `only: :test`
- **WHEN** the layers check runs
- **THEN** it reports nothing for that edge

#### Scenario: an installer composing a generator {#platform/FR-155/S3}
- **GIVEN** a tenant application with `lagrange_gen` and `lagrange_payments`
- **WHEN** `mix lagrange_payments.install` runs
- **THEN** it writes the same files it writes on `main`, and `lagrange_payments/mix.exs` lists no `lagrange_gen` edge
