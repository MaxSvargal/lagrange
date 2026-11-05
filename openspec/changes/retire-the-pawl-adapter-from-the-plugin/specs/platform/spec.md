## ADDED Requirements

### Requirement: `platform/FR-218` - the shipped plugin names no external loop

The files `gatehouse_openspec` ships as its Claude Code plugin and its
usage rules SHALL name only the loop the platform runs, `mix
lagrange.loop`, and SHALL ship no adapter for another loop runner.

#### Scenario: no pawl in the shipped plugin {#platform/FR-218/S1}
- **GIVEN** the files under `gatehouse_openspec`'s `.claude-plugin/`, `priv/claude_plugin/`, `usage-rules.md` and `usage-rules/`, and the root `.claude-plugin/marketplace.json`
- **WHEN** the plugin test reads them
- **THEN** no file is under a `pawl/` directory and no line names pawl, case-insensitive

#### Scenario: the usage rules name the platform's loop {#platform/FR-218/S2}
- **GIVEN** `gatehouse_openspec`'s `usage-rules.md`
- **WHEN** the plugin test reads it
- **THEN** it names `mix lagrange.loop` and no file path under `priv/` that does not exist
