## ADDED Requirements

### Requirement: `coding-loop/FR-577` - an audit finding on the base starts the dependency refresh at once

Within one tick of a `deps_base_finding` event or a red `deps.audit` on a
served repository's base, the watch SHALL start that repository's
dependency refresh for the package, once per package and advisory, besides
the refresh's schedule. Every repository the watch serves SHALL be
refreshed on its schedule without an ask. A refresh lane that goes green
SHALL go to landing as any lane, and a red one SHALL open one inbox item
keyed by package and version.

#### Scenario: a finding starts one refresh {#coding-loop/FR-577/S1}
- **GIVEN** a served repository and two `deps_base_finding` events for `idna` and the same advisory, from two lanes
- **WHEN** the watch ticks twice
- **THEN** one refresh for `idna` starts in the first tick and the second tick starts none
