## ADDED Requirements

### Requirement: `coding-loop/FR-259` - a loop session loads no MCP server

Every coder and reviewer turn SHALL start the agent CLI with
`--strict-mcp-config` and no `--mcp-config`, so that no MCP server from
the repository, the user or a plugin loads into the session.

#### Scenario: a turn's argv carries --strict-mcp-config {#coding-loop/FR-259/S1}
- **GIVEN** a turn request for any role
- **WHEN** the loop builds the agent CLI's argv
- **THEN** the argv contains `--strict-mcp-config` and does not contain `--mcp-config`
