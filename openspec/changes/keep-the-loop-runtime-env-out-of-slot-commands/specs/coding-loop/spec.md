## ADDED Requirements

### Requirement: `coding-loop/FR-10330` - the loop runtime's build env stays out of slot commands

A command the runner spawns in a slot or worktree SHALL run with `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `LAGRANGE_PATH` unset unless the caller names one in its `env`, so the slot builds in its own `_build`.

#### Scenario: the runtime build root does not reach a slot command {#coding-loop/FR-10330/S1}
- **GIVEN** the runner process has `MIX_BUILD_ROOT` set
- **WHEN** a slot command runs through `Lagrange.Loop.SlotEnv.cmd/3`
- **THEN** the command sees no `MIX_BUILD_ROOT`, and a variable the caller names keeps its value

#### Scenario: a new slot command cannot skip the helper {#coding-loop/FR-10330/S2}
- **GIVEN** the sources of `lagrange_loop`
- **WHEN** a `System.cmd` with a `cd:` outside the runtime's own build modules does not go through `SlotEnv`
- **THEN** the scan fails naming its file and line
