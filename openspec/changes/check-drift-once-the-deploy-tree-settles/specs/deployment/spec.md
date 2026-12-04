## ADDED Requirements

### Requirement: `deployment/FR-550` — a drift summary describes one settled tree

The drift run SHALL record the build tree's commit and its `deps/lagrange` commit before and after the check, and SHALL write a summary only of a run during which neither moved and `deps/lagrange` stood at the revision `mix.lock` pins, running the check at most twice. The path unit SHALL also start the check when `deps/lagrange/.git/HEAD` changes.

#### Scenario: the framework moves during the check {#deployment/FR-550/S1}
- **GIVEN** a build tree whose `deps/lagrange` commit changes while the check runs
- **WHEN** the run ends
- **THEN** it checks again and the summary holds the findings of the second run only

#### Scenario: a framework behind its pin {#deployment/FR-550/S2}
- **GIVEN** a build tree whose `deps/lagrange` is not at the revision `mix.lock` pins
- **WHEN** the status reads the summary
- **THEN** it prints a `warn drift` line, a pending check, and does not fail on drift
