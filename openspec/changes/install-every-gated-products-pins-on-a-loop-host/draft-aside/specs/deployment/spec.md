## ADDED Requirements

### Requirement: `deployment/FR-602` - a loop host installs the union of the host's pins and the pins of every product it gates

The `toolchain` play of a loop host SHALL install the `[tools]` lines of the declaring repository's `mise.toml` together with those of the `mise.toml` of every repository row whose checkout the host gates, read by the one expression of `deployment/FR-248`, so a pin added to a product's file reaches the host at its next converge with no edit to the host repository. A tool pinned to two versions in those files SHALL fail the converge before any install, naming each file and line.

#### Scenario: a product pin reaches the host {#deployment/FR-602/S1}
- **GIVEN** a host repository whose `mise.toml` lacks `aqua:jqlang/jq` and a gated product checkout whose `mise.toml` pins it at 1.8.1
- **WHEN** the install set of the host is resolved
- **THEN** it holds `aqua:jqlang/jq` at 1.8.1 and every pin of the host repository

#### Scenario: a tool pinned twice {#deployment/FR-602/S2}
- **GIVEN** two files pinning `node` at different versions
- **WHEN** the install set is resolved
- **THEN** the converge refuses naming both files and lines, and installs nothing

### Requirement: `deployment/FR-603` - a role test fails when a product pin is absent from the host's install set

A test of the `toolchain` play SHALL render the install set for a host repository and a product checkout and SHALL fail naming each pin of the checkout that the set lacks.

#### Scenario: an absent product pin {#deployment/FR-603/S1}
- **GIVEN** a product pin that the rendered install set does not hold
- **WHEN** the test runs
- **THEN** it fails naming that pin and its checkout
