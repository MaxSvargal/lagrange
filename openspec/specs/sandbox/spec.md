# sandbox Specification

## Purpose
TBD - created by archiving change build-a-sandbox-release-from-the-prewarmed-deps. Update Purpose after archive.

## Requirements

### Requirement: `sandbox/FR-1557` - a release built from the prewarmed dependencies

The sandbox prewarm build SHALL compile the prewarmed dependencies for
`prod` as well as `dev` and `test`, and the prewarmed set SHALL carry
`_build/prod`, so a release step in a sandbox with that set compiles no
prewarmed dependency.

#### Scenario: the prewarm build bakes prod {#sandbox/FR-1557/S1}
- **WHEN** the prewarm build script runs against a stub `mix` that records its calls
- **THEN** it ran `deps.compile` with `MIX_ENV=prod` and the staged set holds `_build/prod`
