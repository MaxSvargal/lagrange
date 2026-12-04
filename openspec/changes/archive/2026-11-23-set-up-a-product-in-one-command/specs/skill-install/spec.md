## ADDED Requirements

### Requirement: `coding-loop/FR-759` - setup installs the orchestrator into each harness it finds

The harness step of `mix setup` SHALL, for each harness on `PATH`, install the orchestrator: for Claude Code, the `gatehouse` marketplace from `deps/lagrange` and the `gatehouse-openspec` plugin at local scope; for Codex, the operator role's skills and MCP entry. It SHALL write no tracked file, name each harness it skipped, and take the harnesses to install from `LAGRANGE_SETUP_HARNESSES` when set, `none` meaning no harness.

#### Scenario: Claude Code on PATH gets the plugin {#coding-loop/FR-759/S1}
- **GIVEN** a prepared checkout and `claude` on `PATH`, with no plugin installed
- **WHEN** the harness step runs
- **THEN** `claude plugin list` in the product shows `gatehouse-openspec` enabled, and `git status` shows no change

#### Scenario: none skips the harnesses {#coding-loop/FR-759/S2}
- **GIVEN** `LAGRANGE_SETUP_HARNESSES=none` and both `claude` and `codex` on `PATH`
- **WHEN** the harness step runs
- **THEN** it installs nothing and reports the step as skipped
