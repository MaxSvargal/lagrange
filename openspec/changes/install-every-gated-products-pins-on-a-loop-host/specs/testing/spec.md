## ADDED Requirements

### Requirement: `testing/FR-1555` - a gate or train run whose toolchain install fails is an environment stop

A gate or train run that finds a pin of the checkout's `mise.toml` not installed, or whose `mise` output holds `Failed to install`, SHALL end `environment` with kind `toolchain` as `testing/FR-1059` does: exit 75, no verdict, no catch row. The stop SHALL name the missing pin and the converge that installs it, the host's converge limited to the `toolchain` tag, and SHALL NOT name `mise install` as the fix. A step that fails for another reason SHALL stay `failed`.

#### Scenario: a pin the host lacks {#testing/FR-1555/S1}
- **GIVEN** a checkout pinning `aqua:jqlang/jq` 1.8.1 on a host that has not installed it
- **WHEN** a gate run starts
- **THEN** it ends `environment` kind `toolchain`, exits 75, writes no verdict, and names `aqua:jqlang/jq` 1.8.1 and the toolchain converge

#### Scenario: an installed pin {#testing/FR-1555/S2}
- **GIVEN** every pin of the checkout installed
- **WHEN** a gate run starts
- **THEN** no toolchain stop is recorded
