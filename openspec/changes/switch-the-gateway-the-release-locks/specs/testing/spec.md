## ADDED Requirements

### Requirement: `testing/FR-1194` - a product's override follows its upstream's pins or says why

The `upstream_pins` gate step, part of the `:product` preset's precommit and prepush, SHALL fail for each `override: true` dependency in a product's root `mix.exs` or a `mix.exs` two levels below it outside `deps/` and `_build/` whose `mix.lock` entry resolves to another tag, ref, branch or version than a `packages/*/mix.exs` of an upstream root named under `openspec: [upstream: ...]` declares, unless a comment on the override's line or the line above it names the reason. An override that resolves to what every upstream declaration asks SHALL be reported as removable without failing the step. A product with no upstream SHALL get no finding.

#### Scenario: an override away from the upstream's pin without a reason {#testing/FR-1194/S1}
- **GIVEN** an upstream package that declares ex_sandbox `tag: "v1.12.2"` and jason `~> 1.4`
- **AND** a product that overrides ex_sandbox to `tag: "v1.12.3"` and jason, with no comment, and locks ex_sandbox v1.12.3 and jason 1.4.4
- **WHEN** the step runs
- **THEN** it fails on the ex_sandbox line, naming the locked tag, the upstream file and its tag
- **AND** it reports the jason override as removable without failing

#### Scenario: an override that names its reason {#testing/FR-1194/S2}
- **GIVEN** the same ex_sandbox override with a comment on the line above it
- **WHEN** the step runs
- **THEN** it reports nothing
