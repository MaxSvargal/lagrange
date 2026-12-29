## ADDED Requirements

### Requirement: `testing/FR-9333` - a session's build root keeps its links

The plugin's SessionStart hook SHALL point each link of the session's build
root (`MIX_BUILD_ROOT`, when it lies under the checkout's `_build`) that
resolves to nothing at what the checkout's own link of the same relative
path names.

#### Scenario: a build root copied from `_build/test` {#testing/FR-9333/S1}
- **GIVEN** `_build/as-USER/test` copied from `_build/test`, whose `lib/app/priv` link `../../../../deps/app/priv` then resolves to nothing
- **WHEN** a session starts with `MIX_BUILD_ROOT` at `_build/as-USER`
- **THEN** `_build/as-USER/test/lib/app/priv` reaches the checkout's `deps/app/priv`
