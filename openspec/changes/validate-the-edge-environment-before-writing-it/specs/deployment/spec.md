## ADDED Requirements

### Requirement: `deployment/FR-291` — the edge files are validated before they are written

The converge SHALL validate a new edge environment file against the Caddyfile in place, and a new Caddyfile against the environment in place, before either replaces the old file, and SHALL leave the old file when Caddy refuses the new one.

#### Scenario: both edge templates validate {#deployment/FR-291/S1}
- **GIVEN** the platform role's tasks
- **WHEN** the tasks writing the edge environment and the Caddyfile are read
- **THEN** each has a `validate:` that runs `caddy validate` with the candidate file
