## ADDED Requirements

### Requirement: `model-access/FR-059` — the platform's MCP server takes the product's name

The platform's MCP server and the tool names a model calls SHALL be named by
`Lagrange.Config.product_slug/0`: `mcp__<slug>__<tool>`. A tool name under the old server
`axonn` SHALL still dispatch, so a run in flight when a deploy lands finishes.

#### Scenario: a product's model calls tools under its own name {#model-access/FR-059/S1}
- **WHEN** the configured product is named `Fixture`
- **THEN** the grant names the server `fixture`, and the tool list the API loop offers says `mcp__fixture__say`

#### Scenario: a call under the old server still dispatches {#model-access/FR-059/S2}
- **WHEN** a run in flight calls `mcp__axonn__say`
- **THEN** the call reaches the same platform tool as `mcp__<slug>__say`
